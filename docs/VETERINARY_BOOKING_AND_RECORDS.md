# Veterinary booking and clinical consultation workflow

## Implemented

The veterinary service retains the existing provider application, license review, OTP login, subscription, M-Pesa subscription payment, and county-based urgent farm request flow. The appointment workflow is additive and does not replace urgent requests.

### Provider discovery
Authenticated farm users can retrieve approved veterinarians with an active subscription through:
- `GET /api/v1/veterinarians/directory?county=<county>`
- Optional specialization filter.
- Results expose provider profile details needed for selection: clinic, county, specialization, years of experience, provider name and contact phone.

### Farm appointment booking
- `POST /api/v1/farms/{farm}/veterinary-appointments`
- Requires farm membership.
- Requires an approved veterinarian with a current subscription.
- Captures animal type/name, requested service, reason, visit location and future scheduled time.
- Booking must be within the next 90 days.
- A per-veterinarian database row lock and active-booking time-window check prevent overlapping bookings within approximately one hour.
- `GET /api/v1/farms/{farm}/veterinary-appointments` returns the farm's booking history.
- A farm requester can cancel their own pending or confirmed appointment before its scheduled start time.

### Veterinarian appointment workspace
- `GET /api/v1/veterinarians/appointments` returns the veterinarian's pending and confirmed bookings.
- `PATCH /api/v1/veterinary-appointments/{id}` supports:
  - pending → confirmed or declined
  - confirmed → completed
- Completion requires consultation notes and a diagnosis.
- Optional treatment/advice and follow-up date are stored with the appointment.
- Appointment access is restricted to the assigned veterinarian or the farm's authorized users for farm-scoped views.

### Clinical data model
Migration `2026_12_09_000001_create_veterinary_appointments_table.php` creates a dedicated appointment record with farm, requester, veterinarian, animal, service, schedule, status and clinical consultation fields. It is separate from the pre-existing urgent `veterinary_requests` workflow.

### Veterinary mobile app
- Added API methods for appointment retrieval and status updates.
- Added appointment state and periodic refresh while the veterinarian app is active.
- Added an Appointments tab with farm/animal details, date, location, reason, requester contact, confirmation/decline controls, and clinical completion form.
- Completing a booking requires notes and diagnosis; treatment and future follow-up date are optional.

### Service catalogue and availability configuration

Veterinarians with approved accounts and active subscriptions can configure:

- `GET/POST /api/v1/veterinarians/services` to list and create services.
- `PATCH /api/v1/veterinarians/services/{id}` to update service details, KES price, duration (15–480 minutes) and active visibility.
- `GET/PUT /api/v1/veterinarians/availability` to read or replace all seven weekly working-day rules.
- `GET/POST /api/v1/veterinarians/availability/exceptions` and `DELETE /api/v1/veterinarians/availability/exceptions/{id}` to block special dates or holidays. Exceptions override weekly hours.
- `GET /api/v1/veterinarians/{profile}/available-slots?date=YYYY-MM-DD&service_id={id}` returns 30-minute start-time options that fit the service duration, working hours and existing pending/confirmed appointments.

Booking now requires a service belonging to the selected veterinarian. The backend checks the current weekly rule or date exception again while holding a lock on the veterinarian profile, checks overlapping appointment durations, and stores immutable service name, price, currency and duration snapshots on the appointment. Later catalogue edits therefore do not rewrite the terms attached to an existing booking.

The Veterinary app now has a Services & hours workspace to create/edit services, set weekly opening hours, and block dates with an optional reason. The app API client also exposes the provider's available-slot endpoint for future Farmer-side booking integration.

### Longitudinal animal medical history

When a veterinarian completes an appointment, the backend attempts to match the booking's registered animal name/tag against an animal belonging to the same farm. When an exact match is found, it creates a linked health_records treatment entry containing the diagnosis, treatment, veterinarian, visit date, reason/consultation notes and follow-up date. A unique veterinary_appointment_id makes this synchronization idempotent if the completion operation is retried.

The Farmer booking form asks for the exact registered animal name or tag to support this link. A booking with no matching animal remains in the appointment history and does not create a misleading animal record. Farm health-record retrieval supports the animal_id query filter for an individual animal's longitudinal history. Linked records also remain visible in the existing general health records, animal reports and health analytics flows.


### Appointment reminders

The scheduled command `veterinary:send-appointment-reminders` creates in-app reminders for both the farm requester and the assigned veterinarian at approximately 24 hours and 2 hours before a pending or confirmed appointment. Reminders are written to the shared notification store, are recipient-specific, and are deduplicated by appointment, recipient and reminder stage. The Farmer notification opens the Health workspace; the Veterinarian app has a dedicated Alerts tab and authenticated reminder inbox endpoints.

The Laravel scheduler registers this command every 15 minutes. Production delivery requires the host scheduler to invoke Laravel's `schedule:run` regularly; production scheduler configuration has not been changed as part of this implementation.

### Consultation payments, invoices and refunds

