#!/usr/bin/env bash
# Seed a standalone Harness IaCM Ansible lab. Does not execute the pipeline.
set +x  # Never trace the service token or the private-key upload.
set -euo pipefail
umask 077

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/harness_cli.sh
source "${ROOT_DIR}/../lib/harness_cli.sh"
harness_init

fail() { printf 'error: %s\n' "$*" >&2; exit 1; }

for tool in kubectl ssh-keygen curl jq; do
  command -v "${tool}" >/dev/null || fail "${tool} is required on PATH."
done

: "${IACM_ANSIBLE_KUBE_CONTEXT:?Set the Kubernetes context for the workshop cluster.}"
: "${IACM_ANSIBLE_NAMESPACE:?Set an existing workshop namespace on that cluster.}"
: "${IACM_ANSIBLE_CONNECTOR:?Set a Harness Kubernetes cluster connector reference.}"

NAMESPACE="${IACM_ANSIBLE_NAMESPACE}"
CONNECTOR="${IACM_ANSIBLE_CONNECTOR}"
BASE_URL="${MY_HARNESS_BASE_URL:-https://app.harness.io}"
[[ "${BASE_URL}" =~ ^https://[^/?#@[:space:]]+(/[^?#[:space:]]*)?$ ]] || fail 'MY_HARNESS_BASE_URL must be an HTTPS base URL.'
BASE_URL="${BASE_URL%/}"
export HARNESS_API_URL="${BASE_URL}"
[[ "${NAMESPACE}" =~ ^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ ]] || fail 'Invalid Kubernetes namespace.'
[[ "${CONNECTOR}" =~ ^((account|org)\.)?[a-zA-Z0-9_-]+$ ]] || fail 'Invalid Kubernetes connector reference.'
for id in "${ACCOUNT_ID}" "${ORG_ID}" "${PROJECT_ID}"; do
  [[ "${id}" =~ ^[a-zA-Z0-9_-]+$ ]] || fail 'Invalid Harness account, org, or project identifier.'
done
[[ "${HARNESS_API_KEY}" != *$'\n'* && "${HARNESS_API_KEY}" != *$'\r'* ]] || fail 'Invalid Harness service token.'

TARGET=iacm-ansible-target
HOST="${TARGET}.${NAMESPACE}.svc"
LEGACY_KEY_SECRET_ID=iacm_ansible_workshop_key
LEGACY_SSH_KEY_FILE=/harness/workshop_ssh_key
INVENTORY=iacm_ansible_workshop_inventory
KEY_SECRET_ID=iacm_ansible_workshop_key_file
# IaCM stores the File secret identifier as the relative filename under /harness.
SSH_KEY_FILE="${KEY_SECRET_ID}"
PLAYBOOK=iacm_ansible_workshop_playbook
PIPELINE=iacm_ansible_provision
REPO=iacm-ansible-workshop
PLAYBOOK_FILE=hello-world.yml
KUBE=(kubectl --context "${IACM_ANSIBLE_KUBE_CONTEXT}" --namespace "${NAMESPACE}")
CODE=/gateway/code/api/v1/repos
SECRETS_API=/gateway/ng/api/v2/secrets
SCOPE_QUERY="accountIdentifier=${ACCOUNT_ID}&orgIdentifier=${ORG_ID}&projectIdentifier=${PROJECT_ID}"
ANSIBLE="/gateway/iacm/api/orgs/${ORG_ID}/projects/${PROJECT_ID}/ansible"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/iacm-ansible.XXXXXXXX")"
trap 'rm -f -- "${WORK_DIR}/headers" "${WORK_DIR}/response" "${WORK_DIR}/id_ed25519" "${WORK_DIR}/id_ed25519.pub" "${WORK_DIR}/pipeline.yaml"; rmdir "${WORK_DIR}"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
printf 'x-api-key: %s\nHarness-Account: %s\n' \
  "${HARNESS_API_KEY}" "${ACCOUNT_ID}" >"${WORK_DIR}/headers"

# Use REST for IaCM writes and to initialize and seed the Harness Code repository.
# Keep the token out of argv and only print request metadata on failure.
api() {
  local method="$1" route="$2"
  shift 2
  if [[ "${1:-}" == --data-binary ]]; then
    set -- --header 'Content-Type: application/json' "$@"
  fi
  HTTP_STATUS="$(curl -q --silent --show-error --proto '=https' --max-time 60 \
    --request "${method}" --header "@${WORK_DIR}/headers" \
    --output "${WORK_DIR}/response" --write-out '%{http_code}' \
    "$@" "${BASE_URL}${route}")" || fail "${method} ${route} could not reach Harness."
  case "${HTTP_STATUS}" in
    2??) ;;
    404) [[ "${method}" == GET ]] || fail "${method} ${route}: HTTP ${HTTP_STATUS}." ;;
    400)
      if [[ "${method}" == GET && "${route}" == "${SECRETS_API}/${KEY_SECRET_ID}?${SCOPE_QUERY}" ]] &&
        jq -e '.code == "RESOURCE_NOT_FOUND_EXCEPTION"' "${WORK_DIR}/response" >/dev/null; then
        HTTP_STATUS=404
      else
        fail "${method} ${route}: HTTP ${HTTP_STATUS}."
      fi
      ;;
    *) fail "${method} ${route}: HTTP ${HTTP_STATUS}." ;;
  esac
}

