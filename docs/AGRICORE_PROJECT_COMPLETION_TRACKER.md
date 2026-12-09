# Agricore project completion tracker

Last updated: 2026-12-09

## Working rules
- Implement in feature branches; do not merge until the final phase.
- Commit each completed implementation task and update this tracker.
- Formal automated testing, branch synchronization, conflict resolution, and merging are reserved for the final phase.
- Do not describe code as runtime-verified until tests have run.
- Do not deploy, run production migrations, or change production configuration without explicit approval.
- A task is marked **implemented and committed** when its code and documentation are committed. QA status remains separate.

## Project scope
1. Farmer application
2. Buyer marketplace application
3. Supplier application
4. Veterinary application
5. Driver application
6. Agricore CRM
7. Agricore Local Grocery application (new, geographically restricted)
8. Shared backend, infrastructure, security, and cross-application integrations

## Completed implementation milestones

### Supplier fulfilment foundation
Branch: `feature/agricore-supplier-order-delivery`
- [x] Buyer supplier-product purchase requests and order history.
- [x] Supplier incoming buyer-order queue.
- [x] Supplier accept/reject workflow.
- [x] Transactional stock reservation on supplier acceptance.
- [x] Transactional stock restoration when an accepted order is cancelled before payment and delivery constraints allow it.
- [x] Price/quantity snapshots for supplier orders.
- [x] Link accepted supplier orders to the existing Driver transport workflow.
- [x] Buyer delivery status, driver contact, and delivery confirmation visibility.
- [x] Buyer notifications for supplier and delivery status changes.
- [x] Explicit supplier preparation state (`preparing`).
- [x] Explicit ready-for-pickup state (`ready_for_pickup`).
- [x] New Driver dispatch requires order to be ready for pickup.
- [x] Supplier UI for preparation, packing, dispatch handoff and delivery closure.
Status: implementation committed on its feature branch; not tested, merged, or deployed.

### Buyer checkout and M-Pesa payment integration
Branch: `feature/agricore-driver-earnings-payouts`
- [x] Dedicated buyer-order payment records, separate from subscription payments.
- [x] M-Pesa STK checkout for accepted KES supplier orders.
- [x] Kenyan mobile number normalization and validation.
- [x] Order-level row locking to prevent concurrent duplicate checkout attempts.
- [x] Existing pending/initiated attempts returned rather than starting another charge.
- [x] Ambiguous gateway outcomes remain pending and warn the buyer not to retry blindly.
- [x] Callback token and Safaricom STK query verification.
- [x] Callback amount and receipt validation.
- [x] Buyer order history displays latest payment state and receipt.
- [x] Buyer can manually refresh pending payment status.
- [x] Buyer receives in-app notifications for verified payment success and callback-confirmed failure.
- [x] Duplicate failure callbacks do not create repeated failure notifications.
- [x] Supplier cancellation is blocked after verified payment until a refund process exists.
- [x] Supplier sees payment state and refund restriction in the order workspace.
- [x] Driver dispatch requires both verified payment and `ready_for_pickup`.
- [x] Buyer UI shows preparing and ready-for-pickup states.
Status: implementation committed on its feature branch; not tested, merged, or deployed.

### Supplier stock visibility
- [x] Low-stock and out-of-stock indicators.
- [x] Dashboard and product-list warnings.
- [x] Supplier stock guidance documentation.
Status: implementation committed on its feature branch; not tested, merged, or deployed.

## Remaining implementation roadmap
Estimates are remaining focused engineering effort, not calendar guarantees. Existing committed code is accounted for; avoid rebuilding it.

