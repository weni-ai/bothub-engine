# Feature Specification: Remove NGINX from the bothub-engine image

**Feature Branch**: `fix/remove-nginx`
**Created**: 2026-12-11
**Status**: Implemented
**Input**: User description: "bothub-engine: remover NGINX"

## Context

The security team (Orca, ticket CLOUDW-4838) reports NGINX vulnerabilities (HTTP/2, CVE-2026-123007 and CVE-2026-123633) in the production image `bothubit/bothub-engine:6.16.0`. The image installs the Debian `nginx` package (1.18.0), but no NGINX process runs in the production or staging workloads: the container starts `entrypoint.sh`, which runs only Gunicorn (or the Django development server). The package is unused, so the finding can be closed by removing the package instead of upgrading it.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - The image no longer ships a web server it does not use (Priority: P1)

As a member of the security and cloud teams, I want the engine image to stop containing NGINX, so that the vulnerability scanner no longer reports NGINX findings for this workload and the image has less attack surface.

**Why this priority**: This is the whole purpose of the change. The NGINX findings on this image cannot be closed in any other way except upgrading a package that nobody uses.

**Independent Test**: Build the image from the branch and inspect it: the `nginx` package and the `/usr/sbin/nginx` binary are absent, and the image keeps all other packages the application needs.

**Acceptance Scenarios**:

1. **Given** the image built from the change, **When** the installed packages are listed, **Then** no `nginx`, `nginx-common` or `nginx-core` package is present.
2. **Given** the image built from the change, **When** the filesystem is inspected, **Then** `/usr/sbin/nginx` does not exist.
3. **Given** a vulnerability scan of the new image, **When** the results are reviewed, **Then** no NGINX finding is reported for the image.

---

### User Story 2 - The engine behaves exactly as before (Priority: P1)

As an operator of the platform, I want the engine, Celery workers and Celery beat to start and serve requests exactly as before, so that removing NGINX causes no outage.

**Why this priority**: The image is used by production services (API, Celery workers, beat, Elasticsearch queue worker). A regression here is worse than the vulnerability.

**Independent Test**: Start a container from the new image with the same entrypoint and confirm that Gunicorn starts, binds port 80 and that the Python dependencies import correctly.

**Acceptance Scenarios**:

1. **Given** the new image, **When** the container starts with the default entrypoint, **Then** the Gunicorn process starts and listens on port 80, as in the current image.
2. **Given** the new image, **When** the Django application and Celery are loaded, **Then** all installed Python dependencies import without missing system libraries.
3. **Given** the new image, **When** the command of any current deployment (web, Celery worker, Celery beat) is used, **Then** it starts without errors related to a missing package.

---

### Edge Cases

- A deployment or script that expects `nginx` inside the container: the repository and the running workloads must show no such use (verified in the research notes).
- System libraries that were installed only as dependencies of `nginx` and are used by Python packages: the build and the dependency import check must pass without them.
- The development mode (`RUN_AS_DEVELOPMENT_MODE`) uses the Django development server and must keep working.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The image build MUST NOT install the `nginx` package or any of its sub-packages.
- **FR-002**: The image MUST keep every other system package currently installed explicitly by the build, so the application behaves as before.
- **FR-003**: The container entrypoint, the listening port and the process started by default MUST remain unchanged.
- **FR-004**: The change MUST NOT alter application code, settings or Python dependencies.
- **FR-005**: The repository MUST contain a record of the evidence that NGINX is not used (repository search and observation of the running workloads).

### Key Entities

- **Container image `bothub-engine`**: the artifact built from the `Dockerfile` and deployed for the API, Celery workers and Celery beat.
- **Vulnerability finding**: the scanner report tied to the NGINX package in the image.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A scan of the rebuilt image reports zero NGINX-related findings (down from the current findings).
- **SC-002**: 100% of the current process types (web, Celery worker, Celery beat) start from the new image without errors.
- **SC-003**: The number of services that stop working after the change is zero.
- **SC-004**: The image does not grow compared to the current one (removing a package must not increase its size).

## Assumptions

- No external process, sidecar or script starts NGINX inside the engine container. Verified in the repository and in the running pods (production and staging).
- The base image (`python:3.8.13-slim`) and the other packages are out of scope; they are not updated in this change.
- The new image version is generated and deployed by the owning team through their usual release flow after the pull request is merged.

## Clarifications

### Session 2026-12-11

- Q: Does anything in the repository or in the running workloads use the `nginx` package? → A: No. The only reference in the repository is the `apt-get install` line of the `Dockerfile` (search over all tracked files, excluding lock files and the changelog). In the production pod `engine-dd795fcd5-62rgd` and the staging pod `engine-7cdcc65b95-5npq8` the process list holds only `entrypoint.sh`, `gunicorn` and shells, there is no `nginx.pid` and `/var/log/nginx` is empty. `entrypoint.sh` starts only `gunicorn bothub.wsgi` (bind `0.0.0.0:80`, `gevent` worker) or, in development mode, `manage.py runserver`. The Celery pods run `celery`, also without NGINX.
- Q: Should the base image (`python:3.8.13-slim`, Debian 11) or other packages be updated in the same change? → A: Yes, the base image only (updated 2026-12-11 at the request of the ticket owner). The Debian 11 security repository was retired, so the `Dockerfile` could not be built at all; the base moves to `python:3.8-slim-bookworm` (Debian 12, same Python 3.8 line required by `pyproject.toml`). Other packages and Python dependencies stay unchanged. See research R6.
- Q: Could system libraries that came only as dependencies of `nginx` be needed by Python packages? → A: To be proven by building the image and comparing the installed package list with the current production image; the plan includes this check (research R3 and task T004). The Python dependencies are installed by Poetry from the lock file and do not depend on NGINX.
- Q: Which release flow publishes the new image? → A: The owning team's tag-based workflow (`build-bothub-engine-push-tag-dockerhub.yaml`). Out of scope for this change; the PR only changes the build input.
