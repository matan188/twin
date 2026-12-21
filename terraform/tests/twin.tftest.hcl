mock_provider "google" {}

variables {
  project_id = "example-twin"
}

run "source_deployment" {
  command = plan

  assert {
    condition = (
      length(module.cloud_run) == 0 &&
      length(google_project_iam_member.deployer) == 0 &&
      length(google_service_account_iam_member.deployer) == 0
    )
    error_message = "Default setup must leave Cloud Run to deploy.py and grant no deployer access."
  }

  assert {
    condition     = module.runtime.secret_id == "twin-openai-api-key"
    error_message = "Grant the runtime account access to the existing secret used by deploy.py."
  }

  assert {
    condition = (
      output.deployment_environment.MEMORY_BUCKET == "example-twin-twin-memory" &&
      output.deployment_environment.REGION == "us-central1" &&
      output.repository_url == "us-central1-docker.pkg.dev/example-twin/cloud-run-source-deploy"
    )
    error_message = "Deployment defaults must match the source build workflow."
  }
}

run "image_deployment" {
  command = plan

  variables {
    backend_image   = "us-central1-docker.pkg.dev/example-twin/cloud-run-source-deploy/twin-api:v1"
    memory_bucket   = "example-history"
    deployer_member = "user:deployer@example.com"
  }

  assert {
    condition = (
      length(module.cloud_run) == 1 &&
      output.deployment_environment.MEMORY_BUCKET == "example-history" &&
      length(google_project_iam_member.deployer) == 2 &&
      length(google_service_account_iam_member.deployer) == 2
    )
    error_message = "Explicit inputs must enable the service, bucket override and deployer bindings."
  }
}

run "reject_public_deployer" {
  command = plan

  variables {
    deployer_member = "allUsers"
  }

  expect_failures = [var.deployer_member]
}

run "private_service_defaults" {
  command = plan

  module {
    source = "./modules/cloud_run"
  }

  variables {
    project_id      = "example-twin"
    region          = "us-central1"
    image           = "us-central1-docker.pkg.dev/example-twin/cloud-run-source-deploy/twin-api:v1"
    runtime_account = "twin-runtime@example-twin.iam.gserviceaccount.com"
    memory_bucket   = "example-history"
    secret_id       = "twin-openai-api-key"
  }

  assert {
    condition = (
      !google_cloud_run_v2_service.api.invoker_iam_disabled &&
      google_cloud_run_v2_service.api.scaling[0].min_instance_count == 0 &&
      google_cloud_run_v2_service.api.scaling[0].max_instance_count == 1 &&
      google_cloud_run_v2_service.api.template[0].containers[0].resources[0].cpu_idle
    )
    error_message = "Keep IAM checks, request-based billing and zero-to-one scaling."
  }

  assert {
    condition = one([
      for env in google_cloud_run_v2_service.api.template[0].containers[0].env :
      env.value_source[0].secret_key_ref[0] if env.name == "OPENAI_API_KEY"
    ]) == { secret = var.secret_id, version = "latest" }
    error_message = "Cloud Run must use the latest version of the existing OpenAI secret."
  }
}
