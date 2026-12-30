# SonLokma admin

Serve this directory on the same HTTPS origin as /api/v1, with JavaScript MIME types for .js and .mjs.
The API requires a pre-existing ADMIN account and an OTP channel enabled by the backend. Use the verified login email in an email-enabled environment or the verified SMS number. A contact phone does not identify an account.
No registration, role selection or privilege assignment is performed here.

The access token stays in memory for up to ten minutes. Sign-out clears this tab only.
Refresh tokens are discarded. Expiry or loss of authorization requires OTP sign-in again.
Use the first page refresh after a failed decision. Decisions are never retried automatically.

Run offline client checks with node --test admin/session.test.mjs.
Real SMS and staging verification are separate launch gates.
Donation reporting and abuse monitoring are disabled pending contract approval.
