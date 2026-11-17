#!/usr/bin/env bash
# Shared Harness CLI helpers for workshop seeds.
# Accepts MY_HARNESS_* and maps them to the CLI's standard HARNESS_* env vars.

set -euo pipefail

require_env() {
  local missing=0
  local var
  for var in MY_HARNESS_ACCOUNT MY_HARNESS_ORG MY_HARNESS_PROJECT MY_HARNESS_SAT; do
    if [[ -z "${!var:-}" ]]; then
      echo "error: missing required env var: ${var}" >&2
      missing=1
    fi
  done
  if [[ "${missing}" -ne 0 ]]; then
    echo "Set MY_HARNESS_ACCOUNT, MY_HARNESS_ORG, MY_HARNESS_PROJECT, MY_HARNESS_SAT and retry." >&2
    exit 1
  fi
}

require_cli() {
  if ! command -v harness >/dev/null 2>&1; then
    echo "error: harness CLI not found on PATH." >&2
    echo "Install: https://github.com/harness/cli  (e.g. curl -fsSL https://raw.githubusercontent.com/harness/cli/main/install.sh | bash)" >&2
    exit 1
  fi
}

harness_init() {
  require_env
  require_cli

  ACCOUNT_ID="${MY_HARNESS_ACCOUNT}"
  ORG_ID="${MY_HARNESS_ORG}"
  PROJECT_ID="${MY_HARNESS_PROJECT}"

  # Standard CLI env vars (preferred over auth setscope for workshop scripts)
  export HARNESS_API_KEY="${MY_HARNESS_SAT}"
  export HARNESS_ACCOUNT="${MY_HARNESS_ACCOUNT}"
  export HARNESS_ACCOUNT_ID="${MY_HARNESS_ACCOUNT}"
  export HARNESS_ORG="${MY_HARNESS_ORG}"
  export HARNESS_DEFAULT_ORG="${MY_HARNESS_ORG}"
  export HARNESS_PROJECT="${MY_HARNESS_PROJECT}"
  export HARNESS_DEFAULT_PROJECT="${MY_HARNESS_PROJECT}"
  if [[ -n "${MY_HARNESS_BASE_URL:-}" ]]; then
    export HARNESS_API_URL="${MY_HARNESS_BASE_URL}"
  fi

  # Convenience flags appended to every CLI call
  HARNESS_SCOPE=(--org "${ORG_ID}" --project "${PROJECT_ID}")
}

render_yaml() {
  local file="$1"
  sed \
    -e "s/__ORG_IDENTIFIER__/${ORG_ID}/g" \
    -e "s/__PROJECT_IDENTIFIER__/${PROJECT_ID}/g" \
    "${file}"
}

with_rendered_yaml() {
  # with_rendered_yaml <yaml_file> <callback receiving temp path>
  local yaml_file="$1"
  local callback="$2"
  local tmp
  tmp="$(mktemp)"
  render_yaml "${yaml_file}" >"${tmp}"
  "${callback}" "${tmp}"
  rm -f "${tmp}"
}

resource_exists() {
  local noun="$1"
  local identifier="$2"
  shift 2
  harness get "${noun}" "${identifier}" "${HARNESS_SCOPE[@]}" "$@" >/dev/null 2>&1
}

upsert_from_yaml() {
  # upsert_from_yaml <noun> <identifier> <yaml_file> [extra harness flags...]
  local noun="$1"
  local identifier="$2"
  local yaml_file="$3"
  shift 3
  local tmp
  tmp="$(mktemp)"
  render_yaml "${yaml_file}" >"${tmp}"

  if resource_exists "${noun}" "${identifier}"; then
    echo "  updating ${noun}: ${identifier}"
    harness update "${noun}" "${identifier}" -f "${tmp}" "${HARNESS_SCOPE[@]}" "$@"
  else
    echo "  creating ${noun}: ${identifier}"
    harness create "${noun}" "${identifier}" -f "${tmp}" "${HARNESS_SCOPE[@]}" "$@"
  fi
  rm -f "${tmp}"
}

delete_resource() {
  # delete_resource <noun> <identifier> [extra flags...]
  local noun="$1"
  local identifier="$2"
  shift 2
  echo "  deleting ${noun}: ${identifier}"
  harness delete "${noun}" "${identifier}" --force "${HARNESS_SCOPE[@]}" "$@" >/dev/null 2>&1 || true
}

