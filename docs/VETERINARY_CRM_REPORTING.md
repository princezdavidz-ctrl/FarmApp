# Agricore CRM veterinary reporting

## Scope

The global CRM administrator has a read-only Veterinary reporting workspace in Finance → Veterinary reporting. The workspace provides:

- Provider totals by pending, approved and rejected application status.
- Provider identity, clinic, licence, county and specialization.
- Current subscription status and expiry, paid subscription count and paid KES subscription value.
- Provider appointment totals and completion counts.
- Configured veterinary services, public catalogue price, currency, duration and active state.
- Appointment activity by status, farm, requester, provider, county, service, scheduled time and linked animal health-record reference.
- Search, county, provider status, subscription status, appointment status and scheduled-date filters.
- Independent pagination for provider and appointment lists.

The endpoint is `GET /api/v1/crm/admin/veterinary-reporting`. It is authenticated and calls the central CRM administrator authorization guard. It is not available to ordinary farm CRM staff or veterinary providers.

## Data handling

The report deliberately excludes appointment reason, consultation notes, diagnosis, treatment and other clinical narrative. It only indicates whether a linked animal health record exists. This keeps the general administrative report focused on operations and provider performance rather than exposing clinical details.

Subscription revenue totals include only paid veterinary payment records denominated in KES. Subscription state is derived from the provider approval state and subscription expiry timestamp. Provider appointment performance counts are lifetime counts. Date filters apply to the appointment summary and activity list; search, county and appointment-status filters apply to the activity list. Provider and subscription summary metrics are current global snapshots.

## Deferred final QA

- Confirm central CRM admin authorization and deny ordinary CRM roles.
- Verify query filters, date boundaries, pagination and empty results.
- Compare provider approval and subscription metrics with source records.
- Verify paid KES revenue aggregation and exclusion of pending/failed/non-KES transactions.
- Confirm provider service visibility and appointment status counts.
- Verify no clinical narrative is returned by the reporting endpoint.
- Build the CRM and inspect responsive layouts on mobile and desktop.
- Validate large provider/appointment datasets and query performance.
