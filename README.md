# Workshop seeds

Single entry point for all workshop labs. Seeds use the **[Harness CLI](https://github.com/harness/cli)**; the IaCM Ansible lab also uses Harness APIs for operations the CLI does not provide.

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
5. For **IaCM with Ansible**: see the [cluster, namespace, connector, and tool prerequisites](iacm-ansible/README.md#prerequisites). Set these before running the root seed:

```bash
export IACM_ANSIBLE_KUBE_CONTEXT=workshop-cluster
export IACM_ANSIBLE_NAMESPACE=workshop-ansible
export IACM_ANSIBLE_CONNECTOR=workshop_k8s
```

## Run

```bash
chmod +x seed.sh teardown.sh */seed.sh */teardown.sh lib/harness_cli.sh
./seed.sh
```

This runs:

1. `iacm-ansible/seed.sh` — Kubernetes SSH target, Ansible inventory and playbook, and Provision pipeline (created but not executed)
2. `template-sprawl/seed.sh` — near-duplicate approval templates + pipelines
3. `payment-api-deployments/seed.sh` — payment-api CD demo + mixed executions
4. `analyze-error/seed.sh` — broken ShellScript pipeline for Analyze Error / Help me fix YAML
5. `flexible-templates/seed.sh` — Stage + Pipeline templates with empty insert blocks + consumers

Run `./teardown.sh` to remove the other labs, then follow the [IaCM Ansible cleanup instructions](iacm-ansible/README.md#cleanup) separately.

### Options

```bash
SKIP_RUNS=true ./seed.sh       # create/update only, no executions
WAIT_TIMEOUT_S=600 ./seed.sh   # longer CLI --follow timeout
```

You can still run an individual lab from its folder. See each lab’s README for prompts.

### Auth note

Scripts export `HARNESS_API_KEY`, `HARNESS_ACCOUNT` / `HARNESS_ACCOUNT_ID`, `HARNESS_ORG`, and `HARNESS_DEFAULT_PROJECT` from your `MY_HARNESS_*` values. They do **not** use `harness auth setscope`.
