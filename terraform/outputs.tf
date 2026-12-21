output "deployment_environment" {
  description = "Non-secret environment variables expected by backend/deploy.py."
  value = {
    PROJECT_ID    = var.project_id
    REGION        = var.region
    MEMORY_BUCKET = module.runtime.memory_bucket
    RUNTIME_SA    = module.runtime.account_email
    BUILD_SA      = module.source_build.account_email
  }
}

output "repository_url" {
  value = module.source_build.repository_url
}

output "service_uri" {
  description = "Private service URL when Terraform manages Cloud Run."
  value       = one(module.cloud_run[*].uri)
}
