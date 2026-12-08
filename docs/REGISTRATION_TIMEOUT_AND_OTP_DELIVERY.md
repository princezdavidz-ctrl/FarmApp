# Farmer registration timeout and OTP delivery

## Changes in the registration recovery branch

- The Farmer app registration request allows up to 60 seconds for connection, upload and response. This accommodates a sleeping Render Free web service and the synchronous OTP-delivery step.
- A timeout now gives the user a clear recovery instruction.
- A retry using the same account password and the same farm identity reuses the already-created farm and requests a fresh OTP. It does not create a second farm or corporate organization.
- A retry with a different farm identity is rejected, preserving the one-farm-per-owner rule.

## Current Render mail configuration finding

A read-only audit of the Render API service environment variable names found no `MAIL_*` variables. Laravel's `config/mail.php` defaults `MAIL_MAILER` to `log`. With that default, OTP messages are written to application logs rather than delivered to the user's inbox.

The application has a Resend mailer entry in `config/mail.php` and a `RESEND_API_KEY` entry in `config/services.php`, but the backend Composer lockfile does not include the Resend PHP transport package. Do not switch `MAIL_MAILER=resend` on the live service until the transport dependency is installed and locked, or an HTTPS-based Resend sender is implemented.

## Required before production OTP can be considered operational

1. Verify an Agricore-owned sending domain with the email provider.
2. Choose and implement a supported HTTPS mail transport for the Render Free service; outbound SMTP is not a suitable assumption for this environment.
3. Configure the provider API key as a secret environment variable and use a sender address on the verified domain.
4. Configure a non-log mailer for production and a finite delivery timeout.
5. Verify registration OTP, login OTP, resend OTP and password-reset email delivery using controlled test accounts.
6. Confirm that delivery failures are visible to the user without exposing OTPs, credentials or provider secrets in API responses or logs.

No Render environment variables, DNS records, provider settings, deployments or production data were changed as part of this work.
