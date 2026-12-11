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

- Updating `python:3.8.13-slim` (Debian 11, near end of life) and other system packages.
- Updating Python dependencies.
- Building, tagging and deploying the new image (done by the owning team).

## Validation results (2026-12-11)

Built locally with Docker and compared with a baseline built the same day from the unmodified `Dockerfile` (`git show HEAD:Dockerfile`).

**Pre-existing blocker found (not caused by this change).** The `Dockerfile` cannot be built today as it is: the base `python:3.8.13-slim` is Debian 11 (bullseye), and `deb.debian.org/debian-security` no longer serves bullseye-security packages (HTTP 404 on `apt-get install`). This happens with or without `nginx` in the install list (confirmed with a plain `apt-get install apt-utils nginx` in the base image). To validate the change, both images (baseline and new) were built from copies of the `Dockerfile` that point `apt` to `archive.debian.org`; the copies are not committed. The owning team needs to decide how to fix the base image build (for example by moving to a supported Debian release or pointing `apt` to the archive) before the next release; this is outside the scope of this change.

| Check | Result |
| --- | --- |
| `nginx`, `nginx-common`, `nginx-core` packages and `/usr/sbin/nginx` in the new image | Absent |
| Packages removed compared with the baseline (387 to 360 packages) | `nginx`, `nginx-common`, `nginx-core`, six `libnginx-mod-*` modules and libraries that only they required (`libgd3`, `libgeoip1`, `libx11-6`, `libxcb1`, `libxpm4`, `libxslt1.1`, `libxau6`, `libxdmcp6`, `libbsd0`, `libmd0`) plus `iproute2` and its libraries (`libbpf0`, `libcap2`, `libcap2-bin`, `libelf1`, `libmnl0`, `libxtables12`), which are installed only as a dependency of `nginx-core` (`apt-cache rdepends --installed iproute2` lists no other package). No package of the application stack is removed. |
| Image size | 3.567 GB (baseline) to 3.552 GB (new): smaller by about 15 MB (SC-004) |
| Shared libraries of installed Python packages (`ldd` over `.so` files) | 24 files report an unresolved library in both the baseline and the new image (vendored Pillow libraries found through rpath and `_tkinter`); the count is identical, so nothing regressed |
| Import of `django`, `rest_framework`, `celery`, `psycopg2`, `gunicorn`, `gevent` and `django.contrib.gis.gdal` | OK (Django 3.2.21, GDAL 3.2.2) |
| Start with the default entrypoint | Reaches Django settings loading and stops there because the bare container lacks the required environment variables (`SECRET_KEY`, `ZEROSHOT_BEDROCK_AWS_KEY` and others). The baseline stops at the same point with the same message; no error mentions a missing package or library. |

The environment-dependent start could not be fully exercised without production settings. The production pods are the final proof: the running process list already shows that the application does not use NGINX (see R1).
