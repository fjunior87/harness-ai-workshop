#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/harness_cli.sh
source "${ROOT_DIR}/../lib/harness_cli.sh"

harness_init

echo "Flexible Templates teardown"
echo "  account: ${ACCOUNT_ID}"
echo "  org:     ${ORG_ID}"
echo "  project: ${PROJECT_ID}"
echo

PIPELINES=(
  "flexible_stage_consumer"
  "flexible_pipeline_consumer"
)

TEMPLATES=(
  "flexible_stage_with_insert"
  "flexible_pipeline_with_insert"
)

echo "Deleting pipelines..."
for id in "${PIPELINES[@]}"; do
  delete_pipeline "${id}"
done

echo
echo "Deleting templates..."
for id in "${TEMPLATES[@]}"; do
  delete_template "${id}" "1"
done

echo
echo "Teardown complete."
