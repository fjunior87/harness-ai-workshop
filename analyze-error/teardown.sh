#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/harness_cli.sh
source "${ROOT_DIR}/../lib/harness_cli.sh"

harness_init

echo "analyze-error teardown"
delete_pipeline "fixme_shell_pipeline"
echo "Teardown complete."
