# Play review account

This is an optional, single-account sign-in path for Google Play review, not a replacement for production SMS.

- Create a company-approved **dedicated demo CUSTOMER** account with synthetic data in the approved test environment. Record the existing user ID and a company-controlled, dedicated phone number or email address. Never use a real customer's identity or an admin/business account.
- On the deployment host, set exactly one of `REVIEW_PHONE` or `REVIEW_EMAIL`, plus `REVIEW_OTP` (a randomly generated six-digit code) and `REVIEW_USER_ID` (the existing demo account UUID) via protected environment configuration. The three selected values must be valid and `NODE_ENV=production`. No values are checked into Git, sent to logs or embedded in the app.
- The account must already be active and have role CUSTOMER. For email review, the configured email must match the immutable loginEmail (not the editable contact email). Email-only accounts are accepted solely with APP_ENV=demo; outside demo a verified phone is still required. Phone review always requires a verified phone. The exception never creates or elevates a user. Its ID and login identity are checked under a user row lock. It uses the existing OTP endpoints, rate limits, three-minute challenge lifetime and single-use verification.
- Share only the approved demo login identity and OTP securely with the authorized Play Console manager for the app access instructions. Keep admin credentials, signing keys and server secrets separate. Confirm the test environment and test data/payment isolation before enabling access.
- Before submission, verify on a real device with the actual review configuration: send returns 204 without SMS or email delivery, correct OTP signs in as the demo account, incorrect/replayed/expired OTP fails, and a different identity still follows its normal provider behavior. Ensure the reviewer can repeat the sign-in flow.
- To rotate or disable review access, change/remove the review environment variables and restart the application. Removing them disables review challenges; rotate the OTP before re-enabling. Revoke existing demo refresh sessions and invalidate/deactivate the demo account if the access itself must be revoked. Do not promote this account or use it for real orders, donations or personal data. Keep valid authorized reviewer access available when required by Play review.

Deployment owner must supply the three variables to the backend container. An absent real SMS provider still causes ordinary phone OTP requests to return 503. No application is deployed or account provisioned by this change.

## Provision the dedicated email reviewer (isolated demo only)

After migrations, the deployment owner can run the one-off command inside the demo backend container using the same Compose files and project name used for deployment. Replace the normal demo customer's address with the actual configured value. Do not reuse it as the review address.

```sh
docker compose -f docker-compose.yml -f docker-compose.staging.yml -f docker-compose.demo.yml exec -e REVIEW_PROVISION_CONFIRM=sonlokma_demo -e REVIEW_EMAIL=play-review@truncgil.com -e DEMO_CUSTOMER_EMAIL=demo.musteri@truncgil.com backend node src/demo/review-account-cli.js
```

The command requires APP_ENV=demo, a database named sonlokma_demo, explicit confirmation and two distinct valid addresses. It creates only a synthetic CUSTOMER with an immutable loginEmail and deterministic UUID; repeated runs do not change the account. An existing account bound to a different identity or role is rejected, not reassigned. A conflict on the login email with a different UUID also fails. Only the UUID is printed on success. No OTP is created or revealed. The runtime image includes Node but not npm; run the Node command directly.

Use the returned REVIEW_USER_ID, the approved REVIEW_EMAIL and a privately generated six-digit REVIEW_OTP in the protected backend environment; leave REVIEW_PHONE empty. Keep NODE_ENV=production and APP_ENV=demo on this isolated review deployment. Add the existing docker-compose.review.yml overlay when recreating the backend container with these three values, then verify the device login before saving Play Console access instructions. This command intentionally does not support email-only review accounts on a live customer database.
