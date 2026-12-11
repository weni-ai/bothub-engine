# Research: Remove NGINX from the bothub-engine image

## R1. Is NGINX used by the engine?

**Decision**: No. Remove it.

**Evidence** (2026-12-11):

- Repository: searching every tracked file for `nginx` (excluding `poetry.lock` and `CHANGELOG.md`) finds only `Dockerfile` line 8, the `apt-get install` command.
- `entrypoint.sh` runs `python manage.py collectstatic` and then either `python3 manage.py runserver 0.0.0.0:80` (development mode) or `gunicorn bothub.wsgi --timeout 999999 -c gunicorn.conf.py`. `gunicorn.conf.py` binds `0.0.0.0:80` with the `gevent` worker.
- Production pod `engine-dd795fcd5-62rgd` (image `bothubit/bothub-engine:6.16.0`, Debian 11, `nginx 1.18.0-6.1+deb11u3` installed): the process list holds `entrypoint.sh`, four `gunicorn` processes and shells; there is no `nginx` process, no `/run/nginx.pid` and `/var/log/nginx` is empty.
- Staging pods `engine-7cdcc65b95-5npq8` and `engine-celery-64588b8d95-fqww9` (image `6.16.0-staging`): same result, no NGINX process.
- `/etc/nginx/sites-enabled/default` exists only because the package ships it.

**Alternatives considered**: upgrade NGINX to the fixed version (rejected: the package is not used, and Debian 11 is outside normal support, so a fix may not arrive); keep the package and disable HTTP/2 (rejected: leaves attack surface and the finding).

## R2. How to remove it

**Decision**: delete `nginx` from the `apt-get install --no-install-recommends --no-install-suggests -y gcc bzip2 git curl nginx libpq-dev gettext libgdal-dev python3-cffi python3-gdal vim` line in `Dockerfile`. Nothing else changes.

**Rationale**: `--no-install-recommends` is already used, so the removal drops `nginx`, `nginx-common`, `nginx-core` and the libraries that only they require. No other layer references NGINX.

## R3. Risk: libraries that only NGINX pulled in

**Decision**: prove it by experiment, not by assumption. Build the new image and compare its installed package list (`dpkg-query -W`) with the current production image; every package that disappears must be explained by NGINX. Then start the container and import the Django and Celery modules.

**Rationale**: the Python dependencies are installed with Poetry (wheels or compiled against `libpq-dev`, `libgdal-dev`, `libffi-dev` and `libssl-dev`, all still installed explicitly), so the risk is low, but the check costs minutes.

## R4. Validation method

**Decision**: local `docker build` of the branch, package-list comparison, `nginx` binary absence, container start with the default entrypoint (Gunicorn on port 80) and `import` of the Django settings and Celery app. See `quickstart.md`.

**Rationale**: it exercises exactly the artifact that is shipped. Unit tests are not affected because no code changes.

## R5. Out of scope

- Updating other system packages (the base image is handled in R6).
- Updating Python dependencies.
- Building, tagging and deploying the new image (done by the owning team).

## Validation results (2026-12-11)

Built locally with Docker and compared with a baseline built the same day from the unmodified `Dockerfile` (`git show HEAD:Dockerfile`).

**Pre-existing blocker found (not caused by this change).** The `Dockerfile` cannot be built today as it is: the base `python:3.8.13-slim` is Debian 11 (bullseye), and `deb.debian.org/debian-security` no longer serves bullseye-security packages (HTTP 404 on `apt-get install`). This happens with or without `nginx` in the install list (confirmed with a plain `apt-get install apt-utils nginx` in the base image). To validate the change, both images (baseline and new) were built from copies of the `Dockerfile` that point `apt` to `archive.debian.org`; the copies are not committed. This blocker is fixed in the same pull request by moving the base image to Debian 12 (see R6).

| Check | Result |
| --- | --- |
| `nginx`, `nginx-common`, `nginx-core` packages and `/usr/sbin/nginx` in the new image | Absent |
| Packages removed compared with the baseline (387 to 360 packages) | `nginx`, `nginx-common`, `nginx-core`, six `libnginx-mod-*` modules and libraries that only they required (`libgd3`, `libgeoip1`, `libx11-6`, `libxcb1`, `libxpm4`, `libxslt1.1`, `libxau6`, `libxdmcp6`, `libbsd0`, `libmd0`) plus `iproute2` and its libraries (`libbpf0`, `libcap2`, `libcap2-bin`, `libelf1`, `libmnl0`, `libxtables12`), which are installed only as a dependency of `nginx-core` (`apt-cache rdepends --installed iproute2` lists no other package). No package of the application stack is removed. |
| Image size | 3.567 GB (baseline) to 3.552 GB (new): smaller by about 15 MB (SC-004) |
| Shared libraries of installed Python packages (`ldd` over `.so` files) | 24 files report an unresolved library in both the baseline and the new image (vendored Pillow libraries found through rpath and `_tkinter`); the count is identical, so nothing regressed |
| Import of `django`, `rest_framework`, `celery`, `psycopg2`, `gunicorn`, `gevent` and `django.contrib.gis.gdal` | OK (Django 3.2.21, GDAL 3.2.2) |
| Start with the default entrypoint | Reaches Django settings loading and stops there because the bare container lacks the required environment variables (`SECRET_KEY`, `ZEROSHOT_BEDROCK_AWS_KEY` and others). The baseline stops at the same point with the same message; no error mentions a missing package or library. |

