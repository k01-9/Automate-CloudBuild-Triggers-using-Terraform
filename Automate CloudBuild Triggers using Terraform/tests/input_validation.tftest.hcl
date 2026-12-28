mock_provider "google" {}

variables {
  project_id = "example-project"
}

run "reject_fractional_build_timeout" {
  command = plan

  variables {
    build_timeout_seconds = 12.5
  }

  expect_failures = [var.build_timeout_seconds]
}

run "reject_invalid_image_repository" {
  command = plan

  variables {
    image_repository = "not-an-image-path"
  }

  expect_failures = [var.image_repository]
}

run "reject_absolute_included_file_glob" {
  command = plan

  variables {
    included_files = ["/etc/**"]
  }

  expect_failures = [var.included_files]
}
