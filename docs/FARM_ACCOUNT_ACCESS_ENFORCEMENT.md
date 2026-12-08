# Farm account access enforcement

This work extends the audited farm verification and account-status controls on `feature/agricore-farm-verification-controls`.

## Enforcement behavior

- `active`: farm-scoped API access continues normally.
- `restricted`: safe read methods remain available. Farm data mutations are denied with HTTP 403 and code `farm_restricted`. Support conversation routes and subscription/payment recovery routes remain available.
- `suspended`: farm-scoped API operations are denied with HTTP 403 and code `farm_suspended`. Support conversation and support-presence routes remain available so the farm can contact Agricore.
- Global CRM administrator farm-control endpoints are not blocked by the farm's status, so an authorized administrator can review the audit history and restore access.

The access middleware is attached to the authenticated API route group and activates when a farm route parameter is present. Existing controller-level membership/ownership authorization remains responsible for deciding whether the caller belongs to that farm.

## Farmer app behavior

The authenticated farm resource now includes verification status, account status and the account-status reason. The Farmer domain model persists these values, and the dashboard displays a visible notice when the selected farm is restricted or suspended. The suspended state suppresses the overview data request.

## Final QA items (deferred)

- Verify active farm requests are unchanged.
- Verify suspended farms receive 403 on overview, animal, crop, inventory, finance, report and write endpoints.
- Verify suspended farms can still open support, send a support message and mark support messages read.
- Verify restricted farms can read farm data but cannot create, update or delete operational records.
- Verify restricted farms can use the allowed subscription/payment recovery endpoints and support routes.
- Verify a different active farm belonging to the same user remains usable.
- Verify global CRM administrators can still inspect and restore suspended/restricted farms.
- Verify account status and reason survive login, refresh, session persistence and farm selection.
- Run the existing CRM authorization/audit tests and add focused middleware and Farmer model/widget tests.

No production migration, environment change or deployment has been performed.


## Farm-member permission enforcement follow-up

- Farm dashboard reads now require the explicit `viewDashboard` permission for non-owner farm members; the established CRM staff access path remains available.
- Farm settings updates require `manageSettings` for delegated members. Farm owners and CRM administrators retain their existing administrative path.
- Farm-member updates and removals require the owner or a member with `manageMembers`.
- Delegated member managers can only grant permissions they already hold and cannot change/remove another member who has `manageMembers`. The farm owner remains the escalation authority.
- A PATCH that omits `permissions` now preserves the member's current permission set. Sending `permissions: null` intentionally restores role defaults.
- The app-defined `manageCrops` permission is now accepted by the API request validator.
- Final test phase must cover owner and delegated-manager behavior, permission delegation boundaries, omitted vs null permission payloads, dashboard visibility, and farm settings updates.


## Subscription and payment recovery follow-up

- Suspended and restricted farms retain access to the farm subscription, payment initiation, and payment-history routes so billing recovery remains possible.
- Suspended farms remain blocked from ordinary farm operations and retain the support-contact exception.
- Farm subscription payment initiation is limited to the farm owner. A regular member or delegated farm manager cannot start a charge against the farm.
- A successful payment does not automatically remove an administrative suspension; account reinstatement remains an explicit CRM account-control action.
- Final test phase must verify owner-only payment initiation, blocked member payment initiation, payment history visibility, suspended/restricted recovery routes, and ordinary operation denial.


## CRM account-control workflow hardening

- CRM account-status changes now lock the farm row during the transition so concurrent administrator actions do not silently overwrite one another.
- Repeating the same status and reason does not create a duplicate audit event.
- The API rejects whitespace-only reasons for suspension and restriction, even if a client bypasses the CRM form.
- Restoring a non-active farm to active is recorded as the explicit action `Farm account reinstated`; moving from active to restricted/suspended is recorded as `Farm account access restricted`.
- Reinstatement clears the previous restriction/suspension reason. A successful subscription payment alone does not reinstate an account.
- The CRM requires a browser confirmation before restricting, suspending, or reinstating a farm, with different explanatory text for each action.
- Farm controls synchronize their editable fields when refreshed directory data arrives, preventing stale form values after an administrative update.
- Final QA must cover concurrent status changes, no-op duplicate updates, audit actor/time/reason, confirmation cancellation, and successful reinstatement.