The environment-dependent start could not be fully exercised without production settings. The production pods are the final proof: the running process list already shows that the application does not use NGINX (see R1).

## R6. Base image: Debian 11 to Debian 12 (2026-12-11)

**Decision**: `FROM python:3.8.13-slim` becomes `FROM python:3.8-slim-bookworm`.

**Why**: Debian 11 (bullseye) lost its security repository, so `apt-get install` returns 404 and the image cannot be built. Debian 12 (bookworm) is supported. `pyproject.toml` pins `python = "~=3.8.13"`, so the image must stay on Python 3.8; the `3.8-slim-bookworm` tag resolves to Python 3.8.20 (a patch update inside the same line). The tag is floating inside 3.8 on purpose, to receive Python 3.8 patch releases and Debian security rebuilds when the owning team rebuilds the image.

**Alternatives considered**: pointing `apt` to `archive.debian.org` (rejected: unsupported packages, no security fixes, which is the opposite of the ticket goal); `python:3.10-slim` or newer (rejected: needs a dependency and lock file update, out of scope); pinning a full tag such as `python:3.8.20-slim-bookworm` (valid; not chosen to keep patch updates automatic; the owning team may pin it).

**Validation** (Docker, build from the changed `Dockerfile`, compared with the same `Dockerfile` on the previous base built through `archive.debian.org`):

| Check | Bookworm (new) | Bullseye (baseline, archive copy) |
| --- | --- | --- |
| Build with the repository `Dockerfile` | OK, no workaround needed | Fails (404) unless `apt` points to the archive |
| OS and Python | Debian 12, Python 3.8.20 | Debian 11, Python 3.8.13 |
| `poetry install` from `poetry.lock` | OK, all packages installed | OK |
| Import `django` 3.2.21, `gevent` 22.10.2, `psycopg2` 2.9.7, `gunicorn` 19.9.0 | OK | Not repeated separately (the test run below imports the full app) |
| `python manage.py check` | No issues | Not repeated separately |
| `collectstatic` | 188 files copied, 572 post-processed | Ran before the tests, output not recorded |
| Default entrypoint (`entrypoint.sh`) with the required environment variables | gunicorn starts, `GET /` returns HTTP 200 | Not repeated |
| `nginx` binary in the image | Absent | Absent (change of this pull request) |
| Django test suite (`manage.py test`, 381 tests) against PostgreSQL 15, Redis 7 and Elasticsearch 7.17 | 368 pass; 13 do not pass (4 failures, 9 errors) | 366 pass; 15 do not pass (4 failures, 11 errors) |

The failing tests on bookworm are a subset of the failing tests on bullseye, so the base image change introduces no new failure. They appear to need external services or configuration that the local run did not provide (for example the `OIDC_OP_TOKEN_ENDPOINT` setting, reCAPTCHA and the xlsx export tests) and were not investigated further; the two extra errors on bullseye are Elasticsearch log tests, probably dependent on index timing. The suite is not part of any CI workflow of this repository (only the image build workflow exists), so the numbers above are for comparison only.

**Package differences to be aware of** (not used by the application code): `libgdal-dev` / `python3-gdal` move from GDAL 3.2.2 to 3.6.2. The code does not import `osgeo` or `django.contrib.gis` (checked by search), and `python3-gdal` is a Debian package for the system Python, not for `/usr/local/bin/python`, so `osgeo` cannot be imported by the application on the new base (confirmed) and was not expected to be on the old one. OpenSSL moves from 1.1.1 to 3.0 and glibc from 2.31 to 2.36; the Python wheels are installed from `poetry.lock` and imported without errors.

**Not covered**: a real deploy. The running staging pod is the final proof; the owning team should build the image through their tag workflow and smoke-test it in staging before production. Python 3.8 itself is end of life (since October 2024); moving beyond it needs a dependency upgrade and is a separate change.
