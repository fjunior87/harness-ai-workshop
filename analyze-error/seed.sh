#!/usr/bin/env bash
# Seed the Analyze Error lab pipeline and run it once (expected to Fail) via Harness CLI.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/harness_cli.sh
source "${ROOT_DIR}/../lib/harness_cli.sh"

SKIP_RUNS="${SKIP_RUNS:-false}"
WAIT_TIMEOUT_S="${WAIT_TIMEOUT_S:-180}"
export WAIT_TIMEOUT_S

harness_init

echo "analyze-error seed (Harness CLI)"
echo "  account: ${ACCOUNT_ID}"
echo "  org:     ${ORG_ID}"
echo "  project: ${PROJECT_ID}"
echo

echo "Upserting pipeline..."
upsert_pipeline "fixme_shell_pipeline" "${ROOT_DIR}/pipelines/fixme_shell_pipeline.yaml"

if [[ "${SKIP_RUNS}" == "true" ]]; then
  echo
  echo "SKIP_RUNS=true — pipeline created, execution skipped."
else
  echo
  echo "Running fixme_shell_pipeline once (expected status: Failed)..."
  execute_pipeline_expect fail "fixme_shell_pipeline"
fi

echo
echo "Done. Lab pipeline: fixme_shell_pipeline"
echo "  1. Open the failed execution → Analyze Error"
echo "  2. Ask Chat: Why did this step fail, and what is the smallest fix?"
echo "  3. Use Help me fix the pipeline yaml, review the diff, accept"
echo "  4. Rerun and confirm it passes"
echo
echo "Facilitator note: intended fix is changing 'sllep' → 'sleep' in the ShellScript."