- Consultation charges use a separate `veterinary_appointment_payments` ledger; veterinarian subscription payments remain separate.
- A farm member can initiate KES M-Pesa checkout only after the veterinarian confirms the appointment. The payable amount is snapshotted from the booked service and rounded up to the whole KES amount requested by STK Push.
- An appointment row lock prevents concurrent payment attempts. An existing pending or initiated attempt is returned instead of sending a duplicate STK prompt. An uncertain gateway outcome remains pending and instructs the payer not to retry until reconciled.
- A payment is marked paid only after the callback is checked against Safaricom STK query results and the callback amount and M-Pesa receipt match the expected charge.
- Successful payment creates an immutable invoice number and invoice data containing the farm, provider, clinic, service, amount, payment phone, receipt and timestamps. Invoice details are available to farm members after payment verification.
- Farm members can request a refund on a verified paid consultation. The assigned veterinarian approves or rejects the request with a review note. Central CRM Finance records the refund only after it has been transferred externally, requiring an external transaction reference, amount and Finance notes.
- Full and partial refunds are recorded. This release does not initiate M-Pesa B2C transfers or represent an approved refund as paid before Finance records the external settlement.
- Payment and refund actions are recorded in a dedicated audit-event ledger. Consultation charges, invoices and refunds are visible in the global CRM Finance workspace.

Authenticated endpoints:
- `GET/POST /api/v1/veterinary-appointments/{appointment}/payments`
- `GET /api/v1/veterinary-appointment-payments/{payment}`
- `GET /api/v1/veterinary-appointment-payments/{payment}/invoice`
- `GET /api/v1/veterinary-appointment-payments/{payment}/events`
- `POST /api/v1/veterinary-appointment-payments/{payment}/refund-requests`
- `PATCH /api/v1/veterinary-appointment-payments/{payment}/refund-review`
- `GET /api/v1/crm/admin/veterinary-payments`
- `PATCH /api/v1/crm/admin/veterinary-payments/{payment}/refund`

### Medical consultation attachments

- Veterinary staff assigned to an appointment and authorized farm members can list and upload consultation files.
- Accepted files are PDF, JPEG, PNG and WebP, limited to 10 MB per file. The backend validates the detected MIME type and stores a generated UUID filename rather than trusting the supplied filename.
- Files are private: no public storage URLs are returned. Authenticated preview and download endpoints stream the file only after checking the appointment, farm membership/health permissions or assigned-veterinarian access.
- Attachments are linked to the appointment immediately and linked to the generated animal health record when the consultation is completed and an exact farm-scoped animal name/tag match is found.
- Preview, download, upload and deletion actions are written to a separate audit ledger with actor, action, timestamp and non-sensitive file metadata. Deletion is soft-recorded and removes the stored object after the database transaction.
- The Veterinarian app supports document/image selection, upload, image preview and PDF saving. Farmer health records display the linked document metadata.
- Set `VETERINARY_ATTACHMENTS_DISK=local` for development. For Render production, configure the existing S3 disk credentials and set `VETERINARY_ATTACHMENTS_DISK=s3` with a private bucket. The S3 disk is explicitly configured with private visibility. The API uses the configurable `VETERINARY_ATTACHMENTS_DISK`. The local private disk is suitable for development only; production on Render must use a persistent private disk or a private S3-compatible bucket before enabling uploads. No production storage configuration has been changed.

Endpoints (authenticated):
- `GET/POST /api/v1/veterinary-appointments/{appointment}/attachments`
- `GET /api/v1/veterinary-appointments/{appointment}/attachments/{attachment}/preview`
- `GET /api/v1/veterinary-appointments/{appointment}/attachments/{attachment}/download`
- `DELETE /api/v1/veterinary-appointments/{appointment}/attachments/{attachment}`
- `GET /api/v1/veterinary-appointments/{appointment}/attachment-audit`

## Not yet implemented
- Medical attachment upload/storage and document preview for consultation records.
- Appointment-specific consultation payments, refunds and invoice handling.

## Final QA checklist (deferred)
- Validate migrations and PostgreSQL foreign keys/indexes.
- Test booking collision behavior with concurrent requests and timezone boundaries.
- Verify farm membership, veterinarian ownership, reviewer permissions and tenant isolation.
- Verify booking cancellation and all status transitions.
- Verify 24-hour and 2-hour reminder windows, both recipients, deduplication, cancellation/status changes, and Laravel scheduler execution.
- Verify clinical notes, diagnosis and attachments are visible only to authorized parties.
- Verify consultation STK idempotency, callback verification, invoice snapshots, refund approvals, external refund references and Finance audit history.\n- Confirm Render production uses a durable private disk or private S3-compatible bucket; do not enable production uploads on ephemeral local storage.\n- Verify attachment MIME/size validation, private disk configuration, upload cleanup, preview/download headers, audit events, soft deletion, and appointment-to-health-record linking.
- Verify Flutter app build, appointment refresh, empty/error states and clinical form validation.
- End-to-end test Farmer booking → Veterinarian confirmation → consultation completion → linked animal medical history, including exact name/tag match, no-match behavior and duplicate completion protection.
