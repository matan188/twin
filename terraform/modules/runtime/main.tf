resource "google_service_account" "runtime" {
  project      = var.project_id
  account_id   = "twin-runtime"
  display_name = "Twin runtime"
}

resource "google_storage_bucket" "memory" {
  project                     = var.project_id
  name                        = var.memory_bucket
  location                    = var.region
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  lifecycle_rule {
    action {
      type = "Delete"
    }

    condition {
      age        = 1
      with_state = "ANY"
    }
  }
}

resource "google_storage_bucket_iam_member" "memory" {
  bucket = google_storage_bucket.memory.name
  role   = "roles/storage.objectUser"
  member = google_service_account.runtime.member
}

# Preserve the externally managed key if an earlier apply tracked either resource.
removed {
  from = google_secret_manager_secret_version.openai

  lifecycle {
    destroy = false
  }
}

removed {
  from = google_secret_manager_secret.openai

  lifecycle {
    destroy = false
  }
}

resource "google_secret_manager_secret_iam_member" "openai" {
  project   = var.project_id
  secret_id = "twin-openai-api-key"
  role      = "roles/secretmanager.secretAccessor"
  member    = google_service_account.runtime.member
}
