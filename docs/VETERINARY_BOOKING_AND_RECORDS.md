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

## Not yet implemented
- Farmer-side booking UI and provider selection flow.
- Configurable veterinary service catalogue and prices.
- Veterinarian working hours, calendar availability and configurable appointment durations.
- Full longitudinal animal medical record, attachments and visit history.
- Appointment-specific consultation payments, refunds and invoice handling.
- Reminder notifications to both farmer and veterinarian.
- CRM provider management and appointment reporting.

## Final QA checklist (deferred)
- Validate migrations and PostgreSQL foreign keys/indexes.
- Test booking collision behavior with concurrent requests and timezone boundaries.
- Verify farm membership, veterinarian ownership, reviewer permissions and tenant isolation.
- Verify booking cancellation and all status transitions.
- Verify clinical notes and diagnosis are persisted and visible only to authorized parties.
- Verify Flutter app build, appointment refresh, empty/error states and clinical form validation.
- End-to-end test Farmer booking → Veterinarian confirmation → consultation completion → farm medical history.
