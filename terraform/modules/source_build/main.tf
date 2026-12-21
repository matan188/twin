resource "google_service_account" "build" {
  project      = var.project_id
  account_id   = "twin-build"
  display_name = "Twin source builds"
}

resource "google_project_iam_member" "builder" {
  project = var.project_id
  role    = "roles/run.builder"
  member  = google_service_account.build.member
}

# These regional names match Cloud Run source deployment conventions.
resource "google_artifact_registry_repository" "images" {
  project       = var.project_id
  location      = var.region
  repository_id = "cloud-run-source-deploy"
  description   = "Cloud Run Source Deployments"
  format        = "DOCKER"
}

resource "google_storage_bucket" "sources" {
  project                     = var.project_id
  name                        = "run-sources-${var.project_id}-${var.region}"
  location                    = var.region
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "inherited"
  force_destroy               = false

  cors {
    method = ["GET"]
    origin = [
      "https://*.cloud.google.com",
      "https://*.corp.google.com",
      "https://*.corp.google.com:*",
      "https://*.cloud.google",
      "https://*.byoid.goog",
    ]
    response_header = []
    max_age_seconds = 0
  }
}