upsert_playbook() {
  local route="${ANSIBLE}/playbook" method=POST
  api GET "${route}/${PLAYBOOK}"
  if [[ "${HTTP_STATUS}" != 404 ]]; then
    route="${route}/${PLAYBOOK}"
    method=PUT
  fi
  jq -n --arg id "${PLAYBOOK}" --arg repo "${REPO}" --arg branch "$1" --arg file "${PLAYBOOK_FILE}" \
    --arg method "${method}" '{name:"Workshop Ansible Hello World",repository:$repo,
      repository_branch:$branch,repository_path:$file}
      + (if $method == "POST" then {identifier:$id} else {} end)' |
    api "${method}" "${route}" --data-binary @-
  api GET "${ANSIBLE}/file?resource_type=playbook&identifier=${PLAYBOOK}"
  [[ "${HTTP_STATUS}" != 404 ]] || fail 'IaCM could not read the registered playbook from Harness Code.'
}

ensure_inventory_key_file() {
  local route="${ANSIBLE}/inventory/${INVENTORY}" group_update update method
  local key_file='[.vars[]? | select(.key == "ansible_ssh_private_key_file")]'

  # Older seeds put the key in the group, where IaCM drops file_name. Only
  # remove that seed-managed entry; group vars override inventory-level vars.
  api GET "${route}"
  [[ "${HTTP_STATUS}" == 200 ]] && jq -e --arg host "${HOST}" \
    '.data.groups.workshop.hosts | has($host)' "${WORK_DIR}/response" >/dev/null ||
    fail 'Could not find the target host in the workshop inventory group.'
  group_update="$(jq -cr --arg secret "${LEGACY_KEY_SECRET_ID}" --arg file "${LEGACY_SSH_KEY_FILE}" '
    .data.groups.workshop as $group |
    ($group | '"${key_file}"') as $keys |
    if ($keys | length) == 0 then empty
    elif ($keys | length) == 1 and ($keys[0] |
      .value_type == "secret" and .value == $secret and
      ((.file_name // "") == "" or .file_name == $file)) then
      $group | {name, hosts: (.hosts | keys),
        vars: [.vars[] | select(.key != "ansible_ssh_private_key_file")]}
    else error("unexpected workshop group SSH key variable") end
  ' "${WORK_DIR}/response")" || fail 'The workshop group has a customized SSH key variable; not overwriting it.'

  api GET "${route}/vars"
  [[ "${HTTP_STATUS}" == 200 ]] || fail 'Could not read the workshop inventory variables.'
  update="$(jq -cr --arg legacy "${LEGACY_KEY_SECRET_ID}" --arg old_file "${LEGACY_SSH_KEY_FILE}" \
    --arg secret "${KEY_SECRET_ID}" --arg file "${SSH_KEY_FILE}" '
    '"${key_file}"' as $keys |
    {key:"ansible_ssh_private_key_file",value:$secret,value_type:"secret",file_name:$file} as $desired |
    if ($keys | length) == 0 then {vars:[$desired]}
    elif ($keys | length) == 1 and ($keys[0] | .value_type == "secret") then
      $keys[0] as $current |
      if $current.value == $secret and $current.file_name == $file then empty
      elif $current.value == $legacy and $current.file_name == $old_file and
        ($current.uuid | type == "string" and length > 0) then {vars:[$desired + {uuid:$current.uuid}]}
      else error("unexpected inventory SSH key variable") end
    else error("unexpected inventory SSH key variable") end
  ' "${WORK_DIR}/response")" || fail 'The workshop inventory has a customized SSH key variable; not overwriting it.'
  if [[ -n "${update}" ]]; then
    method=POST
    if jq -e '.vars[0] | has("uuid")' <<< "${update}" >/dev/null; then
      method=PUT
    fi
    printf 'Configuring the workshop File secret and key filename in IaCM...\n'
    printf '%s\n' "${update}" | api "${method}" "${route}/vars" --data-binary @-
    api GET "${route}/vars"
  fi
  [[ "${HTTP_STATUS}" == 200 ]] && jq -e --arg secret "${KEY_SECRET_ID}" --arg file "${SSH_KEY_FILE}" \
    "${key_file}"' | length == 1 and (.[0] | .value_type == "secret" and .value == $secret and .file_name == $file)' \
    "${WORK_DIR}/response" >/dev/null || fail 'IaCM did not return the expected workshop SSH key file variable.'

  if [[ -n "${group_update}" ]]; then
    printf 'Removing the superseded workshop group SSH key variable...\n'
    printf '%s\n' "${group_update}" | api PUT "${route}/groups/workshop" --data-binary @-
    api GET "${route}"
    [[ "${HTTP_STATUS}" == 200 ]] && jq -e --arg host "${HOST}" \
      '.data.groups.workshop | (.hosts | has($host)) and ('"${key_file}"' | length == 0)' \
      "${WORK_DIR}/response" >/dev/null || fail 'IaCM did not remove the superseded workshop group SSH key variable.'
  fi
}

# Verify the selected namespace before writing any Harness resources.
"${KUBE[@]}" get namespace "${NAMESPACE}" -o name >/dev/null

api GET "${ANSIBLE}/inventory/${INVENTORY}"
CREATE_INVENTORY=false
if [[ "${HTTP_STATUS}" == 404 ]]; then
  CREATE_INVENTORY=true
else
  api GET "${ANSIBLE}/inventory/${INVENTORY}/hosts"
  [[ "${HTTP_STATUS}" == 200 ]] && jq -e --arg host "${HOST}" \
    'any(.hosts[]; .host_address == $host)' "${WORK_DIR}/response" >/dev/null ||
    fail "Existing inventory does not contain ${HOST}; use its original namespace or reset the lab inventory."
fi

printf 'Preparing Harness Code repository %s...\n' "${REPO}"
api GET "${CODE}/${REPO}?${SCOPE_QUERY}"
if [[ "${HTTP_STATUS}" == 404 ]]; then
  jq -n --arg repo "${REPO}" '{identifier:$repo,default_branch:"main",readme:true,is_public:false,
    description:"IaCM Ansible workshop playbook"}' |
    api POST "${CODE}?${SCOPE_QUERY}" --data-binary @-
fi
BRANCH="$(jq -er '.default_branch | select(type == "string" and length > 0)' "${WORK_DIR}/response")" ||
  fail 'Harness Code repository has no default branch.'
GIT_REF="$(jq -rn --arg branch "${BRANCH}" '$branch | @uri')"
api GET "${CODE}/${REPO}/content/${PLAYBOOK_FILE}?${SCOPE_QUERY}&git_ref=${GIT_REF}"
if [[ "${HTTP_STATUS}" == 404 ]]; then
  jq -n --arg branch "${BRANCH}" --arg path "${PLAYBOOK_FILE}" --rawfile play "${ROOT_DIR}/${PLAYBOOK_FILE}" \
    '{branch:$branch,title:"Seed the Ansible Hello World playbook",
      actions:[{action:"CREATE",encoding:"utf8",path:$path,payload:$play}]}' |
    api POST "${CODE}/${REPO}/commits?${SCOPE_QUERY}" --data-binary @-
fi

printf 'Creating the workshop SSH key and target...\n'
KEY="${WORK_DIR}/id_ed25519"
ssh-keygen -q -t ed25519 -N '' -C iacm-ansible-workshop -f "${KEY}"
api GET "${SECRETS_API}/${KEY_SECRET_ID}?${SCOPE_QUERY}"
FILE_METHOD=POST
FILE_ROUTE="${SECRETS_API}/files"
if [[ "${HTTP_STATUS}" != 404 ]]; then
  jq -e --arg id "${KEY_SECRET_ID}" '.data.secret | .identifier == $id and .type == "SecretFile"' \
    "${WORK_DIR}/response" >/dev/null || fail 'The existing workshop key resource is not a File secret.'
  FILE_METHOD=PUT
  FILE_ROUTE="${FILE_ROUTE}/${KEY_SECRET_ID}"
  if [[ "${CREATE_INVENTORY}" == false ]]; then
    ensure_inventory_key_file
  fi
fi
# Upload the private key directly from its restricted file, not through argv.
FILE_SPEC="$(jq -cn --arg id "${KEY_SECRET_ID}" --arg org "${ORG_ID}" --arg project "${PROJECT_ID}" \
  '{secret:{type:"SecretFile",identifier:$id,name:"Workshop Ansible SSH Key File",
    orgIdentifier:$org,projectIdentifier:$project,spec:{secretManagerIdentifier:"harnessSecretManager"}}}')"
