import json
import logging
import os
import uuid
from contextlib import asynccontextmanager
from datetime import datetime

from dotenv import load_dotenv
from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from openai import OpenAI
from pydantic import BaseModel, Field

from context import prompt

logger = logging.getLogger(f"uvicorn.error.{__name__}")

# Load environment variables
load_dotenv()


@asynccontextmanager
async def lifespan(app: FastAPI):
    logger.info("Server GCP started")
    yield


app = FastAPI(lifespan=lifespan)

# Configure CORS
origins = os.getenv("CORS_ORIGINS", "http://localhost:3000").split(",")
app.add_middleware(
    CORSMiddleware,
    allow_origins=origins,
    allow_credentials=False,
    allow_methods=["GET", "POST", "OPTIONS"],
    allow_headers=["*"],
)

# Initialize OpenAI client
client = OpenAI(
    api_key=os.getenv("OPENAI_API_KEY"),
    timeout=30.0,
    max_retries=0,
)

# Memory storage configuration
GCS_BUCKET = os.getenv("GCS_BUCKET", "")
MEMORY_DIR = os.getenv("MEMORY_DIR", "../memory")

if os.getenv("K_SERVICE") and not GCS_BUCKET:
    raise RuntimeError("Cloud Run requires GCS_BUCKET for persistent history.")

if GCS_BUCKET:
    from google.api_core.exceptions import NotFound, PreconditionFailed
    from google.cloud import storage

    gcs_bucket = storage.Client().bucket(GCS_BUCKET)
    storage_name = "gcs"
else:
    storage_name = "local"


# Request/Response models
class ChatRequest(BaseModel):
    message: str = Field(min_length=1, max_length=2000)
    session_id: uuid.UUID | None = None


class ChatResponse(BaseModel):
    response: str
    session_id: str


# Memory management functions
def get_memory_path(session_id: str) -> str:
    return f"{session_id}.json"


def load_conversation(session_id: str) -> list[dict]:
    """Load conversation history from a local JSON file."""
    file_path = os.path.join(MEMORY_DIR, get_memory_path(session_id))
    try:
        with open(file_path, "r") as f:
            return json.load(f)
    except FileNotFoundError:
        return []


def save_conversation(session_id: str, messages: list[dict]):
    """Save conversation history to a local JSON file."""
    os.makedirs(MEMORY_DIR, exist_ok=True)
    file_path = os.path.join(MEMORY_DIR, get_memory_path(session_id))
    with open(file_path, "w") as f:
        json.dump(messages, f, indent=2)


def read_history(session_id: str) -> tuple[list[dict], int | None]:
    if not GCS_BUCKET:
        return load_conversation(session_id), None

    blob = gcs_bucket.blob(get_memory_path(session_id))
    try:
        data = blob.download_as_bytes()
    except NotFound:
        return [], 0

    return json.loads(data), int(blob.generation)


def write_history(session_id: str, messages: list[dict], generation: int | None):
    if not GCS_BUCKET:
        save_conversation(session_id, messages)
        return

    blob = gcs_bucket.blob(get_memory_path(session_id))
    try:
        blob.upload_from_string(
            json.dumps(messages),
            content_type="application/json",
            if_generation_match=generation,
        )
    except PreconditionFailed as exc:
        raise HTTPException(
            status_code=409,
            detail="Another request updated this conversation. Retry your message.",
        ) from exc


@app.get("/")
async def root():
    return {
        "message": "AI Digital Twin API",
        "memory_enabled": True,
        "storage": storage_name,
    }


@app.get("/health")
async def health_check():
    return {"status": "healthy", "storage": storage_name}


@app.post("/chat", response_model=ChatResponse)
async def chat(request: ChatRequest):
    stage = "initialize_session"
    try:
        # Generate session ID if not provided
        session_id = str(request.session_id or uuid.uuid4())

        # Load conversation history
        stage = "read_history"
        conversation, generation = read_history(session_id)

        # Build messages for OpenAI
        stage = "build_messages"
        messages = [{"role": "system", "content": prompt()}]

        # Add conversation history (keep last 10 messages for context window)
        for msg in conversation[-10:]:
            messages.append({"role": msg["role"], "content": msg["content"]})

        # Add current user message
        messages.append({"role": "user", "content": request.message})

        # Call OpenAI API
        stage = "call_openai"
        response = client.chat.completions.create(
            model="gpt-6-luna",
            messages=messages,
        )
        logger.info("OpenAI returned model=%s", response.model)

        stage = "process_openai_response"
        assistant_response = response.choices[0].message.content

        # Update conversation history
        conversation.append(
            {"role": "user", "content": request.message, "timestamp": datetime.now().isoformat()}
        )
        conversation.append(
            {
                "role": "assistant",
                "content": assistant_response,
                "timestamp": datetime.now().isoformat(),
            }
        )

        # Save conversation
        stage = "write_history"
        write_history(session_id, conversation, generation)

        stage = "build_response"
        return ChatResponse(response=assistant_response, session_id=session_id)

    except HTTPException:
        raise
    except Exception as exc:
        logger.exception(
            "Chat request failed stage=%s storage=%s error_type=%s "
            "upstream_status=%s upstream_code=%s",
            stage,
            storage_name,
            type(exc).__name__,
            getattr(exc, "status_code", None),
            getattr(exc, "code", None),
        )
        raise HTTPException(status_code=500, detail="Chat request failed") from exc


if os.getenv("ENABLE_HISTORY_READ", "false").lower() == "true":
    @app.get("/conversation/{session_id}")
    async def get_conversation(session_id: uuid.UUID):
        conversation, _ = read_history(str(session_id))
        return {"session_id": str(session_id), "messages": conversation}


if __name__ == "__main__":
    import uvicorn

    uvicorn.run(app, host="0.0.0.0", port=8000)
