# Terraform State and Drift Handling

Terraform state maps configuration resources to real infrastructure. Treat it as operational data: protect it, coordinate access, and avoid editing it manually.

## Remote state recommendations

- Use a remote backend that supports locking and access control.
- Enable encryption at rest and in transit where supported by the backend.
- Restrict state access to the smallest practical group; state can contain sensitive values.
- Enable versioning or another recovery mechanism for the state storage location.
- Do not commit state files, plan files, credentials, or backend secrets to Git.

## Safe change workflow

1. Confirm the active workspace and backend before making changes.
2. Pull the latest configuration and review the intended change.
3. Run `terraform fmt -check -recursive`.
4. Initialize the working directory with `terraform init`.
5. Run `terraform validate`.
6. Create a saved plan with `terraform plan -out=tfplan`.
7. Review resource additions, updates, and destructions before approval.
8. Apply the reviewed plan in the intended environment.
9. Verify the resulting infrastructure and retain the plan/apply logs according to team policy.

A saved plan should be treated as sensitive because it can contain configuration and sensitive values.

## Detecting drift

Run `terraform plan` to compare configuration and state with the provider's observed infrastructure. Investigate unexpected changes before applying anything.

Common causes include:
- Manual changes made outside Terraform.
- Changes made by another automation pipeline.
- Provider defaults or API-side normalization.
- Configuration that no longer matches the deployed resource.

Do not automatically apply a plan simply because drift is detected. First establish whether the external change was intentional.

## Recovery and state operations

- Back up the state using the backend's supported mechanism before recovery work.
- Prefer normal configuration changes over direct state editing.
- Use `terraform state list` and `terraform state show ADDRESS` for inspection.
- Use `terraform import` when bringing an existing resource under management, then update configuration to match.
- Use `terraform state rm` only when intentionally removing a binding from state; it does not delete the real infrastructure.
- Use state push or manual state-file replacement only as a controlled recovery action with a verified backup.

## Team coordination

Use one controlled apply path per environment. Backend locking reduces concurrent state writes, but it does not replace deployment coordination or code review.

## Completion checklist

- [ ] Correct backend and workspace confirmed.
- [ ] State backup/recovery path known.
- [ ] Formatting and validation completed.
- [ ] Plan reviewed for destructive changes.
- [ ] Apply performed by the approved workflow.
- [ ] Infrastructure behavior verified after apply.
