mock_provider "google" {}

variables {
  project_id       = "example-project"
  github_repo_url  = "https://github.com/example/example-app.git"
  gke_cluster_name = "example-cluster"
  sa_token         = null
}

run "default_trigger" {
  command = plan

  assert {
    condition     = !google_cloudbuild_trigger.github_trigger.disabled && google_cloudbuild_trigger.github_trigger.build[0].timeout == "3600s"
    error_message = "The default trigger should be enabled with a one-hour build timeout."
  }

  assert {
    condition     = output.deployment_image_repository == "gcr.io/example-project/example-app"
    error_message = "The default image path should use the GitHub repository slug."
  }
}

run "custom_trigger" {
  command = plan

  variables {
    trigger_disabled      = true
    build_timeout_seconds = 900
    image_repository      = "us-central1-docker.pkg.dev/example-project/images/example-app"
    gke_cluster_location  = "us-central1-a"
    included_files        = ["app/**"]
  }

  assert {
    condition     = google_cloudbuild_trigger.github_trigger.disabled && google_cloudbuild_trigger.github_trigger.build[0].timeout == "900s"
    error_message = "The plan should preserve the requested disabled state and timeout."
  }

  assert {
    condition     = contains(google_cloudbuild_trigger.github_trigger.build[0].step[2].args, "us-central1-a") && output.deployment_image_repository == var.image_repository
    error_message = "The plan should use the configured GKE zone and standalone image path."
  }
}

run "image_only_build" {
  command = plan

  variables {
    gke_cluster_name    = null
    deploy_to_gke       = false
    docker_build_target = "production"
    build_disk_size_gb  = 150
  }

  assert {
    condition     = length(google_cloudbuild_trigger.github_trigger.build[0].step) == 2 && google_cloudbuild_trigger.github_trigger.build[0].step[1].args[0] == "push"
    error_message = "Image-only builds should publish the image without a deployment step."
  }

  assert {
    condition     = contains(google_cloudbuild_trigger.github_trigger.build[0].step[0].args, "--target") && contains(google_cloudbuild_trigger.github_trigger.build[0].step[0].args, "production")
    error_message = "The Docker build should select the requested stage."
  }

  assert {
    condition     = google_cloudbuild_trigger.github_trigger.build[0].options[0].disk_size_gb == 150
    error_message = "The planned build should use the requested worker disk size."
  }
}

run "queue_and_source_configuration" {
  command = plan

  variables {
    build_queue_ttl_seconds           = 600
    cloud_build_repository_project_id = "example-source-project"
  }

  assert {
    condition     = google_cloudbuild_trigger.github_trigger.build[0].queue_ttl == "600s"
    error_message = "The build should expire after ten minutes in the queue."
  }

  assert {
    condition     = google_cloudbuild_trigger.github_trigger.trigger_template[0].project_id == "example-source-project"
    error_message = "The repository project should be set independently of the trigger project."
  }

  assert {
    condition     = [for step in google_cloudbuild_trigger.github_trigger.build[0].step : step.id] == ["build-image", "push-image", "deploy-to-gke"]
    error_message = "Build stages should be named and ordered from build through deployment."
  }
}

run "reject_fractional_queue_timeout" {
  command = plan

  variables {
    build_queue_ttl_seconds = 12.5
  }

  expect_failures = [var.build_queue_ttl_seconds]
}

run "worker_and_logging_options" {
  command = plan

  variables {
    build_machine_type = "E2_HIGHCPU_8"
    build_logging      = "CLOUD_LOGGING_ONLY"
    build_tags         = ["staging", "release"]
  }

  assert {
    condition = (
      google_cloudbuild_trigger.github_trigger.build[0].options[0].machine_type == "E2_HIGHCPU_8" &&
      google_cloudbuild_trigger.github_trigger.build[0].options[0].logging == "CLOUD_LOGGING_ONLY"
    )
    error_message = "Worker and logging options should work together without a disk size override."
  }

  assert {
    condition     = toset(google_cloudbuild_trigger.github_trigger.build[0].tags) == toset(["staging", "release"])
    error_message = "Both requested tags should appear on the build."
  }
}

