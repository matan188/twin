# AI Digital Twin

## Quick summary

AI Digital Twin lets visitors ask the site owner about their career, skills, and experience through a web chat. The twin draws on the owner’s profile and writing style to answer in the first person, using recent messages to follow the conversation. This personal project explores hosting an AI application on Google Cloud.

## Backend stack

The Python backend uses **FastAPI** to expose a `POST /chat` endpoint, **Pydantic** to validate requests, and **Uvicorn** to serve the app locally.

The [backend](backend/server.py) builds a [system prompt](backend/context.py) from profile facts, a professional summary, communication guidelines, and text extracted from an optional LinkedIn PDF with **pypdf**. It returns a session ID with each reply and uses it to retrieve earlier messages. By default, it saves conversations as local JSON files.

- **OpenAI** generates replies using the system prompt, up to 10 messages.
- **Cloud Run** hosts the FastAPI backend as the `twin-api` service.
- **Cloud Storage** saves each chat session as a JSON file in a private bucket.
- **Secret Manager** supplies the OpenAI API key to the backend at startup.
- **Cloud Build** builds a container image from the backend source code.
- **Artifact Registry** stores the container images that Cloud Run deploys.
- **Identity and Access Management (IAM)** controls who can deploy or call the API and which resources the build and runtime service accounts can access.

## Frontend stack

The frontend uses the **Next.js App Router**, **React**, and **TypeScript**. The [home page](frontend/app/page.tsx) renders a [chat component](frontend/components/twin.tsx) styled with **Tailwind CSS** and **Lucide React** icons.

The chat component sends messages to `http://localhost:8000/chat` using the browser’s `fetch` API. It keeps the messages and session ID in React state, shows a loading indicator while waiting for a reply, and scrolls to the latest message. Refreshing the page starts a new conversation.

## Build and run locally

