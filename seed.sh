#!/usr/bin/env bash
# Single entry point: seed all workshop labs into the target Harness project.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "========================================"
echo " Workshop seed (all labs)"
echo "========================================"
echo

# Run the Kubernetes-backed lab first so missing prerequisites stop the seed
# before any of the other labs create resources or start pipeline executions.
echo ">>> Lab 1/5: iacm-ansible"
echo
"${ROOT_DIR}/iacm-ansible/seed.sh"

echo
echo ">>> Lab 2/5: template-sprawl"
echo
"${ROOT_DIR}/template-sprawl/seed.sh"

echo
echo ">>> Lab 3/5: payment-api-deployments"
echo
"${ROOT_DIR}/payment-api-deployments/seed.sh"

echo
echo ">>> Lab 4/5: analyze-error"
echo
"${ROOT_DIR}/analyze-error/seed.sh"

echo
echo ">>> Lab 5/5: flexible-templates"
echo
"${ROOT_DIR}/flexible-templates/seed.sh"

echo
echo "========================================"
echo " All workshop labs seeded."
echo "========================================"
echo "To seed labs individually:"
echo "  ${ROOT_DIR}/iacm-ansible/seed.sh"
echo "  ${ROOT_DIR}/template-sprawl/seed.sh"
echo "  ${ROOT_DIR}/payment-api-deployments/seed.sh"
echo "  ${ROOT_DIR}/analyze-error/seed.sh"
echo "  ${ROOT_DIR}/flexible-templates/seed.sh"
echo "Teardown: ${ROOT_DIR}/teardown.sh (IaCM Ansible cleanup: iacm-ansible/README.md)"