run "reject_invalid_logging_mode" {
  command = plan

  variables {
    build_logging = "STDOUT"
  }

  expect_failures = [var.build_logging]
}

run "require_cluster_for_deployment" {
  command = plan

  variables {
    gke_cluster_name = null
  }

  expect_failures = [google_cloudbuild_trigger.github_trigger]
}

run "custom_trigger_metadata_and_log_bucket" {
  command = plan

  variables {
    trigger_description = "Build the staging image"
    build_logs_bucket   = "gs://example-build-logs"
    build_logging       = "GCS_ONLY"
  }

  assert {
    condition     = google_cloudbuild_trigger.github_trigger.description == "Build the staging image"
    error_message = "The trigger should carry the configured description."
  }

  assert {
    condition     = google_cloudbuild_trigger.github_trigger.build[0].logs_bucket == "gs://example-build-logs"
    error_message = "Build logs should use the configured Cloud Storage bucket."
  }
}

run "manual_approval_enabled" {
  command = plan

  variables {
    require_build_approval = true
  }

  assert {
    condition     = google_cloudbuild_trigger.github_trigger.approval_config[0].approval_required
    error_message = "The trigger should require approval before running."
  }
}

run "reject_incompatible_log_bucket" {
  command = plan

  variables {
    build_logs_bucket = "gs://example-build-logs"
    build_logging     = "CLOUD_LOGGING_ONLY"
  }

  expect_failures = [google_cloudbuild_trigger.github_trigger]
}

run "reject_blank_branch_pattern" {
  command = plan

  variables {
    branch_pattern = " "
  }

  expect_failures = [var.branch_pattern]
}

run "custom_identity_and_docker_args" {
  command = plan

  variables {
    build_service_account = "projects/example-project/serviceAccounts/build@example-project.iam.gserviceaccount.com"
    build_logging         = "CLOUD_LOGGING_ONLY"
    docker_build_args     = { APP_LABEL = "example $APP" }
  }

  assert {
    condition     = google_cloudbuild_trigger.github_trigger.service_account == var.build_service_account
    error_message = "The trigger should use the requested build service account."
  }

  assert {
    condition = (
      contains(google_cloudbuild_trigger.github_trigger.build[0].step[0].args, "--build-arg") &&
      contains(google_cloudbuild_trigger.github_trigger.build[0].step[0].args, "APP_LABEL=example $$APP")
    )
    error_message = "Docker build arguments should preserve literal dollars through Cloud Build substitution."
  }
}

run "reject_default_log_storage_with_custom_identity" {
  command = plan

  variables {
    build_service_account = "projects/example-project/serviceAccounts/build@example-project.iam.gserviceaccount.com"
  }

  expect_failures = [google_cloudbuild_trigger.github_trigger]
}

run "docker_build_controls_and_literal_paths" {
  command = plan

  variables {
    docker_pull_base_images = true
    docker_no_cache         = true
    docker_build_platform   = "linux/arm64"
    dockerfile_path         = "app$src/Dockerfile"
    build_context           = "app$src"
    k8s_manifests_directory = "deploy$prod"
  }

  assert {
    condition = google_cloudbuild_trigger.github_trigger.build[0].step[0].args == tolist([
      "build", "-f", "app$$src/Dockerfile", "-t",
      "gcr.io/example-project/example-app:$BUILD_ID",
      "--pull", "--no-cache", "--platform", "linux/arm64", "app$$src",
    ])
    error_message = "The Docker arguments should include opted-in flags and preserve literal paths."
  }

  assert {
    condition     = contains(google_cloudbuild_trigger.github_trigger.build[0].step[2].args, "deploy$$prod")
    error_message = "The manifest path should preserve the literal dollar sign."
  }
}

run "reject_multiple_docker_platforms" {
  command = plan

  variables {
    docker_build_platform = "linux/amd64,linux/arm64"
  }

  expect_failures = [var.docker_build_platform]
}

