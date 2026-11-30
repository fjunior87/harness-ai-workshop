# Workshop seeds

Single entry point for the core labs. Seeds use the **[Harness CLI](https://github.com/harness/cli)**; the optional IaCM Ansible lab also uses Harness APIs for operations the CLI does not provide.

## Prerequisites

1. **Harness CLI** on your `PATH`:

```bash
curl -fsSL https://raw.githubusercontent.com/harness/cli/main/install.sh | bash
harness version
```

2. Env vars (workshop contract — scripts map these to CLI `HARNESS_*` vars):

```bash
export MY_HARNESS_ACCOUNT="<accountId>"
export MY_HARNESS_ORG="<orgIdentifier>"
export MY_HARNESS_PROJECT="<projectIdentifier>"
export MY_HARNESS_SAT="<service account token>"
# optional
# export MY_HARNESS_BASE_URL="https://app.harness.io"
```

3. A delegate tagged **`workshop`** (needed for payment-api and shell pipeline runs).
4. For **flexible-templates**: account feature flags `PIE_FLEXIBLE_TEMPLATES` and `PIE_FLEXIBLE_TEMPLATES_PHASE2` (ask Harness support).

## Run

```bash
chmod +x seed.sh teardown.sh */seed.sh */teardown.sh lib/harness_cli.sh
./seed.sh
```

This runs:

1. `template-sprawl/seed.sh` — near-duplicate approval templates + pipelines  
2. `payment-api-deployments/seed.sh` — payment-api CD demo + mixed executions  
3. `analyze-error/seed.sh` — broken ShellScript pipeline for Analyze Error / Help me fix YAML  
4. `flexible-templates/seed.sh` — Stage + Pipeline templates with empty insert blocks + consumers  


Teardown everything:

```bash
./teardown.sh
```

### Options

```bash
SKIP_RUNS=true ./seed.sh       # create/update only, no executions
WAIT_TIMEOUT_S=600 ./seed.sh   # longer CLI --follow timeout
```

You can still run an individual lab from its folder. See each lab’s README for prompts.

### Optional: IaCM with Ansible

Run [`./iacm-ansible/seed.sh`](iacm-ansible/README.md) to seed the Linux SSH target and the IaCM Ansible Provision pipeline. This lab has its own Kubernetes prerequisites and cleanup; the root seed and teardown do not run it.

### Auth note

Scripts export `HARNESS_API_KEY`, `HARNESS_ACCOUNT` / `HARNESS_ACCOUNT_ID`, `HARNESS_ORG`, and `HARNESS_DEFAULT_PROJECT` from your `MY_HARNESS_*` values. They do **not** use `harness auth setscope`.
