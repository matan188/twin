resource "google_cloud_run_v2_service" "api" {
  project              = var.project_id
  name                 = "twin-api"
  location             = var.region
  invoker_iam_disabled = false
  # default_uri_disabled = true
  deletion_protection = true

  scaling {
    min_instance_count = 0
    max_instance_count = 1
  }

  template {
    service_account                  = var.runtime_account
    max_instance_request_concurrency = 1
    timeout                          = "60s"

    containers {
      image = var.image

      resources {
        cpu_idle          = true
        startup_cpu_boost = false
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
      }

      env {
        name  = "GCS_BUCKET"
        value = var.memory_bucket
      }

      env {
        name  = "CORS_ORIGINS"
        value = "http://localhost:3000"
      }

      env {
        name  = "ENABLE_HISTORY_READ"
        value = "true"
      }

      env {
        name = "OPENAI_API_KEY"
        value_source {
          secret_key_ref {
            secret  = var.secret_id
            version = "latest"
          }
        }
      }
    }
  }
}
