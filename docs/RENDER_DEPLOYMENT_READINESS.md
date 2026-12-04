# FarmApp Render + Neon deployment readiness

**Last verified:** 2026-12-04  
**Repository:** `princezdavidz-ctrl/FarmApp`  
**Hosting target:** Render + Neon (AWS is not the hosting target for FarmApp)

This runbook records the required deployment order and the release configuration shared by the Farmer, Buyer, Driver, Supplier, Veterinary, and CRM clients.

## Canonical production endpoints

- Laravel API: `https://farmapp-api-ndwz.onrender.com`
- API prefix: `/api/v1`
- API health endpoint: `/up`
- CRM: `https://farmapp-crm.onrender.com`

Render services are in the **My Workspace** workspace, Frankfurt region for the API. Both FarmApp Render services currently have automatic deployment disabled. A Git merge therefore does not deploy code to Render; deploys must be deliberately triggered after the readiness gates below are met.

## Client API configuration

All five Flutter clients must be built with the same production API base URL:

```text
https://farmapp-api-ndwz.onrender.com/api/v1
```

Pass it at build time; do not replace release configuration with emulator or localhost URLs:

```sh
for app in proj buyer Drivers Suppliers Vetinaries; do
  flutter build apk --release \
    --dart-define=API_BASE_URL=https://farmapp-api-ndwz.onrender.com/api/v1 \
    --project-dir "$app"
done
```

The release clients intentionally fail fast when `API_BASE_URL` is missing. Development builds may continue to use the local emulator/desktop defaults.

## CRM configuration

The CRM is a separate Render Static Site. Set this build-time variable on the `farmapp-crm` service:

```text
VITE_API_BASE_URL=https://farmapp-api-ndwz.onrender.com/api/v1
```

The `/api/v1` fallback in `crm/src/api.js` is suitable only when the API is reverse-proxied on the same origin. Vite's development proxy does not run in the deployed static site. Confirm the absolute API URL is present in the Render build environment before building the CRM.

## API browser-origin configuration

Set `CORS_ALLOWED_ORIGINS` on the Laravel API to the exact browser origins that need access, including:

```text
https://farmapp-crm.onrender.com
```

Add any approved custom production website origins explicitly. Do not use a wildcard for production. Mobile clients use bearer tokens and are not governed by browser CORS.

## Neon database gates

The Neon project is `farmapp-production` in `aws-eu-central-1`, PostgreSQL 17.

- Production branch: `br-weathered-forest-bhuedjg3`
- Staging branch: `br-royal-hill-bhj7oh3`

At the last recorded readiness check, both branches were empty and no migrations had been run. Recheck branch state before any migration. Run and validate all migrations against the isolated staging branch first. Verify the schema, indexes, constraints, seed-free application startup, and representative API flows before considering production.

**Do not point the Render API at the staging database. Do not run production migrations without an approved maintenance window, backup, and rollback plan.** The backend container startup currently applies migrations, so production deployment must be coordinated with the database migration plan.

## Deployment order

1. Confirm the current `main` commit and require all GitHub CI jobs to pass.
2. Validate migrations on the isolated Neon staging branch.
3. Configure and verify Render API environment variables, including `APP_KEY`, `APP_URL`, production `DB_URL`, `DB_SSLMODE=require`, mail transport, Firebase credentials (if push is enabled), and exact `CORS_ALLOWED_ORIGINS`.
4. Verify the API's database-backed health and authentication, farmer, buyer, driver, supplier, veterinary, notification, transport-arrival, and delivery-confirmation flows against staging.
5. Back up production Neon data and approve the production migration/deployment window.
6. Deploy the API to Render and verify `/up`, logs, database connectivity, and API smoke tests.
7. Build and deploy the CRM with the absolute `VITE_API_BASE_URL`; verify sign-in, token refresh, role access, and core CRM workflows.
8. Build each Flutter release with the canonical `API_BASE_URL`; verify authentication/OTP and the app-specific workflows on real devices.
9. Keep the prior AWS EC2 backend available until Render and all client flows are accepted and cutover is explicitly approved.

## Current operational constraints

- Render API and CRM automatic deploys are disabled; Git merges alone do not publish them.
- At the 2026-12-04 check, both live Render deploys still referenced commit `4d43595c7baa4bb94a59c2fdf1b05f48f17fb081`, while repository `main` had advanced to `8cb49ec6eda308d5302c24605077d1c97453e1d7`. Reconcile this deployment gap only after the database gates pass.
- The current API service is on Render's free plan. A persistent Laravel queue worker and scheduler are not yet provisioned there. Do not add paid Render resources without approval.
- Confirm durable object storage and backup/restore before relying on user-uploaded files in production.
- Keep M-Pesa in sandbox until live Daraja credentials, callback security, reconciliation, and explicit live-payment approval are complete.
- A green GitHub build validates code and migration compatibility; it does not by itself prove production database, CORS, mail, storage, queue, or payment readiness.
