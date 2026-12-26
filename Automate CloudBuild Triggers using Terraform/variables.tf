variable "project_id" {
  description = "Google Cloud project ID used by the trigger and provider"
  type        = string

  validation {
    condition     = try(trimspace(var.project_id) != "" && trimspace(var.project_id) == var.project_id, false)
    error_message = "project_id must be nonblank and must not have surrounding whitespace."
  }
}

variable "sa_token" {
  description = "Optional service account JSON file path; omit to use Application Default Credentials"
  type        = string
  default     = null
}

variable "region" {
  description = "GCP region where resources will be created"
  type        = string
  default     = "us-central1"

  validation {
    condition     = try(trimspace(var.region) != "" && trimspace(var.region) == var.region, false)
    error_message = "region must be nonblank and must not have surrounding whitespace when supplied."
  }
}

variable "gke_cluster_name" {
  description = "Name of the existing GKE cluster, required when deployment is enabled"
  type        = string
  default     = null
}

variable "github_repo_url" {
  description = "GitHub repository URL used for name derivation when supplied"
  type        = string
  default     = null

  validation {
    condition     = var.github_repo_url == null ? true : trimspace(var.github_repo_url) != ""
    error_message = "github_repo_url must be a nonblank string."
  }
}

variable "cloud_build_trigger_name" {
  description = "Name for the Cloud Build trigger"
  default     = "github-trigger"

  validation {
    condition     = can(regex("^[A-Za-z0-9]([A-Za-z0-9-]{0,62}[A-Za-z0-9])?$", var.cloud_build_trigger_name))
    error_message = "The trigger name must contain 1–64 letters, digits, or dashes and start and end with a letter or digit."
  }
}

variable "dockerfile_path" {
  description = "Path to the Dockerfile in the GitHub repository"
  type        = string
  default     = "Dockerfile"

  validation {
    condition     = try(trimspace(var.dockerfile_path) != "", false)
    error_message = "Dockerfile path must be a nonblank string."
  }
}

variable "build_context" {
  description = "Docker build context relative to the checked-out repository"
  type        = string
  default     = "."

  validation {
    condition     = try(trimspace(var.build_context) != "", false)
    error_message = "Docker build context must be a nonblank string."
  }
}

variable "k8s_manifests_directory" {
  description = "Path to the Kubernetes manifests directory"
  default     = "kubernetes/prod"
}

variable "cloud_build_repository_name" {
  description = "Name of the repository already connected to Cloud Build (defaults to the GitHub repository slug)"
  type        = string
  default     = null

  validation {
    condition     = var.cloud_build_repository_name == null ? true : trimspace(var.cloud_build_repository_name) != "" && trimspace(var.cloud_build_repository_name) == var.cloud_build_repository_name
    error_message = "cloud_build_repository_name must be nonblank and must not have surrounding whitespace when supplied."
  }
}

variable "branch_pattern" {
  description = "Regular expression matching branches that should start a build"
  type        = string
  default     = "^main$"

  validation {
    condition     = try(trimspace(var.branch_pattern) != "" && can(regexall(var.branch_pattern, "")), false)
    error_message = "branch_pattern must be a nonblank valid regular expression."
  }
}

variable "image_repository" {
  description = "Untagged destination image path, including the registry hostname"
  type        = string
  default     = null

  validation {
    condition = var.image_repository == null ? true : can(regex(
      "^[a-z0-9]+(-+[a-z0-9]+)*([.][a-z0-9]+(-+[a-z0-9]+)*)*(/[a-z0-9]+(([._]|__|-+)[a-z0-9]+)*)+$",
      var.image_repository,
    ))
    error_message = "image_repository must be an untagged image path such as us-central1-docker.pkg.dev/project/repository/app."
  }
}

variable "gke_cluster_location" {
  description = "Region or zone of the target GKE cluster; defaults to the provider region"
  type        = string
  default     = null

  validation {
    condition     = var.gke_cluster_location == null ? true : try(trimspace(var.gke_cluster_location) != "" && trimspace(var.gke_cluster_location) == var.gke_cluster_location, false)
    error_message = "gke_cluster_location must be nonblank and must not have surrounding whitespace when supplied."
  }
}

variable "included_files" {
  description = "Repository-relative path globs that can start a build; empty allows all paths"
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition = alltrue([
      for pattern in var.included_files :
      try(trimspace(pattern) != "" && !startswith(pattern, "/"), false)
    ])
    error_message = "included_files must contain nonblank repository-relative globs."
  }
}

variable "ignored_files" {
  description = "Repository-relative path globs excluded from trigger matching"
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition = alltrue([
      for pattern in var.ignored_files :
      try(trimspace(pattern) != "" && !startswith(pattern, "/"), false)
    ])
    error_message = "ignored_files must contain nonblank repository-relative globs."
  }
}

