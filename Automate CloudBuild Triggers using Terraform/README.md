# Cloud Build trigger for GKE

The trigger builds an image from your repository, pushes it with the Cloud Build ID as its tag, and uses the manifests in your repository to deploy that image to GKE.

## Prerequisites

- Terraform 1.3 or newer.
- A Google Cloud project with Cloud Build and Artifact Registry APIs enabled. Enable the GKE API for deployment builds.
- A source repository connected to Cloud Build. For a legacy connection, set `cloud_build_repository_name` if the connected name differs from the GitHub slug. For a second-generation connection, set `connected_repository` and use the connection's region for `trigger_location`.
- For deployment builds, an existing GKE cluster. Set `gke_cluster_location` to its region or zone when it differs from the provider's `region`.
- An Artifact Registry repository writable by the Cloud Build service account. Configure `image_repository` for a dedicated registry path, or provision the repository that serves the default `gcr.io` path. For deployment builds, the service account also needs access to the target cluster.
- For deployment builds, Kubernetes manifests with an image reference matching the image repository, so `gke-deploy` can substitute the build's image.

## Configure and preview

Use Application Default Credentials for the Terraform runner, for example with `gcloud auth application-default login`. Supply a local credential file path through `sa_token` only when needed. Keep the credential file outside the repository.

From this directory, update the values in `terraform.tfvars` or override them in an ignored `local.auto.tfvars`. Set `sa_token = null` for Application Default Credentials if the tracked configuration contains a path.

The default trigger matches `main` only. Set `branch_pattern` to change it. The default Dockerfile is `Dockerfile`, the build context is `.`, and the manifests directory is `kubernetes/prod`. These paths are relative to the repository checkout.

```sh
terraform init
terraform fmt -check
terraform validate
terraform plan
```

Review the plan before applying it. Creating the trigger enables builds and deployments when matching commits arrive.

## Customize and inspect the trigger

Use `image_repository` for a dedicated Artifact Registry image path such as
`us-central1-docker.pkg.dev/my-project/my-repo/my-app`. Match that path in your
Kubernetes manifests. Supply the registry hostname and lowercase repository
path without a tag or digest. Configure tags separately with `image_tag_source`.
When `image_repository` is omitted, the module uses the project's `gcr.io` path.

For a zonal cluster, set `gke_cluster_location` to its zone and keep `region`
set to the provider region. For example, use `us-central1-a` and `us-central1`
respectively.

Set `included_files` and `ignored_files` to restrict builds in a monorepo.
Write globs relative to the source repository root, without a leading slash.
An empty include list allows changes anywhere in the repository, subject to
the ignore list. Cloud Build removes ignored paths before checking whether any
remaining changed file matches an include pattern.

For example, these filters start builds for changes under `app/`, changes under
`kubernetes/`, and edits to the root Dockerfile. Markdown-only changes are
excluded, including when the files are under `app/`.

```hcl
included_files = ["app/**", "kubernetes/**", "Dockerfile"]
ignored_files  = ["**/*.md"]
```

After applying, run `terraform output trigger_id` to look up the trigger and
`terraform output deployment_image_repository` to check the configured image path.

The trigger is created in `project_id` and `trigger_location`. The provider's
`region` and the GKE cluster's location are separate settings. When looking up
a trigger in a project other than your active gcloud project, pass
`--project=PROJECT_ID` along with `--region`.

## Test the trigger configuration

With Terraform 1.7 or later, run `terraform test` after `terraform init`.
The tests use a mocked Google provider and do not contact Google Cloud.

## Stage a disabled trigger

Copy `staged.auto.tfvars.example` to `staged.auto.tfvars` and replace the
example values. It overrides the tracked sample settings and starts with
`trigger_disabled = true`, so repository pushes cannot start builds. When the
configuration is ready to receive pushes, set it to `false` and review the
Terraform plan before applying the change.

