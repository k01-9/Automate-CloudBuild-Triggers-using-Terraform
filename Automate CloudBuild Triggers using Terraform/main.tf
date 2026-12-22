// Adding a repository, create triggers for cloud build, build the image, deploy to GKE cluster.
locals {
  source_repository_name = coalesce(var.cloud_build_repository_name, local.github_repo_name)
  image_repository       = coalesce(var.image_repository, "gcr.io/${var.project_id}/${local.github_repo_name}")
  image                  = "${local.image_repository}:${var.image_tag_source}"
  github_repo_name       = var.github_repo_url == null ? lower(basename(coalesce(var.connected_repository, var.cloud_build_repository_name, "repository"))) : trimsuffix(lower(basename(trimsuffix(trimspace(var.github_repo_url), "/"))), ".git")
}

resource "google_cloudbuild_trigger" "github_trigger" {
  name            = var.cloud_build_trigger_name
  project         = var.project_id
  location        = var.trigger_location
  disabled        = var.trigger_disabled
  description     = var.trigger_description
  service_account = var.build_service_account

  lifecycle {
    precondition {
      condition = var.image_repository != null || can(
        regex("^[a-z0-9]+(([._]|__|-+)[a-z0-9]+)*$", local.github_repo_name)
      )
      error_message = "The source name cannot be used as an image name. Set image_repository to an explicit registry path."
    }

    precondition {
      condition     = var.github_repo_url != null || var.connected_repository != null || var.cloud_build_repository_name != null
      error_message = "Set github_repo_url, cloud_build_repository_name, or connected_repository."
    }

    precondition {
      condition = (
        var.connected_repository == null ||
        try(var.trigger_location != "global" && split("/", var.connected_repository)[3] == var.trigger_location, false)
      )
      error_message = "Set trigger_location to the region of the second-generation connected repository."
    }

    precondition {
      condition     = var.build_worker_pool == null || var.build_disk_size_gb == null
      error_message = "Configure the disk size on the private worker pool instead of setting build_disk_size_gb."
    }

    precondition {
      condition     = var.build_worker_pool == null || var.build_machine_type == null
      error_message = "Configure the machine type on the private worker pool instead of setting build_machine_type."
    }

    precondition {
      condition = (
        var.build_worker_pool == null ||
        var.trigger_location == "global" ||
        try(split("/", var.build_worker_pool)[3] == var.trigger_location, false)
      )
      error_message = "A regional trigger must use a private worker pool in the same region."
    }

    precondition {
      condition = (
        var.build_log_streaming != "STREAM_ON" ||
        !contains(["CLOUD_LOGGING_ONLY", "NONE"], coalesce(var.build_logging, "LEGACY"))
      )
      error_message = "STREAM_ON requires a logging mode that writes to Cloud Storage."
    }

    precondition {
      condition     = !var.deploy_to_gke || try(trimspace(var.k8s_manifests_directory) != "", false)
      error_message = "Set a nonblank k8s_manifests_directory when deploy_to_gke is enabled."
    }

    precondition {
      condition     = var.deploy_to_gke || !contains(keys(var.step_timeout_seconds), "deploy-to-gke")
      error_message = "The deploy-to-gke step timeout requires deploy_to_gke to be enabled."
    }

    precondition {
      condition = alltrue([
        for seconds in values(var.step_timeout_seconds) : try(seconds <= var.build_timeout_seconds, false)
      ])
      error_message = "Each step timeout must be no greater than build_timeout_seconds."
    }

    precondition {
      condition = (
        var.build_service_account == null ||
        contains(["CLOUD_LOGGING_ONLY", "NONE"], coalesce(var.build_logging, "LEGACY")) ||
        var.build_logs_bucket != null
      )
      error_message = "A custom build service account requires CLOUD_LOGGING_ONLY, NONE, or a user-owned build_logs_bucket."
    }

    precondition {
      condition     = var.build_logs_bucket == null || !contains(["CLOUD_LOGGING_ONLY", "NONE"], coalesce(var.build_logging, "LEGACY"))
      error_message = "A build_logs_bucket requires a logging mode that writes to Cloud Storage."
    }

    precondition {
      condition     = !var.deploy_to_gke || try(trimspace(var.gke_cluster_name) != "", false)
      error_message = "Set gke_cluster_name when deploy_to_gke is enabled."
    }
  }

  dynamic "approval_config" {
    for_each = var.require_build_approval ? [1] : []
    content {
      approval_required = true
    }
  }

  included_files = var.included_files
  ignored_files  = var.ignored_files
  tags           = var.trigger_tags

  dynamic "trigger_template" {
    for_each = var.connected_repository == null ? [1] : []
    content {
      project_id   = var.cloud_build_repository_project_id
      branch_name  = var.tag_pattern == null ? var.branch_pattern : null
      tag_name     = var.tag_pattern
      invert_regex = var.invert_ref_pattern
      repo_name    = local.source_repository_name
    }
  }

  dynamic "repository_event_config" {
    for_each = var.connected_repository == null ? [] : [var.connected_repository]
    content {
      repository = repository_event_config.value

      push {
        branch       = var.tag_pattern == null ? var.branch_pattern : null
        tag          = var.tag_pattern
        invert_regex = var.invert_ref_pattern
      }
    }
  }

  build {
    timeout     = "${var.build_timeout_seconds}s"
    queue_ttl   = var.build_queue_ttl_seconds == null ? null : "${var.build_queue_ttl_seconds}s"
    logs_bucket = var.build_logs_bucket
    tags        = var.build_tags

    dynamic "options" {
      for_each = anytrue([var.build_disk_size_gb != null, var.build_machine_type != null, var.build_logging != null, var.build_log_streaming != null, var.record_source_sha256, var.build_worker_pool != null]) ? [1] : []
      content {
        worker_pool            = var.build_worker_pool
        disk_size_gb           = var.build_disk_size_gb
        machine_type           = var.build_machine_type
        logging                = var.build_logging
        log_streaming_option   = var.build_log_streaming
        source_provenance_hash = var.record_source_sha256 ? ["SHA256"] : null
      }
    }

    step {
      name    = "gcr.io/cloud-builders/docker"
      id      = "build-image"
      timeout = try(format("%ds", var.step_timeout_seconds["build-image"]), null)
      args = concat(
        ["build", "-f", replace(var.dockerfile_path, "$", "$$"), "-t", local.image],
        var.docker_pull_base_images ? ["--pull"] : [],
        var.docker_no_cache ? ["--no-cache"] : [],
        var.docker_build_platform == null ? [] : ["--platform", var.docker_build_platform],
        var.docker_build_target == null ? [] : ["--target", var.docker_build_target],
        flatten([for key, value in var.docker_build_args : ["--build-arg", "${key}=${replace(value, "$", "$$")}"]]),
        flatten([for key, value in var.docker_image_labels : ["--label", "${key}=${replace(value, "$", "$$")}"]]),
        [replace(var.build_context, "$", "$$")],
      )
    }

    step {
      name    = "gcr.io/cloud-builders/docker"
      id      = "push-image"
      timeout = try(format("%ds", var.step_timeout_seconds["push-image"]), null)
      args    = ["push", local.image]
    }

    dynamic "step" {
      for_each = var.deploy_to_gke ? [1] : []
      content {
        name    = "gcr.io/cloud-builders/gke-deploy"
        id      = "deploy-to-gke"
        timeout = try(format("%ds", var.step_timeout_seconds["deploy-to-gke"]), null)
        args = [
          "run",
          "--filename", replace(coalesce(var.k8s_manifests_directory, "."), "$", "$$"),
          "--image", local.image,
          "--cluster", try(trimspace(var.gke_cluster_name), ""),
          "--location", coalesce(var.gke_cluster_location, var.region),
        ]
      }
    }
  }
}
