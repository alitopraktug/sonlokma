# Demo email OTP

The phone/SMS endpoints remain available. Demo email OTP uses the same
`POST /api/v1/auth/otp/send` and `POST /api/v1/auth/otp/verify` endpoints.
Send exactly one of `phone` or `email`. For email, send the six-digit code to
verify; new users also supply their name, role (CUSTOMER/BUSINESS) and KVKK consent.
Use the returned access/refresh tokens normally. An existing account retains its role.

Demo config (private environment only):

- `APP_ENV=demo`, `EMAIL_OTP_PROVIDER=smtp`
- `SMTP_HOST`, `SMTP_PORT` (465 with implicit TLS or 587 with STARTTLS)
- `SMTP_USER`, `SMTP_PASSWORD`, `SMTP_FROM` (approved mailbox)
- `EMAIL_OTP_TIMEOUT_MS` (defaults to 5000, allowed range 100–30000)

TLS certificate verification is mandatory. Missing or invalid config returns 503.
The provider does not log the email address or OTP. Local development
(`NODE_ENV=development` and `EMAIL_OTP_PROVIDER=console`) may print the code,
not the email address. Leave APP_ENV/EMAIL_OTP_PROVIDER unset in the live deployment.
No real SMTP or SMS credentials belong in Git or issue comments.

Normalized `loginEmail` is independent of the editable profile email.
An email identity never fabricates a verified phone; the mobile model must allow
`phone: null` and use the returned loginEmail for an email OTP session.
The existing three-minute expiry, 60-second cooldown and five-attempt limit apply.
Checkout and QR direct identity guards are tracked with Yusuf (#129, #131).
The real SMTP inbox, provider delivery and email → checkout → QR device flows
must still be verified in the demo environment.
