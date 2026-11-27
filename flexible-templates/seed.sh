#!/usr/bin/env bash
# Seed flexible Stage + Pipeline templates with empty inserts, plus consumer pipelines.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/harness_cli.sh
source "${ROOT_DIR}/../lib/harness_cli.sh"

harness_init

echo "Flexible Templates seed (Harness CLI)"
echo "  account: ${ACCOUNT_ID}"
echo "  org:     ${ORG_ID}"
echo "  project: ${PROJECT_ID}"
echo "  cli:     $(harness version 2>/dev/null | head -n1 || echo harness)"
echo
echo "NOTE: Account needs PIE_FLEXIBLE_TEMPLATES and PIE_FLEXIBLE_TEMPLATES_PHASE2."
echo

TEMPLATES=(
  "flexible_stage_with_insert"
  "flexible_pipeline_with_insert"
)

PIPELINES=(
  "flexible_stage_consumer"
  "flexible_pipeline_consumer"
)

echo "Upserting templates..."
for id in "${TEMPLATES[@]}"; do
  upsert_template "${id}" "${ROOT_DIR}/templates/${id}.yaml" "1"
done

echo
echo "Upserting pipelines..."
for id in "${PIPELINES[@]}"; do
  upsert_pipeline "${id}" "${ROOT_DIR}/pipelines/${id}.yaml"
done

echo
echo "Done. Next steps:"
echo "  1. Open Templates → flexible_stage_with_insert / flexible_pipeline_with_insert"
echo "  2. Open Pipelines → flexible_stage_consumer — add a Shell Script in the insert block"
echo "  3. Open Pipelines → flexible_pipeline_consumer — add a Custom or Approval stage in the insert block"
echo "  4. Run both pipelines; confirm template versionLabel stays \"1\""
echo "  5. Stretch: clear an insert, re-run (should succeed with empty insert)"