| Workstream | Remaining estimate | Status |
|---|---:|---|
| Buyer–Supplier–Driver integration edge cases | 1–2 working days | Partially complete |
| Veterinary application | 0.25–0.75 working day | Implemented; durable storage configuration and final QA remain |
| Farmer application | 2–4 working days | Partially implemented; reporting, dashboard metrics and registration recovery improved |
| Agricore CRM | 2.5–4.5 working days | Partially implemented |
| Cross-application integration and notifications | 4–6 working days | Pending |
| Local Grocery application | 10–15 working days | New |
| Infrastructure and deployment readiness | 4–6 working days | Partially implemented |
| Final testing, branch synchronization, conflict resolution and merging | 5–10 working days | Reserved for final phase |

Planning allowance after accounting for shared components and overlap:
- Remaining implementation: approximately **18.25–33 working days** (about 4–7 working weeks).
- Final QA, branch synchronization, merging, and deployment preparation: approximately **5–10 additional working days**.
- Overall remaining target: approximately **23.25–43 working days** (about 5–9 working weeks).

Recalculate this estimate after each committed task. Deduct only the effort genuinely eliminated by the completed task; do not deduct deferred QA work.

## Buyer–Supplier–Driver remaining work
- [ ] Final stock concurrency and reservation edge-case review during QA.
- [ ] Add safe refund workflow, including approval, external refund reference and audit trail; no automatic refund or money transfer is currently implemented.
- [ ] Handle failed/cancelled deliveries and post-payment exception resolution.
- [ ] Verify complete Buyer → Supplier → Driver → Buyer journey during final QA.
- [ ] Integrate branches and reconcile overlapping controller, route, model and migration changes in final phase.

## Local Grocery application — new scope
The Grocery application is a separate customer/store experience using shared Agricore identity, backend capabilities, payments, notifications, and CRM administration where practical.

### Customer application
- [ ] Account registration and sign-in.
- [ ] Delivery address and map pin.
- [ ] Browse eligible nearby stores.
- [ ] Product catalogue, search, categories, and stock visibility.
- [ ] Cart and checkout.
- [ ] Delivery or store collection.
- [ ] Payment status, order history, tracking, and notifications.
- [ ] Cancellation, substitution, and refund request flows.

### Store dashboard
- [ ] Store onboarding, verification, and profile.
- [ ] Store coordinates and service-area configuration.
- [ ] Opening hours and temporary closure.
- [ ] Product catalogue, pricing, images, and inventory.
- [ ] Accept/reject and prepare orders.
- [ ] Out-of-stock substitution workflow.
- [ ] Sales, stock, and order reporting.
- [ ] Staff access and permissions.

### Geographic eligibility engine
- [ ] Store point coordinates.
- [ ] Configurable delivery radius and/or service polygon.
- [ ] Customer coordinate validation at browse and checkout.
- [ ] Server-side eligibility enforcement (not just a client-side map check).
- [ ] Delivery fee and minimum-order rules by service area.
- [ ] Prevent checkout when the address is outside the selected store's coverage.
- [ ] Prevent orders when a store is closed or cannot fulfil the basket.
- [ ] Record delivery address and service-area decision on the order for auditability.
Initial launch area and store operating model remain to be confirmed. Keep geographic areas configurable so the system can start with one locality and expand without redesign.

### Delivery and CRM
- [ ] Integrate grocery delivery with the existing Driver workflow where the data model permits.
- [ ] Store/driver handoff, proof of delivery, and failed-delivery handling.
- [ ] CRM store approvals and account controls.
- [ ] CRM service-area management and order monitoring.
- [ ] Commission, fee, refund, and performance reporting.

## Veterinary implementation milestone — 2026-12-09

Branch: `feature/agricore-driver-earnings-payouts`

