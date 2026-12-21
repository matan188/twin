output "account_name" {
  value = google_service_account.runtime.name
}

output "account_email" {
  value = google_service_account.runtime.email
}

output "memory_bucket" {
  value = google_storage_bucket.memory.name
}

output "secret_id" {
  value = basename(google_secret_manager_secret_iam_member.openai.secret_id)
}
