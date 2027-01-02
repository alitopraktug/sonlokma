# Play Store data inventory and account deletion verification

Technical draft for the Play Console data safety review (17 December 2026).
Source: merged main after #112 (`0c165b2`), Prisma schema, active Express routes,
mobile code and pending payment contract #49. This is not a final privacy policy,
legal retention decision, or attestation about a deployed build. Confirm the
exact release artifact, runtime configuration, processors and SDK behavior
with the company and mobile/deployment owners before answering the form.

## Data processed by the application

| Data | Where/purpose | Storage or transfer |
| --- | --- | --- |
| Phone number, verified flag, name, optional email, user UUID/role, acceptance timestamp | OTP, profile and account management | PostgreSQL User; profile API returns own fields. Phone and OTP will be delivered to the selected SMS processor once integrated. No real SMS adapter is enabled today. |
| Unverified contact phone (`contactPhone`) | User-provided number for order-related contact; separate from login identity | Nullable PostgreSQL User field; no uniqueness or SMS verification. Returned to the authenticated account only, not to businesses or payment providers by this change. No change to verified `phone`. |
| OTP challenge | Verification, cooldown and attempt limit | PostgreSQL stores keyed phone digest, challenge digest, timestamps, failures/lock; not the plain OTP. Development console mode is not production. Retention/cleanup of expired challenge rows needs a confirmed policy. |
| Authentication tokens | Sign-in and session rotation | Access token contains subject/role; refresh digest and expiry in PostgreSQL. Mobile tokens use secure storage. Credentials must not enter logs or Git. |
| Customer location and search filters | Nearby packages, map and neighborhood search | Geolocator coordinates (mobile serializes to five decimals for coordinate searches) or selected neighborhood ID sent to own API. Catalog queries use coordinates for distance, not a persistent customer-location column. Verify proxy/access logs, cache and actual precision; location is optional with fallback. |
| Business data | Application, listing and pickup | Business owner UUID, name, category, address, latitude/longitude, neighborhood, status in PostgreSQL; public catalog exposes approved business location/details. Application endpoints/contract pending #100/#101. |
| Orders, claims and donations | Fulfillment, stock, audit, impact | Order UUID/user UUID/package UUID/type, quantity, prices in kuruş, status, timestamps and idempotency key; suspended meal donation/claim order references and timestamps. Retained when an account is deactivated/anonymized. |
| Payment records | Reconciliation/refund | PaymentAttempt, PaymentItem and PaymentReversal store references, states, amounts, provider IDs and checkout-token digest. No card number/CVV column. iyzico sandbox adapter and hosted WebView exist; checkout/callback HTTP integration and buyer-data contract are not final. |
| Pickup QR | Verify handover, prevent replay and guessing | QrTicket token/short-code digests, order reference, expiration/use/revocation; verifier rate-limit window. Not plain QR secret stored. |
| Push notification token and event | Notify donor about a claimed meal | PushDevice token/user UUID and ClaimNotification queued metadata. When configured, Firebase Cloud Messaging receives token, notification text and event ID/type; real device delivery is not verified. Firebase SDK/installation identifiers and any other SDK collection need review for the final build. |
| Admin business decisions | Security and traceability | Actor UUID, business UUID, previous/next status and timestamp; append-only audit. |
| Operational logs, backups | Diagnostics, service operation and recovery | Runtime/proxy, providers and database backups depend on deployment. Confirm data captured, redaction, access and retention. Do not claim there is no logging or storage outside PostgreSQL. |

## External recipients / processors to confirm

- **SMS provider (not selected):** recipient phone and OTP text for authentication;
  contract, sender name, transmission and retention must be confirmed. Never log
  production OTPs or provider secrets.
- **iyzico (sandbox code, not live):** approved order/attempt IDs, amount/currency,
  title, server-sourced buyer, billing and shipping data. #49 is unresolved:
  exact address source and identity-number requirement must be confirmed with
  provider/company. Name, phone, email and/or IP may be required; do not claim
  these fields are all already sent. Card details would be entered on the
  hosted page, not persisted in the SonLokma Prisma schema; verify actual flow.
- **Google Firebase Cloud Messaging (conditional):** device registration token
  and claim notification payload. Confirm configuration, Firebase SDK data
  collection and contractual privacy role with the company.
- **OpenStreetMap tile service:** mobile requests HTTPS
  `tile.openstreetmap.org/{z}/{x}/{y}.png` with app user agent. Tile requests
  reveal viewed map area and network metadata (e.g. IP) to the tile host; no
  user ID or raw GPS payload in template. Confirm the actual host, cache/SDK
  behavior and provider policy. Review package image-CDN and privacy web links
  for external network metadata as well.
- **Hosting / PostgreSQL / backups:** deployment owner and company must identify
  actual operator, infrastructure, access, encryption, retention and deletion
  process. No live endpoint was tested.

Data Safety classifications depend on the actual release, e.g. identifiers,
personal info, location, purchase history, device IDs and financial information.
A processor's role and form exceptions are company decisions, not inferred
from the presence of an SDK. Draft reports #110/#111 are not active routes;
do not declare device fingerprint/risk monitoring as implemented.

## Account deletion: implemented and verified

Authenticated `DELETE /api/v1/users/me` returns 204 on success. In one
transaction it locks the active user row, removes refresh sessions and push
devices (dependent queued notifications cascade), sets deletedAt and nulls
phone/name/email/loginEmail/contactPhone, and resets the verified flag. Inactive accounts are rejected
by access-token and refresh checks; the mobile account deletion action calls
this route. The user row, UUID, role, timestamps, order/payment/QR/claim
history and business/admin references remain; this is pseudonymization/removal
of direct profile fields, **not** irreversible deletion of all associated data.

Current main backend workflow [50100831399](https://github.com/alitopraktug/sonlokma/actions/runs/50100831399):
Node 22, PostgreSQL migrations, lint, 87/87 tests passed, 0 skipped/failed.
It includes the HTTP delete, duplicate delete, PostgreSQL account-deletion
race with OTP/device registration, and refresh rejection tests. These prove
the test flows, not live deployment, provider deletion or backup deletion.

Before submitting the store form:
- Test actual deletion with a dedicated synthetic account on the release
  device and approved HTTPS environment: sign in, create profile, delete,
  verify old access/refresh and device registration fail, inspect DB only
  through authorized operator. Never delete the designated Play reviewer
  account or real customers as a test.
- Confirm which historical records are required, for how long, whether UUIDs
  can be further de-linked, handling of pending payments/pickups and business
  owner data, OTP-derived identifiers, third-party processing and backup
  expiration/deletion. Report these retention exceptions accurately.
- Confirm a usable external account-deletion request page/link and contact
  workflow with company approval. No claim that email handling or external
  provider deletion is already verified.
- Company must approve precise Data Safety answers and privacy policy based
  on the final AAB and production configuration.

References: Google Play Help, [account deletion requirements](https://support.google.com/googleplay/android-developer/answer/13327111),
[User Data policy](https://support.google.com/googleplay/android-developer/answer/10144311).
