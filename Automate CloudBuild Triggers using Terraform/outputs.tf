output "trigger_id" {
  description = "Cloud Build trigger ID for inspecting the trigger after apply."
  value       = google_cloudbuild_trigger.github_trigger.trigger_id
}

output "deployment_image_repository" {
  description = "Untagged image path used by the build and deployment steps."
  value       = local.image_repository
}

output "source_repository_name" {
  description = "Connected legacy repository name used by the trigger."
  value       = local.source_repository_name
}

output "build_image_template" {
  description = "Image reference published by the build, with the tag computed from the Cloud Build ID at runtime."
  value       = local.image
}

output "trigger_location" {
  description = "Location of the trigger for Cloud Build CLI lookups."
  value       = google_cloudbuild_trigger.github_trigger.location
}
