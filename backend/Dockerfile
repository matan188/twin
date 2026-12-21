FROM python:3.13-slim

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY server.py context.py resources.py ./
COPY data/ ./data/
RUN test -r data/facts.json && test -r data/summary.txt

CMD ["sh", "-c", "exec uvicorn server:app --host 0.0.0.0 --port \"${PORT:-8080}\""]
