# Twin backend infrastructure

Terraform prepares an existing Google Cloud project for the private FastAPI backend. The frontend runs locally. Choose one owner for the `twin-api` service.

- **Source deployment (default)** uses [backend/deploy.py](../backend/deploy.py) to build the container and manage Cloud Run. Terraform prepares the resources the script needs.
- **Image deployment** lets Terraform manage Cloud Run too. Supply a trusted, already published backend image through `TF_VAR_backend_image`. Only use an image you trust with the OpenAI key and chat history.

## Before applying

The project must already contain a Secret Manager secret named `twin-openai-api-key` with its latest version enabled. Terraform manages the runtime account's IAM grant on this secret. It never needs the OpenAI key value. Keep `OPENAI_API_KEY` in `backend/.env` for local development.

Use Terraform 1.11 or newer in the 1.x series, a billing-enabled project with the Service Usage API available, and [Application Default Credentials](https://cloud.google.com/docs/authentication/provide-credentials-adc) for Terraform. The provisioning identity needs permission to enable APIs, manage project IAM and service accounts, and provision the resources below. For image deployment it also needs Cloud Run deployment permissions and permission to act as the runtime account. The deployment script uses the Google Cloud CLI's signed-in identity separately.

| Component | Resources |
| --- | --- |
| Root | Required project APIs and optional deployer grants. APIs remain enabled on destroy. |
| `source_build` | `twin-build` with project-level Cloud Run Builder, regional Docker repository `cloud-run-source-deploy` and private source staging bucket. |
| `runtime` | `twin-runtime`, a private Standard chat bucket, Object User on that bucket and Secret Accessor on the existing `twin-openai-api-key` secret. |
| `cloud_run` | Optional authenticated service with the same environment, concurrency, timeout and resource settings as the private deployment script. |

Use a dedicated project if possible. [Cloud Run Builder](https://cloud.google.com/iam/docs/roles-permissions/run#run.builder) can read objects across the project, including chat data. Source deployments can share the regional repository and staging bucket with other services.

**Existing deployments** may already have some of these resources. Import matching resources into the correct Terraform addresses before applying. Review the plan for changes to shared resources. For example, run this from `terraform/` after initialization and setting the variables below if the repository already exists.

```sh
terraform import module.source_build.google_artifact_registry_repository.images \
  "projects/${TF_VAR_project_id}/locations/${TF_VAR_region:-us-central1}/repositories/cloud-run-source-deploy"
```

Leave the secret and its versions in Secret Manager. If an earlier configuration tracked them, the [removed blocks](https://developer.hashicorp.com/terraform/language/state/remove) tell Terraform to forget them without deleting them on apply. Review the plan to confirm that neither will be destroyed. Check existing IAM policies for public access before adopting a service.

## Configure and apply

Run from `terraform/`. The project ID is the only required Terraform input. The region defaults to `us-central1`.

```zsh
export TF_VAR_project_id="your-project-id"
```

Optional environment variables can be set before planning.

| Variable | Default and purpose |
| --- | --- |
| `TF_VAR_region` | Defaults to `us-central1` for both buckets, Artifact Registry and Cloud Run. |
| `TF_VAR_memory_bucket` | Defaults to `<project-id>-twin-memory`. Override for a globally unique name or to import an existing bucket. |
| `TF_VAR_deployer_member` | Unset. A trusted `user:EMAIL` or `serviceAccount:EMAIL` receives Cloud Run Source Developer and Service Usage Consumer on the project, plus Service Account User on both accounts. The script's authentication flags also require `run.services.setIamPolicy` from an existing grant. |
| `TF_VAR_backend_image` | Unset. For Terraform-managed Cloud Run, set this to the image URI, preferably pinned by digest. Keep it set for subsequent runs. |

```sh
terraform init
terraform validate
terraform test
terraform plan
terraform apply
```

Review the plan before confirming the apply. The tests use a mock Google provider. The last two Terraform commands access the real project.

Rotate the key in Secret Manager. Both deployment paths reference `latest`. [Cloud Run resolves secret environment variables at instance startup](https://cloud.google.com/run/docs/configuring/services/secrets). Existing instances keep their previous value. Roll out a new revision after rotation to refresh all instances. Rotation alone does not trigger a Terraform deployment. Keep local state and saved plans out of Git because they contain project and IAM metadata.

## Deploy from source

Leave `TF_VAR_backend_image` unset. Prepare the [profile files](../README.md#backend) and review them before uploading. The script packages them into the source archive and image. The following command reads the non-secret Terraform outputs into the script's environment without writing an environment file.

```sh
python3 - <<'PY'
import json, os, subprocess

settings = json.loads(subprocess.check_output(
    ["terraform", "output", "-json", "deployment_environment"]
))
subprocess.run(["python3", "../backend/deploy.py"], env={**os.environ, **settings}, check=True)
PY
```

Use the [authenticated proxy](../README.md#deploy-and-test-privately) with the project and region shown by `terraform output deployment_environment`. The tester needs Cloud Run Invoker or equivalent access.

## Deploy an existing image

For a new repository, first apply without an image, then publish a backend image under the URL shown by `terraform output -raw repository_url`. It must listen on `0.0.0.0:$PORT` and contain the backend dependencies and profile files. Set `TF_VAR_backend_image`, then plan and apply. Get the service URL with `terraform output -raw service_uri`.

Avoid running the source deployment script against a Terraform-managed service. Removing the image variable would plan service deletion. Cloud Run deletion protection blocks this until intentionally disabled and applied. Both buckets refuse deletion while nonempty. Review any destroy plan carefully, especially shared build resources. Destroying the runtime module revokes its secret access and leaves the secret intact. In source mode Terraform does not remove the script-managed service.

## Costs

The default region `us-central1` qualifies for the [Cloud Storage free tier](https://cloud.google.com/free/docs/free-cloud-features) of 5 GB-months with separate operation and transfer limits. Cloud Run uses request-based billing, scales to zero and sets a one-instance maximum. **These settings do not cap spending.** Usage above the free allowances, stored source archives, retained object versions, images, logs and network traffic can cost money.

Check [Cloud Build](https://cloud.google.com/build/pricing), [Artifact Registry](https://cloud.google.com/artifact-registry/pricing) and [Secret Manager](https://cloud.google.com/secret-manager/pricing) before deploying. Artifact Registry includes only 0.5 GiB-month of free storage. Review old images and source archives periodically. [OpenAI API usage](https://openai.com/api/pricing/) is billed separately.