run "trigger_tags_streaming_and_provenance" {
  command = plan

  variables {
    trigger_tags         = ["payments"]
    build_tags           = ["release"]
    build_logs_bucket    = "gs://example-build-logs"
    build_logging        = "GCS_ONLY"
    build_log_streaming  = "STREAM_ON"
    record_source_sha256 = true
  }

  assert {
    condition = (
      toset(google_cloudbuild_trigger.github_trigger.tags) == toset(["payments"]) &&
      toset(google_cloudbuild_trigger.github_trigger.build[0].tags) == toset(["release"])
    )
    error_message = "Trigger tags and build tags should be configured independently."
  }

  assert {
    condition = (
      google_cloudbuild_trigger.github_trigger.build[0].options[0].log_streaming_option == "STREAM_ON" &&
      toset(google_cloudbuild_trigger.github_trigger.build[0].options[0].source_provenance_hash) == toset(["SHA256"])
    )
    error_message = "The build should request log streaming and SHA-256 source provenance."
  }
}

run "per_step_timeouts" {
  command = plan

  variables {
    step_timeout_seconds = { build-image = 600, push-image = 180, deploy-to-gke = 300 }
  }

  assert {
    condition     = [for step in google_cloudbuild_trigger.github_trigger.build[0].step : step.timeout] == ["600s", "180s", "300s"]
    error_message = "Each step should receive its configured time limit."
  }
}

run "reject_step_timeout_larger_than_build" {
  command = plan

  variables {
    build_timeout_seconds = 300
    step_timeout_seconds  = { build-image = 600 }
  }

  expect_failures = [google_cloudbuild_trigger.github_trigger]
}

run "reject_deployment_timeout_for_image_only_build" {
  command = plan

  variables {
    deploy_to_gke        = false
    step_timeout_seconds = { deploy-to-gke = 300 }
  }

  expect_failures = [google_cloudbuild_trigger.github_trigger]
}

run "reject_blank_docker_inputs" {
  command = plan

  variables {
    dockerfile_path = " "
    build_context   = ""
  }

  expect_failures = [var.dockerfile_path, var.build_context]
}

run "release_tag_trigger" {
  command = plan

  variables {
    tag_pattern        = "^v[0-9]+"
    invert_ref_pattern = true
  }

  assert {
    condition = (
      google_cloudbuild_trigger.github_trigger.trigger_template[0].tag_name == "^v[0-9]+" &&
      google_cloudbuild_trigger.github_trigger.trigger_template[0].invert_regex &&
      google_cloudbuild_trigger.github_trigger.trigger_template[0].branch_name == null
    )
    error_message = "Tag matching should replace the branch filter and honor inversion."
  }
}

run "reject_invalid_tag_pattern" {
  command = plan

  variables {
    tag_pattern = "["
  }

  expect_failures = [var.tag_pattern]
}

run "reject_invalid_trigger_name" {
  command = plan

  variables {
    cloud_build_trigger_name = "-staging"
  }

  expect_failures = [var.cloud_build_trigger_name]
}

run "image_labels" {
  command = plan

  variables {
    docker_image_labels = { "org.opencontainers.image.title" = "Example $Image" }
  }

  assert {
    condition = (
      contains(google_cloudbuild_trigger.github_trigger.build[0].step[0].args, "--label") &&
      contains(google_cloudbuild_trigger.github_trigger.build[0].step[0].args, "org.opencontainers.image.title=Example $$Image")
    )
    error_message = "The image label should reach Docker with the dollar sign escaped for Cloud Build."
  }
}

run "reject_missing_manifest_path" {
  command = plan

  variables {
    k8s_manifests_directory = null
  }

  expect_failures = [google_cloudbuild_trigger.github_trigger]
}

run "reject_streaming_without_cloud_storage" {
  command = plan

  variables {
    build_log_streaming = "STREAM_ON"
    build_logging       = "CLOUD_LOGGING_ONLY"
  }

  expect_failures = [google_cloudbuild_trigger.github_trigger]
}

