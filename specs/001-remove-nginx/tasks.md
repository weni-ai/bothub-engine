# Tasks: Remove NGINX from the bothub-engine image

**Input**: Design documents from `/specs/001-remove-nginx/`
**Prerequisites**: plan.md, spec.md, research.md, quickstart.md
**Tests**: No new automated tests are requested. Validation is the build and run procedure in `quickstart.md`.

## Format: `[ID] [P?] [Story] Description`

## Phase 1: Setup

- [x] T001 Confirm the baseline: record the `nginx` line and the current package list of the production image in `specs/001-remove-nginx/research.md` (already captured in R1; confirm it matches the checked-out commit `00f223d`)

## Phase 2: Foundational

- [x] T002 Pull `bothubit/bothub-engine:6.16.0` and save its package list to `/tmp/before.txt` for the later comparison

## Phase 3: User Story 1 - The image no longer ships NGINX (Priority: P1)

**Goal**: the image has no NGINX package or binary.
**Independent Test**: quickstart step 2.

- [x] T003 [US1] Remove `nginx` from the `apt-get install` line in `Dockerfile`
- [x] T004 [US1] Build the image (`docker build -t bothub-engine:no-nginx .`), verify that `nginx`, `nginx-common`, `nginx-core` and `/usr/sbin/nginx` are absent and record the image size against the current image (SC-004)

## Phase 4: User Story 2 - The engine behaves as before (Priority: P1)

**Goal**: no regression in start-up or dependencies.
**Independent Test**: quickstart steps 2 (package comparison), 3 and 4.

- [x] T005 [US2] Compare the package lists (`/tmp/before.txt` vs the new image) and confirm that only NGINX packages and their private libraries disappear
- [x] T006 [US2] Import the Django settings and the Celery app inside the new image (quickstart step 3)
- [x] T007 [US2] Start the container with the default entrypoint and confirm there is no missing-package error (quickstart step 4); a bare container stops at the required environment variables, exactly like the baseline

## Phase 5: Polish

- [x] T008 Record the validation results (build, package diff, imports, start) in `specs/001-remove-nginx/research.md` under a "Validation results" heading
- [x] T009 Confirm that the diff outside `specs/`, `.specify/` and `.cursor/` is only the `Dockerfile` line (FR-004)

## Phase 6: Base image update (added 2026-12-11)

- [x] T010 Change `FROM python:3.8.13-slim` to `FROM python:3.8-slim-bookworm` in `Dockerfile`
- [x] T011 Build the image from the repository `Dockerfile` without any `apt` workaround, run `manage.py check`, `collectstatic` and the default entrypoint with environment variables (gunicorn answers HTTP 200)
- [x] T012 Run the Django test suite on the new image and on the previous base (archive copy) and compare the failing tests; record in `research.md` R6

## Dependencies

T001, T002 → T003 → T004 → T005, T006, T007 (parallel) → T008 → T009.

## Implementation strategy

One-line MVP: T003 and T004 deliver the fix. T005 to T007 are the safety net for the production image; do not open the pull request before they pass.

T010 → T011 → T012 (after T009).