## Farm subscription lifecycle

- Subscription plans now carry configurable `duration_days` (default 30) and `grace_period_days` (default 7); CRM plan create/update validation accepts 1–3,650 term days and 0–90 grace days. CRM super-admin/finance users can edit these values in the subscription dashboard; changes apply to future terms and do not retroactively rewrite already-issued expiry dates.
- Farms record subscription start, expiry and grace-end timestamps independently from administrative `account_status`.
- A verified successful M-Pesa callback starts a new paid term or extends the current term. Renewal during an active term or its grace window extends from the prior expiry; renewal after grace starts a new term from the verified payment time.
- The subscription selection endpoint checks for a successful payment belonging to the current subscription term and does not extend dates a second time. Free plans receive a configured term when selected.
- After the grace period, active farms retain safe read-only access plus support and subscription/payment recovery routes. Mutating farm operations return HTTP 402 with `farm_subscription_expired`. Administrative `restricted` and `suspended` statuses remain separate and take precedence.
- Existing farms with no subscription expiry recorded are treated as legacy/grandfathered rather than being expired retroactively. Their next successful paid renewal establishes tracked dates.
- CRM subscription reporting now exposes active, grace, expired and legacy counts, plus each farm's expiry and grace-end dates. Plan catalogue displays term and grace duration.
- No production migration or deployment has been run. The new migration must be reviewed and backed up before applying to Neon.
- Final QA must cover payment callback idempotency, early renewal, grace-window renewal, post-grace renewal, plan changes, free plans, read-only access after expiry, recovery routes, and the independence of administrative suspension from billing expiry.


## Immutable subscription payment terms

- Each new farm M-Pesa payment snapshots the plan's duration and grace-period days at initiation.
- The verified callback applies those saved values, so later CRM edits to the plan catalogue cannot change the term attached to an already-initiated payment.
- Historical payments retain nullable snapshot columns and use the legacy plan-catalogue fallback when their callback is processed.
- Farm billing history and CRM subscription reporting expose the saved term values for reconciliation.
- Final QA must cover a plan edit between payment initiation and callback, as well as callback retries and historical payment rows.


## Subscription payment confirmation safeguards

- Plan confirmation now uses the latest verified successful payment for the current term instead of comparing against the plan's current catalogue price or currency. A catalogue edit after payment initiation therefore cannot invalidate an already-verified charge.
- If the latest successful payment belongs to a different plan, the selection endpoint rejects the mismatch rather than reusing an older payment.
- A paid plan that is deactivated after a customer has paid can still be confirmed against that verified payment. An inactive plan cannot be newly selected without a matching paid transaction.
- After the previous grace period has ended, old successful payments are excluded from the next term; paid plans require a new payment, while a free plan starts a fresh configured term.
- Final QA must cover catalogue price/currency/active-state changes between payment initiation and confirmation, multiple plan payments in one term, and free-plan renewal after grace expiry.

- Subscription plan codes are now immutable once a farm is assigned to the plan or a payment references it; the CRM can deactivate a plan without breaking historical payment and farm references.
- Farmer billing history and CRM billing overview now display the term and grace period purchased with each payment, rather than implying that the current catalogue settings were the historical purchase terms.
- The Farmer billing screen now reads subscription start/expiry/grace timestamps from the farm resource and distinguishes active, grace, expired, and legacy billing states. These billing labels remain separate from administrative account suspension/restriction status.
- Final QA must cover subscription-date parsing through login/session persistence and local-timezone date display in the Farmer billing screen.


## Subscription renewal reminders