run "resolved_source_and_image_outputs" {
  command = plan

  variables {
    cloud_build_repository_name = "connected-example-app"
    image_repository            = "us-central1-docker.pkg.dev/example-project/images/example-app"
  }

  assert {
    condition = (
      output.source_repository_name == "connected-example-app" &&
      output.source_repository_name == google_cloudbuild_trigger.github_trigger.trigger_template[0].repo_name
    )
    error_message = "The output should report the same source repository as the trigger."
  }

  assert {
    condition = (
      output.build_image_template == "us-central1-docker.pkg.dev/example-project/images/example-app:$BUILD_ID" &&
      output.build_image_template == google_cloudbuild_trigger.github_trigger.build[0].step[1].args[1]
    )
    error_message = "The image template should match the reference passed to Docker push."
  }
}

run "reject_invalid_project_and_source_inputs" {
  command = plan

  variables {
    project_id      = " example-project"
    github_repo_url = " "
  }

  expect_failures = [var.project_id, var.github_repo_url]
}

run "reject_invalid_provider_region_and_cluster_location" {
  command = plan

  variables {
    region               = ""
    gke_cluster_location = "us-central1-a "
  }

  expect_failures = [var.region, var.gke_cluster_location]
}

run "regional_private_pool" {
  command = plan

  variables {
    trigger_location  = "us-central1"
    build_worker_pool = "projects/build-infra/locations/us-central1/workerPools/private-builds"
  }

  assert {
    condition = (
      google_cloudbuild_trigger.github_trigger.location == "us-central1" &&
      output.trigger_location == "us-central1" &&
      google_cloudbuild_trigger.github_trigger.build[0].options[0].worker_pool == var.build_worker_pool
    )
    error_message = "The trigger and worker pool should both use the requested region."
  }
}

run "reject_mismatched_private_pool_region" {
  command = plan

  variables {
    trigger_location  = "us-central1"
    build_worker_pool = "projects/build-infra/locations/us-east1/workerPools/private-builds"
  }

  expect_failures = [google_cloudbuild_trigger.github_trigger]
}

run "reject_private_pool_machine_override" {
  command = plan

  variables {
    build_worker_pool  = "projects/build-infra/locations/us-central1/workerPools/private-builds"
    build_machine_type = "E2_HIGHCPU_8"
  }

  expect_failures = [google_cloudbuild_trigger.github_trigger]
}

run "reject_private_pool_disk_override" {
  command = plan

  variables {
    build_worker_pool  = "projects/build-infra/locations/us-central1/workerPools/private-builds"
    build_disk_size_gb = 150
  }

  expect_failures = [google_cloudbuild_trigger.github_trigger]
}

run "second_generation_tag_trigger" {
  command = plan

  variables {
    trigger_location     = "us-central1"
    connected_repository = "projects/example-project/locations/us-central1/connections/github/repositories/example-app"
    tag_pattern          = "^v[0-9]+"
    invert_ref_pattern   = true
  }

  assert {
    condition = (
      length(google_cloudbuild_trigger.github_trigger.trigger_template) == 0 &&
      google_cloudbuild_trigger.github_trigger.repository_event_config[0].repository == var.connected_repository &&
      google_cloudbuild_trigger.github_trigger.repository_event_config[0].push[0].tag == var.tag_pattern &&
      google_cloudbuild_trigger.github_trigger.repository_event_config[0].push[0].branch == null &&
      google_cloudbuild_trigger.github_trigger.repository_event_config[0].push[0].invert_regex
    )
    error_message = "The connected repository should use only the requested tag push filter."
  }

  assert {
    condition     = output.connected_repository == var.connected_repository && output.source_repository_name == null
    error_message = "The output should identify the active repository connection."
  }
}

run "reject_mismatched_connected_repository_region" {
  command = plan

  variables {
    trigger_location     = "us-east1"
    connected_repository = "projects/example-project/locations/us-central1/connections/github/repositories/example-app"
  }

  expect_failures = [google_cloudbuild_trigger.github_trigger]
}

