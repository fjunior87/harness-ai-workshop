#!/usr/bin/env bash
# Seed payment-api CD demo resources and run mixed success/fail executions (Harness CLI).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/harness_cli.sh
source "${ROOT_DIR}/../lib/harness_cli.sh"

SKIP_RUNS="${SKIP_RUNS:-false}"
WAIT_TIMEOUT_S="${WAIT_TIMEOUT_S:-300}"
export WAIT_TIMEOUT_S

harness_init

echo "payment-api deployments seed (Harness CLI)"
echo "  account: ${ACCOUNT_ID}"
echo "  org:     ${ORG_ID}"
echo "  project: ${PROJECT_ID}"
echo "  cli:     $(harness version 2>/dev/null | head -n1 || echo harness)"
echo

echo "Upserting connector..."
upsert_connector "workshop_k8s" "${ROOT_DIR}/connectors/workshop_k8s.yaml"

echo
echo "Upserting service..."
upsert_service "payment_api" "${ROOT_DIR}/services/payment_api.yaml"

echo
echo "Upserting environments..."
upsert_environment "qa" "${ROOT_DIR}/environments/qa.yaml"
upsert_environment "prod" "${ROOT_DIR}/environments/prod.yaml"

echo
echo "Upserting infrastructures..."
upsert_infrastructure "qa_infra" "qa" "${ROOT_DIR}/infrastructures/qa_infra.yaml"
upsert_infrastructure "prod_infra" "prod" "${ROOT_DIR}/infrastructures/prod_infra.yaml"

echo
echo "Upserting pipelines..."
upsert_pipeline "payment_api_prod_deploy" "${ROOT_DIR}/pipelines/payment_api_prod_deploy.yaml"
upsert_pipeline "payment_api_qa_deploy" "${ROOT_DIR}/pipelines/payment_api_qa_deploy.yaml"
upsert_pipeline "payment_api_hotfix" "${ROOT_DIR}/pipelines/payment_api_hotfix.yaml"

run_one() {
  local pipeline_id="$1"
  local should_fail="$2"
  local sleep_seconds="$3"
  local expected="success"
  if [[ "${should_fail}" == "true" ]]; then
    expected="fail"
  fi
  echo "  run: ${pipeline_id} should_fail=${should_fail} sleep=${sleep_seconds}s"
  execute_pipeline_expect "${expected}" "${pipeline_id}" \
    --input "should_fail=${should_fail}" \
    --input "sleep_seconds=${sleep_seconds}"
}

if [[ "${SKIP_RUNS}" == "true" ]]; then
  echo
  echo "SKIP_RUNS=true — resources created, executions skipped."
else
  echo
  echo "Running seed executions (requires a delegate with selector 'workshop')..."
  run_one "payment_api_prod_deploy" "true" "3"
  run_one "payment_api_prod_deploy" "true" "12"
  run_one "payment_api_prod_deploy" "false" "4"
  run_one "payment_api_qa_deploy" "false" "2"
  run_one "payment_api_qa_deploy" "true" "2"
  run_one "payment_api_hotfix" "false" "10"
  run_one "payment_api_hotfix" "false" "6"
fi

echo
echo "Done. Next steps:"
echo "  1. Confirm a delegate is tagged with selector: workshop"
echo "  2. Open Deployments / Pipelines execution history for payment-api"
echo "  3. Ask Harness AI the deployment failure / duration prompts in README.md"
echo
echo "Tip: SKIP_RUNS=true ./seed.sh seeds resources only."
echo "     WAIT_TIMEOUT_S=600 ./seed.sh waits longer for slow delegates."