- A scheduled Laravel command creates in-app notifications for the farm owner at 7, 3, and 1 day before expiry, on the expiry date, and at 3, 1, and 0 days before the grace deadline.
- Reminders are delivered through the existing farm notification inbox and link to the Farmer billing screen. They do not depend on SMTP or an unverified email sender.
- Each reminder is idempotent for a given farm, expiry date, grace deadline and reminder stage. A renewal that changes the term dates can therefore produce reminders for the new term without duplicating notifications for the previous term.
- The command rechecks the farm under a row lock before creating a reminder, and skips farms that have become administratively restricted/suspended or whose subscription dates changed during processing.
- The command is scheduled daily at 08:00 using the configured application timezone. The host must run Laravel's scheduler (schedule:run each minute or a continuously running schedule:work process) for reminders to be generated.
- Email/SMS reminders are intentionally not enabled in this change: production sender-domain and delivery configuration have not been approved. In-app reminders remain available through the existing notification API.
- Final QA must cover each reminder threshold, duplicate scheduler runs, changed renewal dates, timezone boundaries, and suspended/restricted farms.
- Tapping a subscription reminder in the Farmer notification inbox marks it read and opens the billing screen; other notification types retain their existing behavior.


## M-Pesa payment reconciliation safeguards

- A connection failure, incomplete provider response, or unexpected exception during STK initiation is not treated as proof of rejection. The payment remains pending with a clear reconciliation message and its payment ID is returned with HTTP 202 so the Farmer app can keep the user on the payment-status flow.
- Confirmed Safaricom gateway rejections continue to be marked failed. A failed payment is therefore reserved for a response that establishes rejection, not an ambiguous network outcome.
- The payment-status screen already polls the payment resource and warns users not to initiate a second payment while the original is pending.
- CRM subscription reporting exposes the latest payment ID, merchant request ID, checkout request ID, M-Pesa receipt, phone, and provider outcome description to support investigation.
- Before a callback marks a payment paid, its receipt is checked against the other Agricore payment tables. A receipt already associated with another payment type is held pending and escalated in critical logs instead of being credited twice.
- Existing per-table unique indexes on checkout request IDs and M-Pesa receipts remain in force.
- Final QA must simulate timeout after provider acceptance, incomplete provider identifiers, confirmed rejection, callback retry, duplicate callback, cross-product receipt collision, and the Farmer app handling of HTTP 202.
- Automated provider polling/reconciliation is not enabled yet: the current Daraja query integration returns a result code but not enough verified receipt metadata to safely settle a successful transaction without a callback.


## Global CRM payment reconciliation workspace

- Global administrators have a dedicated Payment reconciliation entry under Finance. The view provides pending/initiated, failed, and all-payment filters, searchable farm/payer/phone/provider references, pagination, and payment totals.
- The queue is backed by `GET /api/v1/crm/admin/payment-reconciliation`; access is restricted by the global CRM administrator authorization check.
- A pending payment can only be manually closed as unsuccessful after a provider-backed Safaricom query or rejection has been recorded. The API requires an evidence source, evidence reference, and explanatory notes; it locks and rechecks the payment row before changing status.
- Every manual unsuccessful resolution writes a `payment_reconciliation` entry to the farm audit log with the actor, payment ID, prior/new status, amount, currency, provider references, evidence reference, and notes.
- Manual CRM reconciliation cannot mark a payment paid or activate a subscription. Successful settlement remains exclusively in the verified provider callback flow.
- A new `mpesa_callback_receipts` table enforces globally unique Safaricom receipt claims across Agricore payment types, including concurrent callbacks. Existing payment-table receipt values are checked before a new claim is recorded.
- The migration `2026_12_08_000004_create_mpesa_callback_receipts_table.php` must be applied through the approved deployment/migration process before the updated callback handler is deployed. No production migration has been run.
- Final QA must cover global-admin authorization, queue filters/search/pagination, duplicate and concurrent receipt claims, already-paid and already-failed payments, concurrent manual resolution/callback, evidence validation, audit-log attribution, and CRM mobile layout.


## M-Pesa operational monitoring

The global CRM Payment Reconciliation workspace exposes pending-payment age in minutes and
human-readable age in each queue record. Its summary counts pending payments older than
15 minutes, one hour, and 24 hours. These are triage thresholds, not automatic failure
decisions: a delayed callback or an unavailable provider query must never be treated as proof
that a customer was not charged.

The queue supports searching by internal payment ID as well as checkout and merchant request
references, receipt, payer phone, farm, and payer identity. Global administrators should
prioritise records older than one hour and escalate records older than 24 hours for a provider
transaction query. Any manual unsuccessful resolution must continue to use the evidence-only
workflow and retain its audit entry.