api "${FILE_METHOD}" "${FILE_ROUTE}?${SCOPE_QUERY}" \
  --form "file=@\"${KEY}\"" --form-string "spec=${FILE_SPEC}"
jq -e --arg id "${KEY_SECRET_ID}" '.data.secret | .identifier == $id and .type == "SecretFile"' \
  "${WORK_DIR}/response" >/dev/null || fail 'Harness did not return the expected workshop File secret.'
if [[ "${FILE_METHOD}" == POST && "${CREATE_INVENTORY}" == false ]]; then
  ensure_inventory_key_file
fi

# Only the public half of the key is sent to Kubernetes. Putting it in the pod
# template rolls the target when the seed is rerun with a fresh key pair.
sed -e "s|__SSH_PUBLIC_KEY__|$(<"${KEY}.pub")|" "${ROOT_DIR}/target.yaml" | "${KUBE[@]}" apply -f -
"${KUBE[@]}" rollout status "deployment/${TARGET}" --timeout=180s

if [[ "${CREATE_INVENTORY}" == true ]]; then
  jq -n --arg id "${INVENTORY}" --arg host "${HOST}" \
    '{identifier:$id,name:"Workshop Ansible Target",type:"manual",
      groups:[{identifier:"workshop",name:"workshop",hosts:[$host],vars:[
        {key:"ansible_user",value:"workshop",value_type:"string"},
        {key:"ansible_port",value:"2222",value_type:"string"},
        {key:"ansible_ssh_common_args",value:"-o StrictHostKeyChecking=accept-new",value_type:"string"}
      ]}]}' | api POST "${ANSIBLE}/inventory" --data-binary @-
  ensure_inventory_key_file
fi

upsert_playbook "${BRANCH}"
render_yaml "${ROOT_DIR}/pipeline.yaml" |
  sed -e "s|__K8S_CONNECTOR__|${CONNECTOR}|" -e "s|__K8S_NAMESPACE__|${NAMESPACE}|" >"${WORK_DIR}/pipeline.yaml"
upsert_pipeline "${PIPELINE}" "${WORK_DIR}/pipeline.yaml"
printf 'Seed complete. Run the %s pipeline in Harness or see iacm-ansible/README.md.\n' "${PIPELINE}"