variable "trigger_disabled" {
  description = "Create or keep the trigger disabled so repository pushes do not start builds"
  type        = bool
  default     = false
}

variable "build_timeout_seconds" {
  description = "Maximum duration of a triggered build in seconds"
  type        = number
  default     = 3600

  validation {
    condition     = var.build_timeout_seconds >= 1 && var.build_timeout_seconds <= 86400 && floor(var.build_timeout_seconds) == var.build_timeout_seconds
    error_message = "build_timeout_seconds must be a whole number from 1 to 86400."
  }
}

variable "deploy_to_gke" {
  description = "Deploy to GKE after publishing the image; disable for image-only builds"
  type        = bool
  default     = true
}

variable "docker_build_target" {
  description = "Optional named stage to build from a multi-stage Dockerfile"
  type        = string
  default     = null

  validation {
    condition     = var.docker_build_target == null ? true : can(regex("^[a-zA-Z0-9][a-zA-Z0-9_.-]*$", var.docker_build_target))
    error_message = "docker_build_target must be a valid Dockerfile stage name."
  }
}

variable "build_disk_size_gb" {
  description = "Optional Cloud Build worker disk size in GB; omit for the service default"
  type        = number
  default     = null

  validation {
    condition     = var.build_disk_size_gb == null ? true : var.build_disk_size_gb >= 1 && var.build_disk_size_gb <= 1000 && floor(var.build_disk_size_gb) == var.build_disk_size_gb
    error_message = "build_disk_size_gb must be a whole number from 1 to 1000."
  }
}

variable "build_queue_ttl_seconds" {
  description = "Maximum time in seconds a build may wait in the queue; omit for the Cloud Build default"
  type        = number
  default     = null

  validation {
    condition     = var.build_queue_ttl_seconds == null ? true : var.build_queue_ttl_seconds > 0 && floor(var.build_queue_ttl_seconds) == var.build_queue_ttl_seconds
    error_message = "build_queue_ttl_seconds must be a positive whole number."
  }
}

variable "cloud_build_repository_project_id" {
  description = "Optional project ID for the legacy source repository; omit to use the trigger's project"
  type        = string
  default     = null
}

variable "build_machine_type" {
  description = "Optional Cloud Build worker machine type"
  type        = string
  default     = null

  validation {
    condition     = var.build_machine_type == null ? true : contains(["E2_STANDARD_2", "E2_HIGHCPU_8", "E2_HIGHCPU_32"], var.build_machine_type)
    error_message = "build_machine_type must be E2_STANDARD_2, E2_HIGHCPU_8, or E2_HIGHCPU_32."
  }
}

variable "build_logging" {
  description = "Optional log destination mode for triggered builds"
  type        = string
  default     = null

  validation {
    condition     = var.build_logging == null ? true : contains(["LEGACY", "GCS_ONLY", "CLOUD_LOGGING_ONLY", "NONE"], var.build_logging)
    error_message = "build_logging must be LEGACY, GCS_ONLY, CLOUD_LOGGING_ONLY, or NONE."
  }
}

variable "build_tags" {
  description = "Tags attached to each triggered build for filtering build history"
  type        = list(string)
  default     = []
}

variable "trigger_description" {
  description = "Optional description shown with the trigger in Cloud Build"
  type        = string
  default     = null
}

variable "build_logs_bucket" {
  description = "Optional Cloud Storage bucket URL for build logs when the selected logging mode writes to Cloud Storage"
  type        = string
  default     = null

  validation {
    condition     = var.build_logs_bucket == null ? true : can(regex("^gs://[a-z0-9][a-z0-9._-]+[a-z0-9]$", var.build_logs_bucket))
    error_message = "build_logs_bucket must be a bucket URL such as gs://my-build-logs."
  }
}

variable "require_build_approval" {
  description = "Queue triggered builds for manual approval before running any build steps"
  type        = bool
  default     = false
}

variable "build_service_account" {
  description = "Optional fully qualified resource name of an existing service account for triggered builds"
  type        = string
  default     = null

  validation {
    condition     = var.build_service_account == null ? true : can(regex("^projects/[^/[:space:]]+/serviceAccounts/[^/@[:space:]]+@[^/@[:space:]]+\\.gserviceaccount\\.com$", var.build_service_account))
    error_message = "Use projects/PROJECT_ID/serviceAccounts/ACCOUNT_EMAIL for build_service_account."
  }
}

variable "docker_build_args" {
  description = "Non-secret Docker build arguments passed to matching ARG instructions"
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition = alltrue([
      for key, value in var.docker_build_args :
      can(regex("^[A-Za-z_][A-Za-z0-9_]*$", key)) && value != null
    ])
    error_message = "Docker build arguments must use identifier names and non-null string values."
  }
}