**No Google Cloud setup is required for local development.** Leave `GCS_BUCKET` unset to save chats in `memory/` at the repository root. Sending a message uses the [OpenAI API](https://developers.openai.com/api/docs/pricing/) and can incur charges even when both servers run locally.

Install Python 3.12, [uv](https://docs.astral.sh/uv/getting-started/installation/), and Node.js 20.9 or newer with npm. Start each terminal at the repository root.

### Backend

The API reads the following files at startup. On a fresh clone, create the two missing profile files in `backend/data/`.

| File | What to put in it |
| --- | --- |
| `facts.json` | A JSON object with at least `full_name` and `name`, for example `{"full_name":"Alex Morgan","name":"Alex"}`. |
| `summary.txt` | A short plain-text description of your background, skills, and experience. |
| `style.txt` | Communication guidelines. A starter file is included. |
| `linkedin.pdf` | Optional LinkedIn profile export. |

Create or update `backend/.env` with an OpenAI API key that has access to the model configured in [server.py](backend/server.py) (`gpt-6-luna`). Keep the key out of the frontend and Git.

```dotenv
OPENAI_API_KEY=replace-with-your-key
```

In the first terminal, install the locked dependencies and start the API. There is no separate Python build step. Run from `backend/` so the relative profile paths resolve.

```bash
cd backend
uv sync --locked
uv run --locked uvicorn server:app --reload --port 8000
```

Open [the health endpoint](http://localhost:8000/health). Expect `{"status":"healthy","storage":"local"}`. This check does not call OpenAI or test the key.

### Frontend

Keep the API running. In a second terminal, install the locked packages and start the Next.js development server.

```bash
cd frontend
npm ci
npm run dev
```

Open [http://localhost:3000](http://localhost:3000). Use port 3000 because the backend allows that browser origin by default. Send a message to test the full chat flow.

To test the production build locally, stop the development server with Ctrl+C and run these commands from `frontend/`. The build downloads Geist fonts from Google Fonts.

```bash
npm run build
npm start
```

## Run the backend on Google Cloud

The [deployment script](backend/deploy.py) builds and deploys only the API. You can keep the frontend running locally and use an authenticated proxy to reach the private service.

### Prerequisites

1. **Project and tools.** Choose a project with billing enabled. Install the [Google Cloud CLI](https://cloud.google.com/sdk/docs/install) and sign in as the deployer. Enable the Cloud Run Admin, Cloud Build, Artifact Registry, Cloud Storage, Secret Manager, and IAM APIs.
2. **Chat storage.** Create a private, regional Standard storage bucket. Use `us-central1` for both the bucket and Cloud Run to qualify for the storage free tier and keep them in the same region. Cloud Run requires a bucket for this app.
3. **API key.** Create a Secret Manager secret named `twin-openai-api-key` with the raw OpenAI key as its latest enabled version. The script reads the key from Secret Manager at runtime. It does not upload `backend/.env`.
4. **Profile files.** Prepare the same files as for local development. The script includes them in the build, including the PDF if present. Review them before uploading. The backend sends the profile context to OpenAI with each message.
5. **Permissions.** Create separate build and runtime service accounts. Check the following access before deploying.

| Identity | Access needed |
| --- | --- |
| Build service account | Cloud Run Builder (`roles/run.builder`) on the project. |
| Runtime service account | [Storage Object User](https://cloud.google.com/storage/docs/access-control/iam-roles#storage.objectUser) on the chat bucket and [Secret Manager Secret Accessor](https://cloud.google.com/run/docs/configuring/services/secrets) on `twin-openai-api-key`. |
| Deployer | [Cloud Run Source Developer and Service Usage Consumer](https://cloud.google.com/run/docs/deploying-source-code#permissions-required) on the project, Service Account User on both accounts, and [permission to set the service IAM policy](https://cloud.google.com/run/docs/securing/managing-access) for the script’s authentication flags. |
| Person testing the private API | Cloud Run Invoker (`roles/run.invoker`) on `twin-api` or equivalent access. |

### Costs and free tier

The script uses request-based billing, scales down to zero, and sets a maximum of one instance. **These settings do not cap spending.** The [Google Cloud Free Tier](https://cloud.google.com/free/docs/free-cloud-features) includes monthly allowances for Cloud Run (2 million requests, 180,000 vCPU-seconds and 360,000 GB-seconds of memory) and eligible regional Cloud Storage (5 GB-months, with separate operation limits).

[Cloud Build](https://cloud.google.com/build/pricing), [Artifact Registry](https://cloud.google.com/artifact-registry/pricing), and [Secret Manager](https://cloud.google.com/secret-manager/pricing) have separate free allowances. Builds, retained images, storage, secret access and network traffic can incur charges. OpenAI bills API usage separately. Keep the default private deployment to prevent anonymous visitors from generating paid requests.

### Deploy and test privately

From the repository root, replace the example values with your project ID, bucket name (without `gs://`), and service account emails. Export them in the shell because the deployment script does not load `.env`.

```bash
export PROJECT_ID="your-project-id"
export REGION="us-central1"
export MEMORY_BUCKET="your-chat-bucket"
export RUNTIME_SA="twin-runtime@${PROJECT_ID}.iam.gserviceaccount.com"
export BUILD_SA="twin-build@${PROJECT_ID}.iam.gserviceaccount.com"
python3 backend/deploy.py
```

Cloud Build installs `backend/requirements.txt` and builds the container. Artifact Registry stores the image. Cloud Run starts the `twin-api` service with `GCS_BUCKET` set to `MEMORY_BUCKET`.

Stop any local API using port 8000. In the same shell as the deployment, start the [Cloud Run proxy](https://cloud.google.com/sdk/gcloud/reference/run/services/proxy) and leave it running.

```bash
gcloud run services proxy twin-api --project="$PROJECT_ID" --region="$REGION" --port=8000
```

Check [the health endpoint](http://localhost:8000/health) for `"storage":"gcs"`, then open the [local frontend](http://localhost:3000). The proxy lets the existing client reach the private API at its hardcoded address. A hosted frontend would need a reachable API URL and an authentication strategy.
