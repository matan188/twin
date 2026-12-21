resource "google_project_service" "api" {
  for_each = toset([
    "artifactregistry.googleapis.com",
    "cloudbuild.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "iam.googleapis.com",
    "logging.googleapis.com",
    "run.googleapis.com",
    "secretmanager.googleapis.com",
    "storage.googleapis.com",
  ])

  project            = var.project_id
  service            = each.key
  disable_on_destroy = false
}

module "runtime" {
  source = "./modules/runtime"

  project_id    = var.project_id
  region        = var.region
  memory_bucket = coalesce(var.memory_bucket, "${var.project_id}-twin-memory")

  depends_on = [google_project_service.api]
}

module "source_build" {
  source = "./modules/source_build"

  project_id = var.project_id
  region     = var.region

  depends_on = [google_project_service.api]
}

resource "google_project_iam_member" "deployer" {
  for_each = var.deployer_member == null ? toset([]) : toset([
    "roles/run.sourceDeveloper",
    "roles/serviceusage.serviceUsageConsumer",
  ])

  project = var.project_id
  role    = each.key
  member  = var.deployer_member

  depends_on = [google_project_service.api]
}

resource "google_service_account_iam_member" "deployer" {
  for_each = var.deployer_member == null ? {} : {
    build   = module.source_build.account_name
    runtime = module.runtime.account_name
  }

  service_account_id = each.value
  role               = "roles/iam.serviceAccountUser"
  member             = var.deployer_member
}

# Only one tool should manage the service and its revisions.
module "cloud_run" {
  source = "./modules/cloud_run"
  count  = var.build_backend_image || var.backend_image != null ? 1 : 0

  project_id      = var.project_id
  region          = var.region
  image           = local.backend_image
  runtime_account = module.runtime.account_email
  memory_bucket   = module.runtime.memory_bucket
  secret_id       = module.runtime.secret_id

  depends_on = [module.runtime, module.source_build]
}