# --- Typed helpers ---

upsert_pipeline() {
  upsert_from_yaml pipeline "$1" "$2"
}

delete_pipeline() {
  delete_resource pipeline "$1"
}

upsert_template() {
  local identifier="$1"
  local yaml_file="$2"
  local version_label="${3:-1}"
  local tmp
  tmp="$(mktemp)"
  render_yaml "${yaml_file}" >"${tmp}"

  if resource_exists template "${identifier}"; then
    echo "  updating template version: ${identifier}/${version_label}"
    harness update template_version "${identifier}/${version_label}" -f "${tmp}" "${HARNESS_SCOPE[@]}"
  else
    echo "  creating template: ${identifier} (v${version_label})"
    harness create template "${identifier}" -f "${tmp}" "${HARNESS_SCOPE[@]}"
  fi
  rm -f "${tmp}"
}

delete_template() {
  local identifier="$1"
  local version_label="${2:-1}"
  echo "  deleting template version: ${identifier}/${version_label}"
  harness delete template_version "${identifier}/${version_label}" --force "${HARNESS_SCOPE[@]}" >/dev/null 2>&1 || true
}

upsert_connector() {
  upsert_from_yaml connector "$1" "$2"
}

delete_connector() {
  delete_resource connector "$1"
}

upsert_service() {
  upsert_from_yaml service "$1" "$2"
}

delete_service() {
  delete_resource service "$1"
}

upsert_environment() {
  upsert_from_yaml environment "$1" "$2"
}

delete_environment() {
  delete_resource environment "$1"
}

upsert_infrastructure() {
  # get/update/delete require --env; create does not
  local identifier="$1"
  local env_id="$2"
  local yaml_file="$3"
  local tmp
  tmp="$(mktemp)"
  render_yaml "${yaml_file}" >"${tmp}"

  if harness get infrastructure "${identifier}" --env "${env_id}" "${HARNESS_SCOPE[@]}" >/dev/null 2>&1; then
    echo "  updating infrastructure: ${identifier} (env=${env_id})"
    harness update infrastructure "${identifier}" -f "${tmp}" --env "${env_id}" "${HARNESS_SCOPE[@]}"
  else
    echo "  creating infrastructure: ${identifier} (env=${env_id})"
    harness create infrastructure "${identifier}" -f "${tmp}" "${HARNESS_SCOPE[@]}"
  fi
  rm -f "${tmp}"
}

delete_infrastructure() {
  local identifier="$1"
  local env_id="$2"
  echo "  deleting infrastructure: ${identifier} (env=${env_id})"
  harness delete infrastructure "${identifier}" --env "${env_id}" --force "${HARNESS_SCOPE[@]}" >/dev/null 2>&1 || true
}

execute_pipeline() {
  # execute_pipeline <id> [--input k=v ...]
  # Uses --follow. Returns CLI exit code (Failed runs are typically non-zero).
  local identifier="$1"
  shift
  echo "  executing pipeline: ${identifier}" >&2
  harness execute pipeline "${identifier}" \
    --follow \
    --timeout "${WAIT_TIMEOUT_S:-300}" \
    "${HARNESS_SCOPE[@]}" \
    "$@"
}

execute_pipeline_expect() {
  # execute_pipeline_expect <expected: success|fail> <id> [--input ...]
  local expected="$1"
  local identifier="$2"
  shift 2
  local ec=0
  set +e
  execute_pipeline "${identifier}" "$@"
  ec=$?
  set -e
  case "${expected}" in
    fail|failed|Failed)
      if [[ "${ec}" -eq 0 ]]; then
        echo "warn: expected failure for ${identifier}, but CLI exited 0" >&2
      else
        echo "    finished: ${identifier} -> Failed (as expected)" >&2
      fi
      ;;
    success|Success|pass)
      if [[ "${ec}" -ne 0 ]]; then
        echo "error: expected success for ${identifier}, CLI exited ${ec}" >&2
        return "${ec}"
      fi
      echo "    finished: ${identifier} -> Success" >&2
      ;;
    *)
      echo "error: unknown expected status '${expected}'" >&2
      return 2
      ;;
  esac
  return 0
}
