# Contributing

Thanks for your interest in improving the **Azure Observability Lab**! This is a
community demo project for learning Azure Monitor and Microsoft Sentinel, and
contributions that make it clearer, more reliable, or more useful for demos,
microhacks, and hackathons are very welcome.

## Ways to contribute

- **Report bugs** — open an issue describing what you deployed, what you
  expected, and what happened (include the IaC path: Bicep or Terraform, and the
  stage).
- **Suggest scenarios** — new demo scenarios or improvements to existing ones.
- **Improve docs** — fixes to the README, stage guides, or `docs/DEMO-SCENARIOS.md`.
- **Fix code** — Bicep/Terraform modules, PowerShell scripts, or the sample
  workloads.

## Before you start

1. Search existing issues/PRs to avoid duplicates.
2. For anything non-trivial, open an issue first to discuss the approach.

## Ground rules (please read)

This repo is built around the principle that **it ships zero secrets**. When
contributing:

- **Never commit** `lab.config.json`, `.azure-target.json`,
  `main.parameters.json`, `*.tfvars`, `*.tfstate*`, `.rbac-demo-config.json`,
  or any `*.log`. These are already gitignored — keep them that way.
- **Never hardcode** subscription IDs, tenant IDs, object IDs, emails,
  passwords, or connection strings. Use the `lab.config.json` →
  `scripts/sync-config.ps1` flow, or parameters/variables.
- Keep Bicep and Terraform **feature-equivalent** and aligned on the same stage
  boundaries (A–E).
- Prefer **placeholders** (`<YOUR-SUBSCRIPTION-ID>`, `your.alias@example.com`)
  in any example or template files.
- Pin external GitHub Actions and reusable workflow references to full-length
  40-character commit SHAs, not mutable tags or branches. Keep the version in an
  inline comment for readability.

## Development workflow

1. Fork the repo and create a feature branch:
   `git checkout -b feature/short-description`.
2. Make your changes.
3. Validate what you touched:
   - **Bicep:** `az bicep build --file infra/main.bicep` (and any stage files
     you changed under `infra/stages/`).
   - **Terraform:** `terraform fmt -check` and `terraform validate` in
     `terraform/`.
   - **PowerShell:** make sure scripts still parse (e.g. run with `-WhatIf`
     where supported) and don't introduce hardcoded values.
4. Test a real deployment into **your own** subscription where practical, then
   tear it down with `scripts/teardown.ps1`.
5. Commit with a clear message and either push directly to `integration` or open a
  pull request against it, describing the change and how you validated it. Do not
  target `main` directly.

## Deployment agents (VS Code)

For guided setup and deployment, select
**[Lab Deployment Assistant](agents/lab-deployment-assistant.agent.md)**.
It first asks whether to use your private config or gather the required
parameters and stage enablements in chat. Complete configs still require stage
confirmation; partial or missing configs lead to guided questions, not silent
defaults. It previews approved deployments, completes selected setup, and
troubleshoots failures before proposing separately approved corrections.
Use the [README starter prompt](../README.md#guided-deployment-in-vs-code).

When changing this agent, check its VS Code picker/frontmatter and relative
links. In plan-only chats, exercise complete config, missing/partial config,
malformed config or non-Boolean stage flags, and cancel/decline. Confirm no
provisioning or private-config writes happen before approval and no secret is
requested in chat. With sanitized failure details, verify that diagnosis stays
read-only and a retry or correction requires approval. These manual behavior
checks do not prove a live deployment or replace host permissions.

### Deployment rehearsal agents

Select one of these workspace agents in VS Code Chat to test deployment paths
other than the scripted one-shot:

- **[Lab Portal Deployment Test](agents/lab-portal-deployment-test.agent.md)**:
  exercises the actual Deploy to Azure wizard and PowerShell Cloud Shell
  completion. Requires browser automation tools enabled in the chat session;
  otherwise it requests manual assistance and records the unverified UI steps.
  The README button tests published `main`, not unpublished checkout changes.
- **[Lab Staged Deployment Test](agents/lab-staged-deployment-test.agent.md)**:
  rehearses progressive Bicep or Terraform stages, per-stage previews,
  completion scripts, and acceptance checks. Bicep is the recommended starting
  route; optional integrations require explicit selection.

Start with "Prepare a test plan only; do not deploy." For a live rehearsal,
specify the deployment route and selected stages/features, then confirm a fresh
test resource group and prefix separate from your existing lab. Both agents
require approval for provisioning, permission-changing completion steps, and
cleanup; neither substitutes `scripts/deploy.ps1` for the path under test.
They report evidence and incomplete checks rather than treating infrastructure
success as an end-to-end pass. These are guided, potentially billable live tests,
not deterministic CI checks, and agent instructions do not replace tool approval
or Azure permissions. No model or machine-specific MCP configuration is required
by the agent files.

## Branch promotion

The release route is `dev -> integration -> main`. Feature branches also target
`integration`. Use integration to rehearse the combined changes and validate the
lab before a maintainer manually promotes it.

- `dev` remains the normal development branch.
- `integration` accepts direct fast-forward pushes and pull requests. Force-pushes
  and deletion are blocked.
- `main` has the same protections and additionally requires the
  **Integration promotion gate**. Only this repository's `integration` branch
  can pass it; a fork branch with the same name is not accepted.
- GitHub permits opening PRs from other branches, but the policy automatically
  closes those targeting `main`. Reopen the change against `integration`.
- Keep integration current with main through a `main -> integration` PR
  after promotion. Merge commits preserve the shared branch ancestry. Update
  dev from integration before starting the next development cycle.
- For `integration -> main`, integration must already contain the latest
  main commit. CI tests the PR's combined result; the source gate checks live
  PR metadata, validates that PR's exact test-merge commit, and reports the
  required status against the validated integration head.
- A passing gate does not perform a merge or prove a live deployment was tested.
  Complete the lab rehearsal and explicitly merge the promotion PR yourself.

The privileged source check uses `pull_request_target` and checks out only its
trusted workflow revision. It never runs PR code. Test jobs use read-only
permissions. Missing checks and API failures block promotion; if GitHub has not
computed a conflict-free test merge yet, resolve conflicts or rerun the check.

Required independent approvals are not enabled until another maintainer is
available. Administrators can still edit repository rules. These protections are
not a security boundary against an administrator changing policy or a trusted
writer deliberately replacing CI checks. Review workflow changes carefully and
add independent/code-owner review when a second maintainer is available.

## Pull request checklist

- [ ] No secrets, real IDs, emails, or passwords added (check your diff).
- [ ] Bicep builds / Terraform validates (for the paths you touched).
- [ ] Docs updated if behavior or deployment steps changed.
- [ ] Bicep and Terraform kept in sync if you changed deployed resources.

## Code of Conduct

By participating, you agree to abide by the [Code of Conduct](CODE_OF_CONDUCT.md).
