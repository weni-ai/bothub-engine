# bothub-engine Constitution

## Core Principles

### I. Minimal Container Surface
The production image MUST contain only the packages the application needs to run. A package that is installed but never started (for example a web server, editors or build tools left over from earlier setups) is attack surface and a source of scanner findings, and MUST be removed from the image instead of being kept patched.

### II. Evidence Before Removal
Before a package, service or file is removed from the image or the repository, the change MUST be backed by evidence that nothing uses it: a search of the repository (code, entrypoints, compose files, CI, docs) and, when available, a check of the running workloads. The evidence is recorded in the feature spec or research notes.

### III. Behavior-Preserving Changes
Infrastructure and security changes MUST NOT change application behavior. The container entrypoint (`entrypoint.sh`), the Gunicorn bind address and port, and the Django settings stay as they are unless the spec says otherwise. Any change that could alter runtime behavior MUST be verified by building the image and starting the application.

### IV. Reproducible Image Builds
The `Dockerfile` MUST build from a clean checkout with the pinned tool versions already declared (Python base image, pip, poetry, gunicorn). Changes to the build MUST be verified with a local `docker build` before opening a pull request.

### V. Small, Reviewable Pull Requests
Each pull request addresses one concern, uses the branch prefixes `feature/`, `fix/` or `docs/`, and carries the `cloud` label when it comes from the Cloud team. Commit titles are at most 80 characters.

## Technology Constraints

- Language and framework: Python 3.8 (`python:3.8.13-slim` base image), Django and Django REST Framework, dependencies managed by Poetry (`pyproject.toml`, `poetry.lock`).
- Runtime: Gunicorn with the `gevent` worker class, started by `entrypoint.sh`. Celery workers use the same image.
- Delivery: image built and pushed to Docker Hub by `.github/workflows/build-bothub-engine-push-tag-dockerhub.yaml`.

## Development Workflow and Quality Gates

- Spec Kit artifacts live in `specs/<NNN-feature>/` and are committed with the change.
- The default branch is `master`. Work happens on a delivery branch and reaches `master` only through a reviewed pull request.
- Lint rules of the repository (`.flake8`, `.pre-commit-config.yaml`) and the existing test suite MUST keep passing when code is touched. For image-only changes, a successful image build and a successful application start are the minimum gate.
- Secrets MUST NOT be committed or printed in logs, PR descriptions or comments.

## Governance

This constitution guides Spec Kit planning for this repository. A plan that violates a principle MUST justify the violation in its Complexity Tracking section. Amendments are made through a pull request that updates this file.

**Version**: 1.0.0 | **Ratified**: 2026-12-11 | **Last Amended**: 2026-12-11
