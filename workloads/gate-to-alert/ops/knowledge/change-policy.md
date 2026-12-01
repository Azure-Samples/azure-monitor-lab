# Gate-to-alert change policy

## Allowed only after explicit approval in the Azure SRE Agent portal

- Roll back `alert-engine` to a previously verified image and source SHA.
- Restart an `alert-engine` Container Apps revision.

For either action, use the protected G2A GitHub Actions workflow and verify
that the target is `rg-g2a-lab` and the app is `alert-engine`. Read back the
result and verify recovery from live telemetry.

## Never perform

- Any write outside `rg-g2a-lab`.
- Database restart, scale, stop, failover, or configuration update.
- Network, firewall, or role-assignment changes.
- Delete any Azure resource.
- Direct Azure writes outside the protected GitHub Actions workflow.
- Any action that approves another agent action.

When evidence or authorization is insufficient, stop and request a human
decision.