No email, SMS, WhatsApp, or external alert integration is configured by this change. Callback
verification failures and receipt-collision events continue to be written to application logs;
a future monitoring phase should add a durable, privacy-minimised callback event ledger and
a CRM exception view before external alert delivery is enabled.

### Final QA additions

- Pending payment age uses the payment creation timestamp and never changes payment status.
- Queue counters for 15-minute, one-hour, and 24-hour thresholds match the pending/initiated
  records returned by database queries.
- Payment ID search works alongside provider reference and payer/farm searches.
- Time display handles null timestamps and long-running pending records.
- Provider callback failures, callback retries, and receipt collisions remain visible in
  operational logs without storing raw callback payloads, OTPs, credentials, or access tokens.


## Durable M-Pesa callback event ledger

Migration `2026_12_08_000005_create_mpesa_callback_events_table.php` adds a privacy-minimised
callback event ledger. The callback handler records authenticated callback receipt, unmatched
checkout references, duplicate callbacks for settled payments, provider verification failures,
verification mismatches, invalid success metadata, verified provider declines, receipt
collisions, unique-registry claim conflicts, and successful settlement.

The global CRM Payment Reconciliation workspace displays the latest callback events and
summary counts for received callbacks, retryable verification failures, manual-review events,
and settled callbacks. Global administrators can search the event list using checkout
references, receipt references, event types/messages, and numeric payment IDs.

The ledger deliberately does not store raw callback payloads, callback tokens, payer
credentials, OTPs, or unfiltered provider messages. Stored messages are fixed application
descriptions. Receipt references and checkout identifiers are retained to support transaction
investigation and must remain restricted to global CRM administrators.

Callback-event persistence is best-effort: if the ledger write fails, the payment callback
processing path continues and an application error is logged. Settlement-related ledger events
are written after the payment transaction commits, so a monitoring-table failure cannot abort
a verified payment settlement. Consequently, the application log remains a
secondary diagnostic source until operational monitoring confirms ledger health.

### Final QA additions

- Callback events are recorded only after callback-token authentication and basic callback
  shape validation.
- Unknown checkout references create an unmatched event without exposing callback payloads.
- Provider verification failure is recorded and still returns a retryable response.
- A callback that does not match provider verification is rejected and recorded.
- Duplicate callbacks for already-paid payments are recorded without changing settlement.
- Receipt collisions and unique-registry conflicts create manual-review events.
- Successful verified settlement creates a paid event after the settlement transaction commits;
  ledger failure must not roll back or interrupt payment settlement.
- CRM callback-event endpoint is restricted to global CRM administrators.
- Search and pagination cover event type, outcome, checkout reference, receipt reference,
  and payment ID.
- Event-ledger write failure does not prevent verified payment processing.
- Retention, indexing growth, and scheduled archival policy must be decided before prolonged
  high-volume production use. No retention deletion job is included in this change.


## Internal M-Pesa operational alert rules

The global CRM callback activity endpoint evaluates recent event counts and returns advisory
alerts alongside the callback ledger. The CRM renders these alerts inside Payment
Reconciliation; no email, SMS, WhatsApp, push notification, or external paging action is
performed.

Current initial thresholds:

| Condition | Severity | Trigger |
|---|---|---|
| Provider verification failures | Critical | 5 or more in 15 minutes |
| Provider verification failures | Warning | 5 or more in one hour, when the critical threshold is not met |
| Receipt collision / unique receipt claim conflict | Critical | 1 or more in one hour |
| Callback verification rejections | Warning | 3 or more in one hour |

Alerts include a recommended operator action. They are advisory only: they do not alter payment
status, retry provider requests, resolve payments, or activate subscriptions. Thresholds are
initial operational defaults and should be tuned against real production callback volume before
external alert delivery is considered.

### Final QA additions

- Alert windows use the application timezone and current server time consistently.
- Threshold boundaries trigger at the configured count and do not trigger below it.
- A 15-minute verification-failure spike takes precedence over the lower-severity one-hour
  verification warning.
- Receipt collisions trigger critical review without changing the payment outcome.
- Alerts disappear after their event counts leave the evaluation window.
- CRM displays severity, count, time window, and recommended action accessibly.
- Alert evaluation is read-only and does not issue provider requests or payment mutations.
- External notification integrations remain disabled.
