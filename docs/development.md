# Development and release readiness

Product overview and business flows are in the [README](../README.md).

## Run the backend locally

Install Docker with Linux container support and Docker Compose 2.17 or later with BuildKit enabled. From the repository root, copy `.env.example` to `.env` and set `POSTGRES_PASSWORD` to a unique URL-safe local password and generate independent `JWT_SECRET` and `OTP_SECRET` values of at least 32 characters. Keep `BACKEND_PORT=3000` or change it if that port is in use.

```sh
docker compose config --quiet
docker compose up --build --wait
docker compose ps
```

Compose starts PostgreSQL 16 and the Node.js 22 backend. The separate migration service applies Prisma migrations before the backend starts. With the default port, open these local endpoints:

- [Health check](http://127.0.0.1:3000/health) returns `{"status":"ok"}`.
- [Interactive API reference](http://127.0.0.1:3000/docs) is served by Scalar.
- [OpenAPI YAML](http://127.0.0.1:3000/docs/openapi.yaml) contains the API schema served by the running backend. The repository source is [the OpenAPI draft](../api-contract/openapi.draft.yaml).

The default Compose configuration supports the local health and documentation checks. Local OTP and authenticated catalog calls use the configured secrets in development mode. The [catalog benchmark guide](../load-tests/README.md) shows how to run those endpoints with a dedicated database. Stop the Compose stack with `docker compose down` to keep the local PostgreSQL volume for the next run.

## Deploy the demo server

The [server setup guide](../deploy/KURULUM.md) (Turkish) covers a clean Linux server, HTTPS, demo data, updates and troubleshooting for `sonlokma.truncgil.com`.

## Architecture

| Directory | Responsibility | Owner |
| --- | --- | --- |
| `mobile/lib/core`, `mobile/lib/features/customer`, `docs/design`, `web` | Flutter customer experience, shared client code, and product design | Toprak |
| `mobile/lib/features/business` | Flutter business experience | Yusuf |
| `backend`, `load-tests` | Express API, Prisma and PostgreSQL, and k6 benchmarks | Siret, with separate payment and QR ownership |
| `backend/src/modules/payments`, `backend/src/modules/qr`, `admin`, `.github/workflows` | Payments, QR pickup, admin, CI, Docker, and deployment | Yusuf |
| `api-contract` | Shared OpenAPI contract | Team |

Authentication uses phone OTP with JWT access tokens and refresh-token rotation. The backend uses Firebase Cloud Messaging for push notifications when configured.

## Backend release readiness (28 December 2026)

The backend is not yet ready for public production traffic. A passing CI run does not replace live integration checks.

| Release gate | Status and remaining verification |
| --- | --- |
| SMS sign-in ([#84](https://github.com/alitopraktug/sonlokma/issues/84)) | Provider-independent delivery and safe OTP reservation handling are merged ([#85](https://github.com/alitopraktug/sonlokma/pull/85)). Normal production OTP returns 503 until a real provider is selected and configured. Verify delivery on a real phone without logging the code. |
| E-mail sign-in ([#160](https://github.com/alitopraktug/sonlokma/issues/160)) | The first release signs users in with e-mail codes. The production switch ([#165](https://github.com/alitopraktug/sonlokma/pull/165)) is not merged yet. The admin page accepts a verified login e-mail ([#180](https://github.com/alitopraktug/sonlokma/pull/180)), but delivery through a real SMTP account is unverified. |
| Play review account ([#109](https://github.com/alitopraktug/sonlokma/issues/109)) | Dedicated, opt-in demo OTP is merged for a phone ([#112](https://github.com/alitopraktug/sonlokma/pull/112)) or an e-mail identity ([#178](https://github.com/alitopraktug/sonlokma/pull/178)); set exactly one of `REVIEW_PHONE` and `REVIEW_EMAIL`. An account without a verified phone works only with `APP_ENV=demo`, and `REVIEW_EMAIL` must match its `loginEmail`. No real account or live login has been verified. The deployment owner creates an isolated CUSTOMER account and supplies the protected values as described in the [review setup notes](../deploy/play-review.md). |
| Payments and business onboarding ([#19](https://github.com/alitopraktug/sonlokma/issues/19)) | Business package routes (list, create, update and unpublish) are active on the main branch, including [#118](https://github.com/alitopraktug/sonlokma/pull/118). Checkout initiation, the payment callback and the business application route are not connected yet. The application contract ([#100](https://github.com/alitopraktug/sonlokma/pull/100)) is merged; finalize buyer data, then test the approved routes against the payment sandbox. |
| Donations and push delivery ([#18](https://github.com/alitopraktug/sonlokma/issues/18)) | The PostgreSQL callback test in [#93](https://github.com/alitopraktug/sonlokma/pull/93) covers duplicate callbacks, a different user's claim and a single queued donor notification using a test provider. Real payment, actual FCM delivery and account-switch isolation on a device remain unverified. |
| Staging ([#22](https://github.com/alitopraktug/sonlokma/issues/22)) | A company-approved HTTPS endpoint and configuration are required. Verify migrations, health and API documentation on the internal network, then exercise OTP, catalog, orders, donations, claims and push delivery. |
| Account deletion and data safety ([#24](https://github.com/alitopraktug/sonlokma/issues/24)) | Account deletion and session/device races are covered by the [backend CI on main](https://github.com/alitopraktug/sonlokma/actions/workflows/backend.yml?query=branch%3Amain). See the [draft technical data inventory](../backend/docs/play-data-inventory.md) for retained records, external recipients and live/device checks pending company approval. |
| Deployment security ([#24](https://github.com/alitopraktug/sonlokma/issues/24)) | Review the remaining dependency and runtime image scan findings before allowing real traffic; confirm the final merged build and staging checks. |

Keep `SMS_PROVIDER`, provider credentials, `FCM_PROJECT_ID` and Google Application Default Credentials in environment configuration. Never commit credentials or Firebase service-account JSON. The deployment owner supplies the staging endpoint and authorized access; real SMS, payment and push tests must use approved test accounts, not production customer data.

The release-readiness checks are pending until the team has recorded the live test results. Do not close the donation issue or publish the production release solely because isolated tests passed.

## Validation and contributions

- [Catalog benchmark and baseline](../load-tests/README.md) covers neighborhood search and nearby package listing.
- [Contribution guide](../CONTRIBUTING.md) covers branch names, reviews, and API contract changes. Open a PR against `main` with passing checks and team review. Keep credentials in local environment configuration.