- [x] Dedicated veterinary appointment table and model, separate from urgent farm-care requests.
- [x] Authenticated provider directory filtered by county and specialization, restricted to approved providers with active subscriptions.
- [x] Farm appointment booking with membership authorization, future date validation and 90-day booking horizon.
- [x] Database locking and one-hour conflict prevention for provider appointment slots.
- [x] Farm appointment history endpoint and requester cancellation before appointment start.
- [x] Veterinarian appointment queue and controlled confirm/decline/complete transitions.
- [x] Clinical completion requires consultation notes and diagnosis; treatment and follow-up are optional.
- [x] Veterinary app API integration, appointment tab, booking actions and clinical completion form.
- [x] Veterinarian service catalogue with KES pricing, active visibility and configurable appointment duration.
- [x] Seven-day weekly working-hours configuration.
- [x] Date-specific closure/holiday exceptions with optional reason.
- [x] Available-slot API that considers working hours, service duration and existing bookings.
- [x] Booking-time server revalidation, overlap protection and immutable service price/term snapshots.
- [x] Veterinary app Services & hours workspace.
- [x] Documentation and deferred final QA checklist.

Status: implementation committed; not tested, merged or deployed. Farmer-side discovery, booking, appointment history and cancellation are implemented. Completed visits create linked longitudinal animal health entries when the registered animal name/tag matches a record on the same farm. Appointment reminders are now scheduled for both farmers and veterinarians. Medical attachments and consultation billing are implemented; durable production attachment storage and final QA remain. CRM provider and appointment reporting is implemented.

### Veterinary consultation payments and refunds — implementation milestone

Branch: `feature/agricore-driver-earnings-payouts`

- [x] Dedicated appointment payment ledger, separate from veterinarian subscription payments.
- [x] Appointment-locked KES M-Pesa checkout with duplicate pending-attempt protection.
- [x] Safaricom callback verification, amount/receipt validation and payment settlement.
- [x] Immutable invoice number and structured invoice details for verified payments.
- [x] Farmer payment initiation, payment status, invoice view and refund request controls.
- [x] Veterinarian refund approval/rejection with mandatory review note.
- [x] Central CRM Finance payment ledger, filters, refund totals and external refund settlement recording.
- [x] Payment and refund audit-event history.
- [ ] Final QA of M-Pesa callback retries, amount rounding, idempotency, permissions, invoice accuracy and refund state transitions.
- [ ] M-Pesa B2C refund transfer integration remains outside this release; Finance records the external settlement reference after a manual transfer.

Status: implementation committed to the feature branch; not tested, merged or deployed. Subscription billing and consultation billing remain separate.

### Veterinary medical attachments — implementation milestone

Branch: `feature/agricore-driver-earnings-payouts`

- [x] Private attachment and audit tables with farm, appointment, uploader and optional health-record relationships.
- [x] PDF, JPEG, PNG and WebP uploads with a 10 MB limit, MIME verification, generated storage names and SHA-256 checksum.
- [x] Authenticated appointment-scoped listing, inline preview and download endpoints.
- [x] Farm membership and health-permission checks; assigned approved veterinarian access.
- [x] Appointment attachments are linked to the animal health record when a completed visit matches a registered animal.
- [x] Audit events for upload, preview, download and deletion.
- [x] Veterinarian app upload, image preview, PDF saving and activity history.
- [x] Farmer health record metadata display for linked consultation documents.
- [ ] Configure durable private storage for Render production (persistent disk or private S3-compatible bucket).
- [ ] Final QA of upload security, tenant isolation, storage failures, audit history and mobile behavior.

Status: implementation committed to the feature branch; not tested, merged or deployed. Local private storage is development-only on an ephemeral Render filesystem.

### Farmer financial reports accuracy and access control — implementation milestone

Branch: `feature/agricore-driver-earnings-payouts`

- [x] Farm financial report revenue now uses recorded farm income transactions rather than paid subscription payments.
- [x] Farm financial report expenses now use recorded farm expense transactions rather than a hard-coded zero.
- [x] Financial report queries respect the farmer's selected currency and do not combine amounts across currencies.
- [x] Metrics endpoint now applies the same farm report permission check as individual animal reports.
- [x] Metrics endpoint validates date range and currency inputs.
- [x] Mortality metric now counts animals marked deceased during the selected reporting period.
- [ ] Final QA of report permissions, date boundaries, currency filtering and metric calculations.

