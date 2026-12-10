# Catalog benchmark

The benchmark makes authenticated, read-only requests to neighborhood search and nearby package listing. It uses a dedicated PostgreSQL 16 database named `sonlokma_loadtest`, one test neighborhood, 10 businesses, and 100 active packages. The workload is 10 virtual users for 30 seconds. Each iteration searches neighborhoods, fetches up to 20 nearby packages, and pauses for one second.

The script expects fewer than 1% failed HTTP requests, more than 99% successful response checks, and p95 response times below 500 ms for each endpoint. These are baseline thresholds for the seeded test environment.

## Reproduce

The [catalog benchmark workflow](../.github/workflows/catalog-benchmark.yml) runs against a fresh database and puts the k6 results in the GitHub Actions job summary. To rerun locally, install Node.js 22, PostgreSQL 16 with its client tools, and [k6](https://grafana.com/docs/k6/latest/set-up/install-k6/). The commands below use a Bash shell and a local PostgreSQL instance.

1. Create a dedicated database named `sonlokma_loadtest`. Set `DATABASE_URL` in your shell to its local connection string.
2. From the repository root, install dependencies, apply migrations, and load the fixtures:

   ```sh
   (cd backend && npm ci && npx prisma generate && npx prisma migrate deploy)
   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f load-tests/seed-catalog.sql
   ```

3. Start the backend in that shell with local OTP enabled:

   ```sh
   export NODE_ENV=development
   export OTP_SECRET="$(openssl rand -hex 32)" JWT_SECRET="$(openssl rand -hex 32)"
   (cd backend && npm start)
   ```

4. Use the [OpenAPI reference](http://127.0.0.1:3000/docs) to call `POST /api/v1/auth/otp/send` with a test phone number such as `+12025550123`. Read the OTP from the local backend log. Send the same phone number and OTP to `POST /api/v1/auth/otp/verify`. For a new local test account, include `name` and `kvkkAccepted: true`.
5. In another Bash shell, enter the returned access token without echoing it, then run the scenario from the repository root:

   ```sh
   read -rs SONLOKMA_ACCESS_TOKEN
   export SONLOKMA_ACCESS_TOKEN
   k6 run load-tests/catalog.js
   unset SONLOKMA_ACCESS_TOKEN
   ```

The API origin defaults to `http://127.0.0.1:3000`. Set `SONLOKMA_BASE_URL` if your local backend uses another port. The scenario accepts only a loopback HTTP origin.

## Baseline results · 10 December 2026

[GitHub Actions run 48493985520](https://github.com/alitopraktug/sonlokma/actions/runs/48493985520) used an Ubuntu runner, Node.js 22, PostgreSQL 16, and k6 1.4.2. The benchmark and the separate clean Docker Compose startup check both passed.

| Metric | Result |
| --- | ---: |
| Virtual users and duration | 10 for 30 s |
| HTTP requests | 602 at 19.83 requests/s |
| HTTP request failure rate | 0/602 (0.00%) |
| Response checks passed | 600/600 (100.00%) |
| Neighborhood search p95 | 8.56 ms |
| Nearby package listing p95 | 10.52 ms |
| Overall p95 | 9.94 ms |

The request total includes one preflight call to each endpoint. The measured workload covers loopback reads with seeded data. Production measurements should use representative catalog data and network conditions.
