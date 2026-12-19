import argparse
import os
import shutil
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory


def main():
    parser = argparse.ArgumentParser(allow_abbrev=False)
    parser.add_argument(
        "--public-demo",
        action="store_true",
        help="Allow anonymous requests, including paid chats",
    )
    public_demo = parser.parse_args().public_demo

    backend = Path(__file__).resolve().parent
    project = os.environ["PROJECT_ID"]
    region = os.environ["REGION"]
    bucket = os.environ["MEMORY_BUCKET"]
    origin = os.environ["WEB_ORIGIN"] if public_demo else "http://localhost:3000"
    history_read = "false" if public_demo else "true"
    runtime_account = os.environ["RUNTIME_SA"]
    build_account = os.environ["BUILD_SA"]

    with TemporaryDirectory() as directory:
        source = Path(directory)
        for name in ("server_gcp.py", "context.py", "resources.py", ".python-version"):
            shutil.copy2(backend / name, source / name)

        shutil.copy2(backend / "requirements-gcp.txt", source / "requirements.txt")
        (source / "Procfile").write_text(
            "web: uvicorn server_gcp:app --host 0.0.0.0 --port $PORT\n",
            encoding="utf-8",
        )

        (source / "data").mkdir()
        for name in ("facts.json", "summary.txt", "style.txt"):
            shutil.copy2(backend / "data" / name, source / "data" / name)

        pdf = backend / "data" / "linkedin.pdf"
        if pdf.is_file():
            shutil.copy2(pdf, source / "data" / pdf.name)

        subprocess.run(
            [
                "gcloud", "run", "deploy", "twin-api",
                f"--project={project}",
                f"--region={region}",
                f"--source={source}",
                "--update-build-env-vars=GOOGLE_PYTHON_VERSION=3.13.x",
                f"--service-account={runtime_account}",
                f"--build-service-account=projects/{project}/serviceAccounts/{build_account}",
                "--scaling=auto",
                "--min=0",
                "--max=1",
                "--cpu-throttling",
                "--cpu=1",
                "--memory=512Mi",
                "--concurrency=1",
                "--timeout=60s",
                f"--set-env-vars=GCS_BUCKET={bucket},CORS_ORIGINS={origin},"
                f"ENABLE_HISTORY_READ={history_read}",
                "--set-secrets=OPENAI_API_KEY=twin-openai-api-key:latest",
                "--allow-unauthenticated" if public_demo else "--no-allow-unauthenticated",
            ],
            check=True,
        )


if __name__ == "__main__":
    main()
