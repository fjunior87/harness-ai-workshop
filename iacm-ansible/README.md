# IaCM with Ansible: Hello World

Seed a private Harness Code repo, an IaCM playbook registration and static inventory, a project File secret for SSH, and a Provision pipeline. The playbook connects to a Linux pod over SSH, writes a greeting on the target, and shows it in the Harness logs. No Terraform workspace is needed; the seed creates the target before the pipeline runs.

## Prerequisites

- Set the `MY_HARNESS_*` variables from the [workshop README](../README.md). The service account needs project access to create and edit pipelines, secrets, Code repositories and commits, and IaCM inventories and playbooks. The account must have Harness Code and [IaCM Ansible](https://developer.harness.io/infrastructure-as-code-management/use-iacm/configuration-management/get-started) enabled.
- Install the Harness CLI, `kubectl`, `ssh-keygen`, `curl`, and `jq`. Use an existing, dedicated workshop namespace (one per Harness project) that can pull the LinuxServer OpenSSH image and allows its container to initialize as root. The SSH login itself is unprivileged and key-only.
- Use a Harness Kubernetes cluster connector that points to the **same cluster** as your `kubectl` context. It must be able to start pipeline pods in the workshop namespace. Allow those pods to reach the `iacm-ansible-target` ClusterIP service on TCP 2222. The service is not exposed outside the cluster; the lab accepts the server's SSH host key on first use and is intended for a trusted workshop cluster.

## Seed and run

```bash
export IACM_ANSIBLE_KUBE_CONTEXT=workshop-cluster
export IACM_ANSIBLE_NAMESPACE=workshop-ansible
export IACM_ANSIBLE_CONNECTOR=workshop_k8s
./iacm-ansible/seed.sh
```

Use an `account.` or `org.` prefix if the connector isn't project-scoped. The seed stops once resources are ready; it never starts a pipeline execution. In the same Harness project, run **IaCM Ansible Provision** and check **Run Hello World** for `Hello, world from Harness IaCM and Ansible!` and a recap with one successful host.

Re-running the seed preserves the Harness Code file and migrates the old workshop SSH key setting to the inventory's **Variables** tab if needed. The variable references a project File secret. IaCM stores the secret identifier `iacm_ansible_workshop_key_file` as the relative filename; the runner adds `/harness/` itself. The legacy Text secret is left intact.

Each seed run rotates the client SSH key and restarts the target pod, so don't re-seed during a pipeline run. The private key is uploaded directly to Harness and removed from local scratch on exit. Only the public key is sent to Kubernetes.

## Override the greeting from the inventory

1. In the lab project, open **IaCM → Inventories → Workshop Ansible Target → Variables**.
2. Under **Ansible Variables**, add a **String** named `workshop_greeting`, set its value (for example, `Hello from my workshop!`), and select **Save Changes**.
3. Run **IaCM Ansible Provision** again. **Run Hello World** now logs your greeting. Remove the inventory variable to restore the default. Use non-sensitive text because the greeting appears in the logs.

If you seeded the lab before inventory overrides were supported, commit the updated `hello-world.yml` to the branch the playbook uses in Harness Code. Re-seeding does not overwrite the file. Remove any `workshop_greeting` override from the playbook's **Variables** tab so the inventory value can take effect.

## Cleanup

Delete in dependency order in the Harness project: pipeline `iacm_ansible_provision`, registered playbook `iacm_ansible_workshop_playbook`, inventory `iacm_ansible_workshop_inventory`, and File secret `iacm_ansible_workshop_key_file`. If present and no longer referenced, also remove the legacy Text secret `iacm_ansible_workshop_key`. Keep the `iacm-ansible-workshop` repo if you want to retain participant commits; otherwise delete it as well.

Remove only the lab workload and service, not the namespace:

```bash
kubectl --context "$IACM_ANSIBLE_KUBE_CONTEXT" --namespace "$IACM_ANSIBLE_NAMESPACE" \
  delete deployment/iacm-ansible-target service/iacm-ansible-target
```
