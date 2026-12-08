# Farmer registration timeout and OTP delivery

## Changes in the registration recovery branch

- The Farmer app registration request allows up to 60 seconds for connection, upload and response. This accommodates a sleeping Render Free web service and the synchronous OTP-delivery step.
- A timeout now gives the user a clear recovery instruction.
- A retry using the same account password and the same farm identity reuses the already-created farm and requests a fresh OTP. It does not create a second farm or corporate organization.
- A retry with a different farm identity is rejected, preserving the one-farm-per-owner rule.
- Production registration, login and resend-OTP notifications use a dedicated HTTPS Resend channel. It has a 3-second connection timeout and a 10-second overall request timeout. It does not depend on outbound SMTP or an optional Composer mailer package.
- Production password-reset notifications also use HTTPS Resend delivery, with the same bounded timeouts. The reset URL must be configured as an HTTPS frontend URL; the link includes the short-lived reset token and account email.
- Non-production environments retain Laravel's mail notification channel so existing local and automated test mail fakes remain usable.

## Current Render configuration finding

A read-only audit of the Render API service environment variable names found no `MAIL_*` or `RESEND_API_KEY` variables. Laravel's default `config/mail.php` mailer is `log`, which writes mail-channel messages to application logs rather than delivering them.

The production OTP path now bypasses that default mailer and calls Resend over HTTPS using the existing `RESEND_API_KEY` mapping in `config/services.php`. It requires a verified sender address in `MAIL_FROM_ADDRESS`. If the API key or sender address is absent, OTP delivery fails explicitly instead of returning a misleading successful registration response.

Password-reset messages still use Laravel's configured mailer. With the current default `MAIL_MAILER=log`, password-reset emails are not delivered. A separate production mail transport is still required for password recovery.

## Required before production OTP can be considered operational

1. Verify an Agricore-owned sending domain with Resend.
2. Add `RESEND_API_KEY` as a secret environment variable on the Render API service.
3. Set `MAIL_FROM_ADDRESS` to an address on the verified domain and `MAIL_FROM_NAME` to `Agricore`.
4. Verify registration OTP, login OTP and resend OTP delivery using controlled test accounts.
5. Configure a supported HTTPS mail transport for password-reset messages; do not assume outbound SMTP is available on Render Free.
6. Confirm delivery failures are visible to the user without exposing OTPs, credentials or provider secrets in API responses or logs.

No Render environment variables, DNS records, provider settings, deployments or production data were changed as part of this work.