Status: implementation committed; no tests, merge or deployment performed.

## Other remaining applications and platform work

### Veterinary
- [x] Farmer-side provider directory filtered by county and specialization.
- [x] Service catalogue and KES price/duration cards in Farmer health workspace.
- [x] Date selection with live available-slot lookup and server-side booking submission.
- [x] Farm appointment history, status visibility and cancellation for eligible future bookings.
- [x] Completed veterinary consultations create idempotently linked animal treatment records when the registered animal name/tag matches a record in the same farm.
- [x] Animal-specific health-history filtering through the existing health-record API.
- [x] In-app appointment reminders to farm requesters and assigned veterinarians at approximately 24 hours and 2 hours before the appointment.
- [x] Dedicated veterinarian reminder inbox endpoints and Alerts tab; Farmer reminders deep-link to Health Management.
- [x] Central CRM veterinary reporting: provider approvals, subscriptions, services/pricing, appointment status and completion metrics, county/search/date filters and paginated activity.
- [x] CRM documentation and deferred final QA checklist in `docs/VETERINARY_CRM_REPORTING.md`.
- [ ] CRM veterinary reporting final QA.
- [ ] Medical attachment upload/storage and document preview.
- [ ] Appointment payments/refunds.

### Farmer
- [x] Financial reporting uses recorded farm income and expense transactions rather than subscription payments or hard-coded zero expenses.
- [x] Financial reports filter by the farmer's selected currency, without combining amounts across currencies.
- [x] Farm report metrics enforce report permissions and validate date/currency filters.
- [x] Mortality reporting counts animals marked deceased within the selected period.
- [x] Farm dashboard overview now returns due-task and weekly-sales counts and respects farm-member module permissions.
- [x] Registration retry recovery, duplicate-farm prevention and bounded client timeout.
- [x] Production OTP/password-reset HTTPS Resend delivery code and environment-variable documentation.
- [ ] Configure Resend API key, verified sender domain/address and HTTPS password-reset frontend URL in Render after domain confirmation.
- [ ] Account verification and access restriction integration.
- [ ] Farm dashboard and management completion.
- [ ] Subscription, billing and renewal workflows.
- [ ] Farm reports and analytics.
- [ ] AI assistant integration.

### CRM
- [ ] Complete and consolidate farm verification and account controls.
- [ ] Subscription and billing administration.
- [ ] Payment reconciliation and callback monitoring.
- [ ] Driver earnings and payout administration.
- [ ] Customer support workflow.
- [x] Central veterinary operational reporting workspace and read-only reporting endpoint.
- [ ] Business analytics, permissions and audit review.

### Shared integration and infrastructure
- [ ] Shared identity and permission consistency across apps.
- [ ] Unified notifications and API error handling.
- [ ] Cross-app order, stock, delivery and payment synchronization.
- [ ] Render API and CRM readiness review.
- [ ] Neon migration and backup/rollback preparation.
- [ ] Email/OTP sender configuration and scheduled-job host configuration.
- [ ] Storage, secrets and security review.
- [ ] M-Pesa production readiness, with live credentials and callback configuration only after approval.

## Final phase — do not start until implementation is complete
- [ ] Synchronize feature branches with the final base branch.
- [ ] Resolve conflicts and review combined migrations.
- [ ] Backend feature and integration tests.
- [ ] Flutter build/analyzer/tests for each mobile app.
- [ ] CRM build and integration checks.
- [ ] Buyer → Supplier → Driver delivery scenarios.
- [ ] Grocery geographic boundary, checkout, stock, payment, and refund scenarios.
- [ ] Authorization, privacy, tenant isolation, and security checks.
- [ ] Resolve all critical/high-severity findings.
- [ ] Merge approved branches.
- [ ] Prepare deployment, backup, rollback, and post-deployment verification.
- [ ] Deploy only after explicit authorization.