`build_timeout_seconds` defaults to 3600 seconds and accepts whole numbers
from 1 to 86400.

## Customize the build

Set `deploy_to_gke = false` to build and push an image without running the GKE
deployment step. For image-only builds, omit the cluster inputs and Kubernetes manifests. If
you are overriding the sample variables, set `gke_cluster_name = null`.

Use `docker_build_target` to select a named stage in a multi-stage Dockerfile.
Set `build_disk_size_gb` to a whole number from 1 to 1000 if the build needs a
different worker disk size.

Set `build_queue_ttl_seconds` to limit how long a build waits for a worker.
This is separate from `build_timeout_seconds`, which limits execution time.

If the legacy source repository belongs to another Google Cloud project, set
`cloud_build_repository_project_id` to that project and ensure the trigger
has access to the source repository.

Choose `build_machine_type` to size the build worker and `build_logging`
to direct its logs. For example, `E2_HIGHCPU_8` selects an eight-vCPU worker,
and `CLOUD_LOGGING_ONLY` sends logs to Cloud Logging. When using
Cloud Logging, the build service account needs permission to write logs.

Use `build_tags`, such as `["staging", "release"]`, to filter build history.
Omitting these settings lets Cloud Build choose its default worker and logging
configuration and leaves builds untagged.

Set `trigger_description` to identify the trigger's purpose in the Cloud Build
console. To send logs to a dedicated bucket, set `build_logs_bucket` to a
`gs://` bucket URL and use a Cloud Storage logging mode such as `GCS_ONLY`.
The build service account needs permission to write to that bucket.

Set `require_build_approval = true` to queue matching builds for manual
approval in Cloud Build. This gates every step, including the image build
and any GKE deployment. An approver needs the Cloud Build Approver role.

If you set a log bucket, choose a mode that writes to Cloud Storage, such as
`GCS_ONLY`. Cloud Logging-only and disabled logging modes cannot use a bucket.

Set `build_service_account` to an existing service account resource name in
the form `projects/PROJECT_ID/serviceAccounts/ACCOUNT_EMAIL`. The Terraform
runner needs permission to act as that account. The account needs the permissions
used by the build steps and the selected logging destination. Use
`CLOUD_LOGGING_ONLY`, `NONE`, or a user-owned log bucket.

Use `docker_build_args` for non-secret Dockerfile `ARG` values, such as
`{ APP_MODE = "production" }`. Cloud Build configuration and Terraform state
can expose these values.

Set `docker_pull_base_images = true` to check for newer base images or
`docker_no_cache = true` to rebuild without cached layers. These switches
can be used independently. Use `docker_build_platform` to select a single
target platform such as `linux/arm64`. The worker must support that platform
natively or through configured emulation.

Use `trigger_tags` to organize the trigger itself and `build_tags` to label
the builds it starts. For builds that write logs to Cloud Storage, set
`build_log_streaming` to `STREAM_ON` or `STREAM_OFF` to control streaming.
Set `record_source_sha256 = true` to request SHA-256 source provenance.

Use `step_timeout_seconds` to limit individual stages, for example
`{ build-image = 600, push-image = 180, deploy-to-gke = 300 }`. Each value
must fit within `build_timeout_seconds`. Omitted steps use Cloud Build's
default timeout behavior. Omit `deploy-to-gke` for image-only builds.

## Trigger builds from Git tags

Set `tag_pattern` to match Git tags instead of branches. For instance,
`^v[0-9]+[.][0-9]+[.][0-9]+$` matches version tags such as `v1.2.3`.
Omit the tag pattern to keep branch matching. Set `invert_ref_pattern = true`
to trigger on names that fall outside the selected pattern.

Use `docker_image_labels` to attach non-secret metadata to the published image,
for example `{ "org.opencontainers.image.title" = "Example app" }`.
GKE deployments require a nonblank `k8s_manifests_directory`. Setting
`build_log_streaming = "STREAM_ON"` requires a logging mode that writes to
Cloud Storage.

