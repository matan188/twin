terraform {
  required_version = ">= 1.11.0, < 2.0.0"

  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.7.0"
    }
    google = {
      source  = "hashicorp/google"
      version = "~> 7.22"
    }
  }
}

provider "docker" {
  dynamic "registry_auth" {
    for_each = var.build_backend_image ? ["${var.region}-docker.pkg.dev"] : []

    content {
      address = registry_auth.value
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}
