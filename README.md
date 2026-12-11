# SonLokma

SonLokma helps bakeries, cafés, restaurants, and markets sell surplus food in discounted surprise packages. Customers browse nearby packages, reserve and pay for them, and collect them in store using a QR code. They can also donate a meal that someone else can claim for free.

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
- [OpenAPI YAML](http://127.0.0.1:3000/docs/openapi.yaml) contains the API schema served by the running backend. The repository source is [the OpenAPI draft](api-contract/openapi.draft.yaml).

The default Compose configuration supports the local health and documentation checks. Local OTP and authenticated catalog calls use the configured secrets in development mode. The [catalog benchmark guide](load-tests/README.md) shows how to run those endpoints with a dedicated database. Stop the Compose stack with `docker compose down` to keep the local PostgreSQL volume for the next run.

## Architecture

| Directory | Responsibility | Owner |
| --- | --- | --- |
| `mobile/lib/core`, `mobile/lib/features/customer`, `docs/design`, `web` | Flutter customer experience, shared client code, and product design | Toprak |
| `mobile/lib/features/business` | Flutter business experience | Yusuf |
| `backend`, `load-tests` | Express API, Prisma and PostgreSQL, and k6 benchmarks | Siret, with separate payment and QR ownership |
| `backend/src/modules/payments`, `backend/src/modules/qr`, `admin`, `.github/workflows` | Payments, QR pickup, admin, CI, Docker, and deployment | Yusuf |
| `api-contract` | Shared OpenAPI contract | Team |

Authentication uses phone OTP with JWT access tokens and refresh-token rotation. The backend uses Firebase Cloud Messaging for push notifications when configured.

## Validation and contributions

- [Catalog benchmark and baseline](load-tests/README.md) covers neighborhood search and nearby package listing.
- [Contribution guide](CONTRIBUTING.md) covers branch names, reviews, and API contract changes. Open a PR against `main` with passing checks and team review. Keep credentials in local environment configuration.

## Roadmap

- Week 1 (25 Nov–2 Dec): design, API contract, backend foundation, and phone sign-in.
- Week 2 (3–9 Dec): discovery, purchase, QR pickup, and suspended meal donations and claims.
- Week 3 (10–16 Dec): landing page, Docker, deployment, app stores, and v1.0.0.