run "connected_repository_without_url" {
  command = plan

  variables {
    github_repo_url      = null
    trigger_location     = "us-central1"
    connected_repository = "projects/example-project/locations/us-central1/connections/github/repositories/connected-app"
    image_tag_source     = "$COMMIT_SHA"
  }

  assert {
    condition = (
      output.build_image_template == "gcr.io/example-project/connected-app:$COMMIT_SHA" &&
      output.trigger_project_id == "example-project" &&
      google_cloudbuild_trigger.github_trigger.build[0].step[1].args[1] == output.build_image_template
    )
    error_message = "The trigger should publish the revision-tagged image and report its project."
  }
}

run "trigger_requires_a_source_repository" {
  command = plan

  variables {
    github_repo_url = null
  }

  expect_failures = [google_cloudbuild_trigger.github_trigger]
}

run "reject_invalid_derived_image_name" {
  command = plan

  variables {
    github_repo_url = "https://github.com/example/.example.git"
  }

  expect_failures = [google_cloudbuild_trigger.github_trigger]
}

run "explicit_registry_path_overrides_invalid_derived_name" {
  command = plan

  variables {
    github_repo_url  = "https://github.com/example/.example.git"
    image_repository = "us-central1-docker.pkg.dev/example-project/images/example-app"
  }

  assert {
    condition     = output.build_image_template == "us-central1-docker.pkg.dev/example-project/images/example-app:$BUILD_ID"
    error_message = "The explicit registry path should override the derived image name."
  }
}

run "legacy_trigger_with_explicit_name" {
  command = plan

  variables {
    github_repo_url             = null
    cloud_build_repository_name = "Connected-App"
  }

  assert {
    condition = (
      google_cloudbuild_trigger.github_trigger.trigger_template[0].repo_name == "Connected-App" &&
      output.source_repository_name == "Connected-App" &&
      output.build_image_template == "gcr.io/example-project/connected-app:$BUILD_ID"
    )
    error_message = "The source should retain its exact name while the image name uses lowercase."
  }
}

run "reject_whitespace_padded_legacy_name" {
  command = plan

  variables {
    cloud_build_repository_name = " connected-app "
  }

  expect_failures = [var.cloud_build_repository_name]
}

run "source_path_filters" {
  command = plan

  variables {
    included_files = ["app/**", "Dockerfile"]
    ignored_files  = ["**/*.md"]
  }

  assert {
    condition = (
      toset(google_cloudbuild_trigger.github_trigger.included_files) == toset(var.included_files) &&
      toset(google_cloudbuild_trigger.github_trigger.ignored_files) == toset(var.ignored_files)
    )
    error_message = "The trigger should use both lists of repository-relative path filters."
  }
}

run "reject_invalid_source_path_filters" {
  command = plan

  variables {
    included_files = ["/app/**"]
    ignored_files  = [" ", null]
  }

  expect_failures = [var.included_files, var.ignored_files]
}

run "reject_malformed_registry_path" {
  command = plan

  variables {
    image_repository = "us-central1-docker.pkg.dev/example-project/../example-app"
  }

  expect_failures = [var.image_repository]
}

run "accept_docker_path_separators" {
  command = plan

  variables {
    image_repository = "us-central1-docker.pkg.dev/example-project/images/example__app--worker"
  }

  assert {
    condition     = output.deployment_image_repository == var.image_repository
    error_message = "Valid Docker repository separators should be preserved."
  }
}


run "reject_zero_build_timeout" {
  command = plan

  variables {
    build_timeout_seconds = 0
  }

  expect_failures = [var.build_timeout_seconds]
}

run "reject_fractional_build_timeout" {
  command = plan

  variables {
    build_timeout_seconds = 1.5
  }

  expect_failures = [var.build_timeout_seconds]
}

run "accept_maximum_build_timeout" {
  command = plan

  variables {
    build_timeout_seconds = 86400
  }

  assert {
    condition     = google_cloudbuild_trigger.github_trigger.build[0].timeout == "86400s"
    error_message = "The maximum supported build timeout should be passed to Cloud Build in seconds."
  }
}
