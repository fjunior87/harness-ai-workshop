#!/usr/bin/env bash
# Tear down the four labs that support automated cleanup (reverse order).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "========================================"
echo " Workshop teardown (all labs)"
echo "========================================"
echo

echo ">>> Lab 4/4 teardown: flexible-templates"
echo
"${ROOT_DIR}/flexible-templates/teardown.sh"

echo
echo ">>> Lab 3/4 teardown: analyze-error"
echo
"${ROOT_DIR}/analyze-error/teardown.sh"

echo
echo ">>> Lab 2/4 teardown: payment-api-deployments"
echo
"${ROOT_DIR}/payment-api-deployments/teardown.sh"

echo
echo ">>> Lab 1/4 teardown: template-sprawl"
echo
"${ROOT_DIR}/template-sprawl/teardown.sh"

echo
echo "========================================"
echo " Automated workshop teardown complete."
echo " IaCM Ansible cleanup: iacm-ansible/README.md"
echo "========================================"
