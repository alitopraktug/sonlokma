# Demo fixtures (not production)

Use a **dedicated PostgreSQL database named `sonlokma_demo`**, never a copy of production/user data.
Use an isolated demo API URL and credentials. Apply all approved migrations first (`npx prisma migrate deploy`).
In the backend's private environment, set:

- `APP_ENV=demo`
- `DEMO_SEED_CONFIRM=sonlokma_demo`
- `DATABASE_URL` pointing to the dedicated database
- `DEMO_CUSTOMER_EMAIL`, `DEMO_BUSINESS_EMAIL`, `DEMO_ADMIN_EMAIL` to three distinct, team-controlled test inboxes

Run `npm run seed:demo` from `backend/`. Clear the confirmation variable after use.
The command verifies the server's actual database name before writing and runs atomically.
Fixture accounts are pre-provisioned by the demo operator; real SMTP OTP is still required for login.
Do not use someone else's mailbox, real users/companies or SMS review credentials.
Do not share inbox addresses or OTPs in a repository, group chat or logs.

The command makes three fictitious neighborhoods, approved businesses, today's packages
and one synthetic prepaid suspended meal per business. No payment provider is contacted.
The donor is an anonymized synthetic account and never signs in.
The interactive BUSINESS account owns the bakery only, so it can create and manage packages.
The market and cafe each have a distinct non-login synthetic owner and remain discoverable;
use the bakery for business-side demo flows (including QR). Reruns repair only the known old
fixture owner assignment and preserve packages, claims and stock.
Dates use Istanbul's current day; new packages are available until midnight
(at least one hour when seeded close to midnight). Same-day reruns preserve existing stock,
claims and edits; a new day creates new daily packages, and historical donated rights remain.
The seed refuses account reassignments or promotions. If you need to reset, recreate only
the isolated demo database after confirming nobody needs its demo transactions.
Real payment, QR and SMTP end-to-end tests are separate.
