variable "project_id" {
  description = "Existing billing-enabled Google Cloud project ID."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "Use the project ID, not its display name or project number."
  }
}

variable "region" {
  description = "Region for Cloud Run, Artifact Registry and both buckets."
  type        = string
  default     = "us-central1"
  nullable    = false
}

variable "memory_bucket" {
  description = "Globally unique conversation bucket name, without gs://."
  type        = string
  default     = null
}

variable "deployer_member" {
  description = "Optional trusted user or service account to grant source deployment access."
  type        = string
  default     = null

  validation {
    condition     = var.deployer_member == null || can(regex("^(user|serviceAccount):[^@ ]+@[^@ ]+$", var.deployer_member))
    error_message = "Use user:EMAIL or serviceAccount:EMAIL."
  }
}

variable "backend_image" {
  description = "Trusted backend image URI. Leave unset when backend/deploy.py manages Cloud Run."
  type        = string
  default     = null

  validation {
    condition     = var.backend_image == null || can(regex("^[^ /]+/[^ ]+$", var.backend_image))
    error_message = "Supply a full container image URI."
  }
}
