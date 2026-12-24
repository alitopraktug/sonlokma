# Play review account

This is an optional, single-account sign-in path for Google Play review, not a replacement for production SMS.

- Create a company-approved **dedicated demo CUSTOMER** account with synthetic data in the approved test environment. Record the existing user ID and a company-controlled, dedicated phone number. Never use a real customer's phone or an admin/business account.
- On the deployment host, set `REVIEW_PHONE`, `REVIEW_OTP` (a randomly generated six-digit code) and `REVIEW_USER_ID` (the existing demo account UUID) via protected environment configuration. All three must be valid and `NODE_ENV=production`. No values are checked into Git, sent to logs or embedded in the app.
- The account must already be active, phone-verified and have role CUSTOMER. The exception never creates or elevates a user. Its ID and phone are checked under a user row lock. It uses the existing OTP endpoints, rate limits, three-minute challenge lifetime and single-use verification.
- Share only the approved demo number and OTP securely with the authorized Play Console manager for the app access instructions. Keep admin credentials, signing keys and server secrets separate. Confirm the test environment and test data/payment isolation before enabling access.
- Before submission, verify on a real device with the actual review configuration: send returns 204 without SMS, correct OTP signs in as the demo account, incorrect/replayed/expired OTP fails, and a different phone still follows normal SMS behavior. Ensure the reviewer can repeat the sign-in flow.
- To rotate or disable review access, change/remove the review environment variables and restart the application. Removing them disables review challenges; rotate the OTP before re-enabling. Revoke existing demo refresh sessions and invalidate/deactivate the demo account if the access itself must be revoked. Do not promote this account or use it for real orders, donations or personal data. Keep valid authorized reviewer access available when required by Play review.

Deployment owner must supply the three variables to the backend container. An absent real SMS provider still causes ordinary OTP requests to return 503. No application is deployed or account provisioned by this change.
