# AI Digital Twin

## Quick summary

AI Digital Twin lets visitors ask the site owner about their career, skills, and experience through a web chat. The twin draws on the owner’s profile and writing style to answer in the first person, using recent messages to follow the conversation. This personal project explores hosting an AI application on Google Cloud.

## Backend stack

The Python backend uses **FastAPI** to expose a `POST /chat` endpoint, **Pydantic** to validate requests, and **Uvicorn** to serve the app locally. For each message, the backend sends OpenAI the [system prompt](backend/context.py), up to 10 previous messages, and the visitor’s new question. The prompt combines personal facts, a professional summary, communication guidelines, and text extracted from an optional LinkedIn PDF with **pypdf**.

The [backend](backend/server.py) returns the reply and a session ID, then uses that ID to look up the conversation on subsequent requests. It saves each conversation as a local JSON file by default. The [deployment script](backend/deploy.py) deploys the API to **Cloud Run**, where it stores conversation history in **Cloud Storage**.

## Frontend stack

The frontend uses the **Next.js App Router**, **React**, and **TypeScript**. The [home page](frontend/app/page.tsx) renders a [chat component](frontend/components/twin.tsx) styled with **Tailwind CSS** and **Lucide React** icons.

The chat component sends messages to `http://localhost:8000/chat` using the browser’s `fetch` API. It keeps the messages and session ID in React state, shows a loading indicator while waiting for a reply, and scrolls to the latest message. Refreshing the page starts a new conversation.