variable "docker_pull_base_images" {
  description = "Always check for newer versions of base images during Docker builds"
  type        = bool
  default     = false
  nullable    = false
}

variable "docker_no_cache" {
  description = "Build without reusing cached Docker layers"
  type        = bool
  default     = false
  nullable    = false
}

variable "docker_build_platform" {
  description = "Optional target platform for a single Docker image, such as linux/amd64 or linux/arm64"
  type        = string
  default     = null

  validation {
    condition     = var.docker_build_platform == null ? true : can(regex("^[a-z0-9]+/[a-z0-9_]+(/[a-z0-9]+)?$", var.docker_build_platform))
    error_message = "Use an os/architecture or os/architecture/variant value for docker_build_platform."
  }
}

variable "trigger_tags" {
  description = "Tags attached to the trigger itself for organizing Cloud Build triggers"
  type        = list(string)
  default     = []
  nullable    = false
}

variable "build_log_streaming" {
  description = "Optional streaming behavior for build logs written to Cloud Storage"
  type        = string
  default     = null

  validation {
    condition     = var.build_log_streaming == null ? true : contains(["STREAM_DEFAULT", "STREAM_ON", "STREAM_OFF"], var.build_log_streaming)
    error_message = "build_log_streaming must be STREAM_DEFAULT, STREAM_ON, or STREAM_OFF."
  }
}

variable "record_source_sha256" {
  description = "Request SHA-256 hashes in Cloud Build source provenance"
  type        = bool
  default     = false
  nullable    = false
}

variable "step_timeout_seconds" {
  description = "Optional step timeouts keyed by build-image, push-image, or deploy-to-gke"
  type        = map(number)
  default     = {}
  nullable    = false

  validation {
    condition = alltrue([
      for step, seconds in var.step_timeout_seconds :
      contains(["build-image", "push-image", "deploy-to-gke"], step) &&
      try(seconds > 0 && floor(seconds) == seconds, false)
    ])
    error_message = "Step timeouts must use known step IDs and positive whole seconds."
  }
}

variable "tag_pattern" {
  description = "Optional Git tag regular expression; when set, this replaces branch matching"
  type        = string
  default     = null

  validation {
    condition     = var.tag_pattern == null ? true : trimspace(var.tag_pattern) != "" && can(regexall(var.tag_pattern, ""))
    error_message = "tag_pattern must be a nonblank valid regular expression when set."
  }
}

variable "invert_ref_pattern" {
  description = "Start builds on branch or tag names that do not match the configured pattern"
  type        = bool
  default     = false
  nullable    = false
}

variable "docker_image_labels" {
  description = "Non-secret metadata labels attached to the built Docker image"
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition = alltrue([
      for key, value in var.docker_image_labels :
      can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]*$", key)) && value != null
    ])
    error_message = "Docker image labels must use nonblank label keys and non-null values."
  }
}

variable "build_worker_pool" {
  description = "Resource name of an existing regional Cloud Build private worker pool"
  type        = string
  default     = null

  validation {
    condition     = var.build_worker_pool == null ? true : can(regex("^projects/[^/[:space:]]+/locations/[a-z0-9-]+/workerPools/[^/[:space:]]+$", var.build_worker_pool))
    error_message = "Use projects/PROJECT/locations/REGION/workerPools/POOL for build_worker_pool."
  }
}

variable "trigger_location" {
  description = "Cloud Build trigger location; defaults to global for existing configurations"
  type        = string
  default     = "global"

  validation {
    condition     = can(regex("^(global|[a-z]+(-[a-z]+)+[0-9]+)$", var.trigger_location))
    error_message = "trigger_location must be global or a Cloud Build region such as us-central1."
  }
}

variable "connected_repository" {
  description = "Resource name of an existing Cloud Build second-generation repository connection"
  type        = string
  default     = null

  validation {
    condition     = var.connected_repository == null ? true : can(regex("^projects/[^/[:space:]]+/locations/[a-z0-9-]+/connections/[^/[:space:]]+/repositories/[^/[:space:]]+$", var.connected_repository))
    error_message = "Use projects/PROJECT/locations/REGION/connections/CONNECTION/repositories/REPOSITORY for connected_repository."
  }
}

variable "image_tag_source" {
  description = "Cloud Build substitution used to tag pushed images"
  type        = string
  default     = "$BUILD_ID"

  validation {
    condition     = contains(["$BUILD_ID", "$COMMIT_SHA"], coalesce(var.image_tag_source, "invalid"))
    error_message = "image_tag_source must be $BUILD_ID or $COMMIT_SHA."
  }
}
