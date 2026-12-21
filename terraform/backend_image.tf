locals {
  backend_directory = abspath("${path.module}/../backend")
  backend_files = [
    ".dockerignore",
    "Dockerfile",
    "server.py",
    "context.py",
    "resources.py",
    "requirements.txt",
    "data/facts.json",
    "data/summary.txt",
    "data/style.txt",
    "data/linkedin.pdf",
  ]
  backend_source_hash = var.build_backend_image ? sha256(jsonencode({
    for file in local.backend_files : file => filesha256("${local.backend_directory}/${file}")
    if fileexists("${local.backend_directory}/${file}")
  })) : null

  backend_image_repository = "${module.source_build.repository_url}/twin-api"
  backend_image = var.build_backend_image ? (
    "${local.backend_image_repository}@${docker_registry_image.backend[0].sha256_digest}"
  ) : var.backend_image
}

resource "docker_image" "backend" {
  count = var.build_backend_image ? 1 : 0
  name  = "${local.backend_image_repository}:src-${local.backend_source_hash}"

  build {
    context  = local.backend_directory
    platform = "linux/amd64"
  }
}

resource "docker_registry_image" "backend" {
  count         = var.build_backend_image ? 1 : 0
  name          = docker_image.backend[0].name
  keep_remotely = true
}
