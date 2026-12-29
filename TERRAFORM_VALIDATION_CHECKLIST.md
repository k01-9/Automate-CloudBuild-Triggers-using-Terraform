# Terraform and Cloud Build Validation Checklist

Use this checklist before applying infrastructure changes that configure Cloud Build triggers and image deployment.

## 1. Format and initialize

Run these commands from the directory containing the Terraform configuration:

```bash
terraform fmt -check -recursive
terraform init -backend=false
```

Use the project's normal backend configuration for a real deployment. The `-backend=false` option is suitable for a local validation pass that does not initialize the configured remote backend.

## 2. Validate configuration

```bash
terraform validate
terraform plan
```

Review the plan before applying it. Confirm that resource changes match the intended trigger, repository, build configuration, and deployment target.

## 3. Review configuration inputs

- Confirm the Google Cloud project and region.
- Confirm the source repository and trigger event.
- Verify that substitutions and image tags are defined consistently.
- Check that the target GKE cluster and namespace already exist when the configuration expects them to exist.
- Ensure service accounts have only the permissions required by the build and deployment steps.

## 4. Protect secrets and state

- Do not commit service-account keys, tokens, or secret values.
- Pass sensitive values through an approved secret-management mechanism.
- Treat Terraform state as sensitive and restrict access to its backend.
- Keep local state, plan files, and credential files out of version control.

## 5. Apply and verify

Only after reviewing the plan and confirming the target project:

```bash
terraform apply
```

After the apply completes, inspect the Cloud Build trigger and run a controlled test build. Confirm the resulting image reference and verify the deployment in the target cluster.

## 6. Troubleshooting

- **Trigger does not start:** check the repository event, branch filter, and trigger configuration.
- **Build fails:** inspect the Cloud Build step logs and image build context.
- **Push fails:** verify registry permissions and the image repository path.
- **Deployment fails:** check cluster access, deployment identity, and target resource names.

Do not treat a successful Terraform apply as proof that the application build and deployment succeeded; verify those stages separately.
