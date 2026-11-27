# Lab: Flexible Templates (Insert Step / Insert Stage)

Practice extending shared templates **without forking**: the platform team owns Stage and Pipeline templates with `insert` blocks; app teams add their own step or stage only where allowed.

## Hard prerequisite — feature flags

This lab requires both flags on the **account**:

- `PIE_FLEXIBLE_TEMPLATES`
- `PIE_FLEXIBLE_TEMPLATES_PHASE2`

Ask Harness support to enable them before the workshop. Seeding or using insert blocks fails if they are off.

## What gets created

| Kind | Identifier |
|------|------------|
| Stage template (Custom + insert step between two ShellScripts) | `flexible_stage_with_insert` |
| Pipeline template (two Custom stages + insert stage between them) | `flexible_pipeline_with_insert` |
| Pipeline using the stage template (insert **empty**) | `flexible_stage_consumer` |
| Pipeline using the pipeline template (insert **empty**) | `flexible_pipeline_consumer` |

Tags: `workshop: flexible-templates`, templates also `purpose: flexible-insert`. Template `versionLabel`: `"1"`.

## Prerequisites

- [Harness CLI](https://github.com/harness/cli) on `PATH`
- Workshop project already exists
- Feature flags above enabled
- Env vars:

```bash
export MY_HARNESS_ACCOUNT="<accountId>"
export MY_HARNESS_ORG="<orgIdentifier>"
export MY_HARNESS_PROJECT="<projectIdentifier>"
export MY_HARNESS_SAT="<service account token>"
# optional
# export MY_HARNESS_BASE_URL="https://app.harness.io"
```

## Seed your project

```bash
chmod +x seed.sh teardown.sh
./seed.sh
```

Re-running updates the same identifiers (idempotent). No executions are started by seed — you run after filling inserts.

Or use the top-level `workshop/seed.sh`.

## Lab steps (~7 minutes)

1. **Stage insert** — Open pipeline `flexible_stage_consumer`. In the insert step block, add a **Shell Script** step (e.g. `echo team-check`). Save.
2. **Stage insert run** — Run the pipeline. Confirm Platform Start → your step → Platform End. Open the stage template and confirm version is still `"1"`.
3. **Pipeline insert** — Open pipeline `flexible_pipeline_consumer`. In the insert stage block, add a **Custom** or **Approval** stage. Save.
4. **Pipeline insert run** — Run the pipeline. Confirm Platform Stage A → your stage → Platform Stage B. Confirm the pipeline template version is still `"1"`.
5. **Check yourself** — Could you add a step/stage anywhere else? Did either template get a new version?

### Stretch

Clear an insert (leave empty) and run again. The pipeline should succeed without the extra step/stage.

## Teardown

```bash
./teardown.sh
```

Deletes the two consumer pipelines first, then both templates.

## Facilitator notes

- Custom stages + Shell Script only — no connectors, services, or environments.
- Inserts are intentionally **empty** so attendees fill them; that is the exercise.
- Docs: [Insert step and stage in existing Template](https://developer.harness.io/harness-platform/use-harness-platform/templates/inject-step-stage-templates).