## Update log — 2026-12-09
- Integrated Farmer registration recovery into the main implementation branch: retries with matching credentials/farm identity reuse the existing farm and organization, conflicting registration details are rejected, and restricted/suspended farms reject new staff joins. Added 60-second registration timeouts, retry guidance, production HTTPS Resend OTP/password-reset channels and sender configuration documentation. Render credentials/domain remain unconfigured; final QA deferred.

- Completed Farmer reporting and dashboard data corrections: farm income/expense metrics, selected-currency filtering, report authorization, period-scoped mortality, permission-aware overview metrics, due tasks and weekly sales. Reduced remaining Farmer estimate by approximately half a working day; final QA remains deferred.

- Corrected Farmer financial reporting to use farm income/expense transactions in the selected currency, enforce report permissions and apply period-scoped mortality calculations. Final QA remains deferred.

- Implemented veterinary consultation billing: separate payment ledger, appointment-locked M-Pesa checkout, verified callback settlement, invoice records, Farmer payment/invoice/refund actions, Veterinarian refund review, and CRM Finance refund settlement with external reference and audit events. No automatic B2C refund transfer; final QA remains deferred.

- Implemented private veterinary consultation attachments: MIME/size validation, private storage disk selection, authenticated preview/download, appointment and health-record linking, upload/preview/download/delete audit history, Veterinarian app upload/image preview/PDF saving and Farmer medical-record metadata. Production durable storage configuration and final QA remain outstanding.

- Added Farmer-side veterinarian discovery, county/specialization filters, service/price display, available-slot selection, appointment booking/history/cancellation; retained the existing urgent veterinary-request workflow.
- Linked completed veterinarian appointments to the existing animal health-record system using farm-scoped exact animal name/tag matching and a unique appointment reference to prevent duplicate records; added animal-specific history filtering.
- Added 24-hour and 2-hour in-app appointment reminders for both farmer and veterinarian, recipient-specific deduplication, authenticated veterinarian inbox endpoints and a dedicated Vet app Alerts tab. Farmer reminder taps open Health Management.
- Added global-admin-only CRM Veterinary Reporting: provider approval and subscription metrics, service catalogue/pricing, appointment performance, searchable/filterable paginated appointment activity and county filters. Clinical notes and diagnosis are excluded from this operational report.
- Added veterinarian service catalogue, KES prices, service durations, weekly working hours, date exceptions and available-slot calculation; booking now revalidates availability and snapshots the selected service terms.
- Reduced the CRM workstream estimate by approximately half a working day after implementing veterinary reporting. Remaining implementation is approximately 20–35 working days, plus 5–10 working days for final QA/branch synchronization/merge/deployment preparation.
- Added veterinarian directory, farm appointment booking, provider-side appointment management and structured consultation record capture.
- Reduced the veterinary workstream estimate by approximately one working day; remaining overall implementation allowance is approximately 4.3–7.3 weeks, plus 1–2 weeks for final QA/merge/deployment preparation.
- Recorded Supplier order preparation and ready-for-pickup workflow on `feature/agricore-supplier-order-delivery`.
- Recorded M-Pesa buyer checkout, payment callback verification, Buyer payment status refresh/notifications, supplier refund guardrails, and paid + ready-for-pickup Driver dispatch on `feature/agricore-driver-earnings-payouts`.
- Completed and committed the Buyer payment-to-delivery handoff: payment success/failure notifications, buyer status refresh, supplier preparation/packing states, and server-enforced paid + ready-for-pickup dispatch eligibility.
- Reduced the Buyer–Supplier–Driver integration edge-case allowance by approximately one working day. Remaining implementation estimate is approximately 4.5–7.5 weeks, plus 1–2 weeks for final QA/merge/deployment preparation.
- Formal tests, branch synchronization, merging and deployment remain deferred.