The plan also shows `source_repository_name` and `build_image_template`.
Use `source_repository_name` for a legacy source and `connected_repository`
for a second-generation source. `deployment_image_repository` is the untagged
registry path. `build_image_template` adds the configured tag expression,
which Cloud Build resolves from the build ID or source commit SHA at runtime.

## Run builds in a private worker pool

Set `build_worker_pool` to an existing pool's resource name, for example
`projects/build-infra/locations/us-central1/workerPools/private-builds`.
The build needs permission to use the pool. If you set a regional
`trigger_location`, use the same region as the pool. The default trigger
location is `global`. Confirm that your source integration supports the
trigger location before applying.

For private pools, configure machine type and disk size on the pool. Leave
`build_machine_type` and `build_disk_size_gb` unset in the trigger. Use the trigger ID, location, and project outputs to look up the deployed trigger.

```sh
gcloud builds triggers describe "$(terraform output -raw trigger_id)" \
  --region="$(terraform output -raw trigger_location)" \
  --project="$(terraform output -raw trigger_project_id)"
```

## Use a second-generation repository

Set `connected_repository` to the resource name of a repository already
linked to Cloud Build. Set `trigger_location` to the same region.

```hcl
trigger_location     = "us-central1"
connected_repository = "projects/example-project/locations/us-central1/connections/github/repositories/example-app"
```

When migrating an existing trigger, review whether Terraform plans to replace
it. If you must avoid an interruption, create a second trigger under a distinct
name with `trigger_disabled = true`, validate its settings, and then switch
which trigger is enabled. Keeping only one enabled avoids duplicate builds.

The trigger uses the existing branch or tag filter for push events. If you
omit `github_repo_url`, Terraform derives the default image name from the
connected repository resource name. The plan reports the connected resource in the
`connected_repository` output.

### Preview an image-only trigger

Copy `connected-image.auto.tfvars.example` to `connected-image.auto.tfvars`.
Use this example on its own or combine the desired settings into one override
file. Replace the sample project, connected repository, and Artifact Registry
path, then review `terraform plan`. The example starts with the trigger
disabled and skips GKE deployment.

If Terraform cannot derive a valid image name from the repository, set
`image_repository` to the full untagged registry path. The build and push
steps both use that path.

## Troubleshoot a push that does not start a build

Check the trigger in its configured project and region. Confirm it is enabled
and references the repository that received the push. Then check whether the
push updated a branch or a tag, whether the selected pattern matches that ref,
and whether `invert_ref_pattern` reverses the result. For branch pushes, check
changed paths against `included_files` and `ignored_files`. If manual approval
is enabled, look for a pending build in Cloud Build before retrying the push.

If a build appears in history, open its status and logs before changing the
trigger filters. A build that expired before execution points to
`build_queue_ttl_seconds` and worker availability. For a failed build, check
which stage failed: `build-image`, `push-image`, or `deploy-to-gke`. A push
failure calls for checking the registry path and service account permissions.
A rollout failure calls for checking the cluster location and the image path
in the manifests.

Set `image_tag_source = "$COMMIT_SHA"` to tag each image by source revision.
Rebuilding the same revision reuses its tag, which requires a registry that
permits overwriting tags. The default `$BUILD_ID` gives each build its own tag.

Use `trigger_project_id` together with `trigger_location` and `trigger_id`
to look up the trigger independently of the active gcloud configuration.

## Configure a legacy trigger by repository name

You can use the connected name directly when a legacy source is already
registered in Cloud Build. Set `github_repo_url = null` if you use the tracked
sample variables as a starting point.

```hcl
cloud_build_repository_name = "connected-app"
github_repo_url             = null
```

Enter the connected name exactly as Cloud Build shows it. With no URL,
Terraform derives the default image name from the connected name in lowercase.
Set `image_repository` explicitly if you need a different registry path.
