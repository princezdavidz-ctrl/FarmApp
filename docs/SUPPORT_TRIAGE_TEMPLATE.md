# Agricore support triage template

Use this template when recording a support request. Collect only the information needed to investigate the issue. Never request passwords, OTP codes, payment PINs, API keys, or full payment-card details.

## Report

- **Reference ID:**
- **Date and time (include timezone):**
- **Application:** Main Farmer / Buyer / Supplier / Veterinary / Driver / CRM
- **App version or web browser:**
- **Device and operating system:**
- **Issue category:** Sign-in / OTP / Farm data / Orders / Delivery / Payments / Notifications / Other
- **Short description:**

## Reproduction

1. What was the user trying to do?
2. What screen or workflow were they using?
3. What happened?
4. What did they expect to happen?
5. Can the issue be reproduced consistently?

## Evidence

- **Exact error message (remove personal data):**
- **Approximate occurrence time:**
- **Screenshot or screen recording attached:** Yes / No
- **Request or correlation ID, if shown:**
- **Network type:** Wi-Fi / Mobile data / Other
- **Was the user offline or reconnecting?** Yes / No / Unknown

Do not attach secrets, identity documents, private farm records, or unredacted payment details to a general support ticket.

## Impact and priority

- **Users affected:** One / Several / Many / Unknown
- **Business impact:**
- **Workaround available:** Yes / No
- **Suggested severity:**
  - **P0 — Critical:** Suspected data exposure, security compromise, or widespread service outage. Escalate immediately.
  - **P1 — High:** Core workflow blocked for multiple users, or payment/data integrity at risk.
  - **P2 — Normal:** Individual user blocked with a workaround, or a non-critical workflow is degraded.
  - **P3 — Low:** Cosmetic issue, wording, layout, or general improvement.

Severity is a triage aid, not an automatic SLA or a promise of resolution time.

## Internal investigation

- **Assigned owner:**
- **Related service or module:**
- **Relevant logs checked:**
- **Reproduction result:**
- **Root cause (when confirmed):**
- **Resolution or workaround:**
- **Follow-up action / issue link:**
- **Reporter updated:** Yes / No
- **Closed by and date:**

## Safe handling checklist

- [ ] No password, OTP, PIN, API key, or secret requested or stored.
- [ ] Personal and farm information redacted from evidence where not needed.
- [ ] Payment issues checked using safe transaction references, not PINs or credentials.
- [ ] Security and suspected data-loss issues escalated immediately.
- [ ] User given a clear next update or resolution summary.
