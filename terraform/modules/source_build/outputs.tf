output "account_name" {
  value = google_service_account.build.name
}

output "account_email" {
  value = google_service_account.build.email
}

output "repository_url" {
  value = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.images.repository_id}"
}
