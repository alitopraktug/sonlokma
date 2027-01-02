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

The command creates the five fictitious businesses in `src/demo/demo-catalog.js`, their packages for today,
prepaid suspended meals and three completed past orders for the demo customer. Street names are invented and
prices follow December 2026 Istanbul menu and shelf prices. No payment provider is contacted.
The donor is an anonymized synthetic account and never signs in.
The interactive BUSINESS account owns the bakery only, so it can create and manage packages.
Every other business has a distinct non-login synthetic owner and remains discoverable;
use the bakery for business-side demo flows (including QR). Reruns repair only the known old
fixture owner assignment and the old placeholder names, and preserve packages, claims and stock.
Dates use Istanbul's current day. Bakery packages can be collected immediately and until midnight; the other
businesses use evening hours. A window always stays open for at least one hour after seeding. Same-day reruns preserve existing stock,
claims and edits; a new day creates new daily packages. A package written the same day by the first
seed version stays as that shop's first package with its stock, price and orders, and historical donated rights remain.
The seed refuses account reassignments or promotions. If you need to reset, recreate only
the isolated demo database after confirming nobody needs its demo transactions.
Real payment, QR and SMTP end-to-end tests are separate.

## Package photos

Photos are 4:3 JPG files in `landing/demo/`, named `<business key>-<package key>.jpg` (for example
`bakery-simit.jpg`). They are illustrations of fictitious packages, not photos of a real business.
After the photos are published, set `DEMO_IMAGE_BASE_URL` (for example
`https://sonlokma.truncgil.com/demo/`) before seeding. Photos are marked as representative in the app.
Packages that already exist for the day keep their previous photo.
