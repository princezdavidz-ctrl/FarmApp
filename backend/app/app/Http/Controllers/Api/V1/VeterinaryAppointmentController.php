<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Resources\FarmNotificationResource;
use App\Models\Animal;
use App\Models\Farm;
use App\Models\FarmNotification;
use App\Models\HealthRecord;
use App\Models\VeterinarianProfile;
use App\Models\VeterinaryAppointment;
use App\Models\VeterinaryAppointmentAttachment;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;

class VeterinaryAppointmentController extends Controller
{
    public function directory(Request $request): JsonResponse
    {
        $data = $request->validate([
            'county' => ['nullable', 'string', 'max:100'],
            'specialization' => ['nullable', 'string', 'max:150'],
        ]);

        $query = VeterinarianProfile::query()
            ->with(['user:id,name,phone', 'services' => fn ($services) => $services->where('active', true)->orderBy('name')])
            ->where('status', 'approved')
            ->where('subscription_expires_at', '>', now());

        if (! empty($data['county'])) {
            $query->whereRaw('LOWER(county) = ?', [mb_strtolower($data['county'])]);
        }
        if (! empty($data['specialization'])) {
            $query->whereRaw('LOWER(specialization) LIKE ?', ['%'.mb_strtolower($data['specialization']).'%']);
        }

        return response()->json([
            'data' => $query->orderBy('clinic_name')->paginate(30)->through(
                fn (VeterinarianProfile $profile): array => [
                    'id' => (string) $profile->id,
                    'name' => $profile->user?->name,
                    'phone' => $profile->user?->phone,
                    'clinic_name' => $profile->clinic_name,
                    'county' => $profile->county,
                    'specialization' => $profile->specialization,
                    'years_experience' => $profile->years_experience,
                    'services' => $profile->services->map(fn ($service): array => ['id' => (string) $service->id, 'name' => $service->name, 'description' => $service->description, 'price' => (int) ceil((float) $service->price), 'currency' => $service->currency, 'duration_minutes' => $service->duration_minutes])->values(),
                ],
            ),
        ]);
    }

    public function createForFarm(Request $request, Farm $farm): JsonResponse
    {
        abort_unless($request->user()->farms()->whereKey($farm->id)->exists(), 403, 'You do not have access to this farm.');
        $data = $request->validate([
            'veterinarian_profile_id' => ['required', 'integer', 'exists:veterinarian_profiles,id'],
            'veterinary_service_id' => ['required', 'integer', 'exists:veterinary_services,id'],
            'animal_type' => ['required', 'string', 'max:100'],
            'animal_name' => ['nullable', 'string', 'max:100'],
            'service_type' => ['nullable', 'string', 'max:120'],
            'reason' => ['required', 'string', 'max:4000'],
            'location' => ['required', 'string', 'max:255'],
            'scheduled_at' => ['required', 'date', 'after:now', 'before:'.now()->addDays(90)->toIso8601String()],
        ]);

        $appointment = DB::transaction(function () use ($request, $farm, $data): VeterinaryAppointment {
            $profile = VeterinarianProfile::query()->whereKey($data['veterinarian_profile_id'])->lockForUpdate()->firstOrFail();
            abort_unless($profile->status === 'approved' && $profile->subscription_expires_at?->isFuture(), 422, 'This veterinarian is not currently available for bookings.');

            $service = $profile->services()->whereKey($data['veterinary_service_id'])->where('active', true)->firstOrFail();
            $scheduledAt = Carbon::parse($data['scheduled_at'])->setTimezone(config('app.timezone'));
            $date = $scheduledAt->toDateString();
            $exception = $profile->availabilityExceptions()->whereDate('exception_date', $date)->first();

            if ($exception) {
                abort_unless($exception->available, 422, 'The veterinarian is unavailable on this date.');
                $startTime = $exception->start_time;
                $endTime = $exception->end_time;
            } else {
                $weekly = $profile->availabilities()->where('day_of_week', $scheduledAt->isoWeekday())->first();
                abort_unless($weekly && $weekly->enabled, 422, 'The veterinarian is not working on this day.');
                $startTime = $weekly->start_time;
                $endTime = $weekly->end_time;
            }

            $workingStart = Carbon::parse($date.' '.$startTime, config('app.timezone'));
            $workingEnd = Carbon::parse($date.' '.$endTime, config('app.timezone'));
            $appointmentEnd = $scheduledAt->copy()->addMinutes((int) $service->duration_minutes);
            abort_unless($scheduledAt->gte($workingStart) && $appointmentEnd->lte($workingEnd), 422, 'The selected time is outside the veterinarian working hours.');

            $existing = VeterinaryAppointment::query()
                ->where('veterinarian_profile_id', $profile->id)
                ->whereIn('status', ['pending', 'confirmed'])
                ->whereBetween('scheduled_at', [$scheduledAt->copy()->subMinutes(480), $appointmentEnd])
                ->get(['scheduled_at', 'duration_minutes']);
            $conflict = $existing->contains(function (VeterinaryAppointment $item) use ($scheduledAt, $appointmentEnd): bool {
                $existingStart = Carbon::parse($item->scheduled_at);
                $existingEnd = $existingStart->copy()->addMinutes((int) $item->duration_minutes);
                return $scheduledAt->lt($existingEnd) && $appointmentEnd->gt($existingStart);
            });
            abort_unless(! $conflict, 409, 'This appointment time is no longer available. Please select another slot.');

            return VeterinaryAppointment::create([
                'farm_id' => $farm->id,
                'requester_user_id' => $request->user()->id,
                'veterinarian_profile_id' => $profile->id,
                'veterinary_service_id' => $service->id,
                'animal_type' => $data['animal_type'],
                'animal_name' => $data['animal_name'] ?? null,
                'service_type' => $service->name,
                'service_name_snapshot' => $service->name,
                'service_price_snapshot' => $service->price,
                'service_currency_snapshot' => $service->currency,
                'duration_minutes' => $service->duration_minutes,
                'reason' => $data['reason'],
                'location' => $data['location'],
                'scheduled_at' => $scheduledAt,
                'status' => 'pending',
            ]);
        });

        return response()->json(['data' => $this->appointmentData($appointment->load(['farm:id,name', 'requester:id,name,phone', 'veterinarian.user:id,name,phone']))], 201);
    }

    public function farmAppointments(Request $request, Farm $farm): JsonResponse
    {
        abort_unless($request->user()->farms()->whereKey($farm->id)->exists(), 403, 'You do not have access to this farm.');

        $appointments = VeterinaryAppointment::query()
            ->with(['veterinarian.user:id,name,phone', 'farm:id,name', 'requester:id,name,phone'])
            ->where('farm_id', $farm->id)
            ->latest('scheduled_at')
            ->paginate(30);

        return response()->json([
            'data' => $appointments->getCollection()->map(fn (VeterinaryAppointment $appointment): array => $this->appointmentData($appointment))->values(),
            'meta' => ['current_page' => $appointments->currentPage(), 'last_page' => $appointments->lastPage()],
        ]);
    }

    public function notifications(Request $request)
    {
        $profile = $request->user()->veterinarianProfile()->where('status', 'approved')->firstOrFail();
        $items = FarmNotification::query()
            ->where('recipient_id', $request->user()->id)
            ->where('type', 'veterinary_appointment_reminder')
            ->latest()
            ->paginate(30);

        return FarmNotificationResource::collection($items)->response();
    }

    public function markNotificationRead(Request $request, FarmNotification $notification): JsonResponse
    {
        $request->user()->veterinarianProfile()->where('status', 'approved')->firstOrFail();
        abort_unless(
            (int) $notification->recipient_id === (int) $request->user()->id
                && $notification->type === 'veterinary_appointment_reminder',
            404,
        );

        if ($notification->read_at === null) {
            $notification->forceFill(['read_at' => now()])->save();
        }

        return response()->json(['data' => new FarmNotificationResource($notification)]);
    }

    public function mine(Request $request): JsonResponse
    {
        $profile = $this->activeVeterinarian($request);
        $appointments = VeterinaryAppointment::query()
            ->with(['farm:id,name,location', 'requester:id,name,phone'])
            ->where('veterinarian_profile_id', $profile->id)
            ->whereIn('status', ['pending', 'confirmed', 'completed'])
            ->orderBy('scheduled_at')
            ->paginate(30);

        return response()->json([
            'data' => $appointments->getCollection()->map(fn (VeterinaryAppointment $appointment): array => $this->appointmentData($appointment))->values(),
            'meta' => ['current_page' => $appointments->currentPage(), 'last_page' => $appointments->lastPage()],
        ]);
    }

    public function update(Request $request, VeterinaryAppointment $veterinaryAppointment): JsonResponse
    {
        $profile = $this->activeVeterinarian($request);
        abort_unless((int) $veterinaryAppointment->veterinarian_profile_id === (int) $profile->id, 404);
        $data = $request->validate([
            'status' => ['required', Rule::in(['confirmed', 'declined', 'completed'])],
            'consultation_notes' => ['nullable', 'string', 'max:6000'],
            'diagnosis' => ['nullable', 'string', 'max:3000'],
            'treatment' => ['nullable', 'string', 'max:4000'],
            'follow_up_at' => ['nullable', 'date', 'after:now'],
        ]);

        $appointment = DB::transaction(function () use ($veterinaryAppointment, $data, $request): VeterinaryAppointment {
            $locked = VeterinaryAppointment::query()->lockForUpdate()->findOrFail($veterinaryAppointment->id);
            $allowed = match ($locked->status) {
                'pending' => ['confirmed', 'declined'],
                'confirmed' => ['completed'],
                default => [],
            };
            abort_unless(in_array($data['status'], $allowed, true), 409, 'This appointment cannot move to the requested status.');

            if ($data['status'] === 'completed') {
                abort_unless(
                    ! empty($data['consultation_notes']) && ! empty($data['diagnosis']),
                    422,
                    'Add consultation notes and a diagnosis before completing the appointment.',
                );
            }

            $locked->update([
                'status' => $data['status'],
                'consultation_notes' => $data['consultation_notes'] ?? $locked->consultation_notes,
                'diagnosis' => $data['diagnosis'] ?? $locked->diagnosis,
                'treatment' => $data['treatment'] ?? $locked->treatment,
                'follow_up_at' => $data['follow_up_at'] ?? $locked->follow_up_at,
                'reviewed_by' => $request->user()->id,
                'reviewed_at' => now(),
                'completed_at' => $data['status'] === 'completed' ? now() : null,
            ]);

            if ($data['status'] === 'completed' && filled($locked->animal_name)) {
                $animalName = trim($locked->animal_name);
                $animal = Animal::query()->where('farm_id', $locked->farm_id)
                    ->where(function ($query) use ($animalName): void {
                        $query->whereRaw('LOWER(name) = ?', [mb_strtolower($animalName)])
                            ->orWhereRaw('LOWER(tag) = ?', [mb_strtolower($animalName)]);
                    })->first();

                if ($animal) {
                    $healthRecord = HealthRecord::query()->firstOrCreate(
                        ['veterinary_appointment_id' => $locked->id],
                        [
                            'farm_id' => $locked->farm_id,
                            'animal_id' => $animal->id,
                            'type' => 'treatment',
                            'status' => 'recovering',
                            'symptoms' => [],
                            'diagnosis' => $locked->diagnosis,
                            'medication' => $locked->treatment,
                            'veterinarian' => $profile->user?->name,
                            'visit_date' => $locked->scheduled_at ?? now(),
                            'next_checkup_date' => $locked->follow_up_at,
                            'notes' => trim($locked->reason . PHP_EOL . $locked->consultation_notes),
                            'created_by' => $locked->requester_user_id,
                        ],
                    );
                    VeterinaryAppointmentAttachment::query()
                        ->where('veterinary_appointment_id', $locked->id)
                        ->whereNull('health_record_id')
                        ->update(['health_record_id' => $healthRecord->id]);
                }
            }

            return $locked->fresh()->load(['farm:id,name', 'requester:id,name,phone', 'veterinarian.user:id,name', 'medicalRecord']);
        });

        return response()->json(['data' => $this->appointmentData($appointment)]);
    }

    public function cancelByFarm(Request $request, VeterinaryAppointment $veterinaryAppointment): JsonResponse
    {
        abort_unless((int) $veterinaryAppointment->requester_user_id === (int) $request->user()->id, 404);
        $cancelled = DB::transaction(function () use ($veterinaryAppointment): VeterinaryAppointment {
            $locked = VeterinaryAppointment::query()->lockForUpdate()->findOrFail($veterinaryAppointment->id);
            abort_unless(in_array($locked->status, ['pending', 'confirmed'], true), 409, 'Only pending or confirmed appointments can be cancelled.');
            abort_unless($locked->scheduled_at->isFuture(), 409, 'Appointments cannot be cancelled after their scheduled start time.');
            $locked->update(['status' => 'cancelled']);
            return $locked->fresh()->load(['farm:id,name', 'requester:id,name,phone', 'veterinarian.user:id,name,phone']);
        });

        return response()->json(['data' => $this->appointmentData($cancelled)]);
    }

    private function activeVeterinarian(Request $request): VeterinarianProfile
    {
        $profile = $request->user()->veterinarianProfile()->firstOrFail();
        abort_unless($profile->status === 'approved' && $profile->subscription_expires_at?->isFuture(), 403, 'An approved veterinarian account with an active subscription is required.');
        return $profile;
    }

    private function appointmentData(VeterinaryAppointment $appointment): array
    {
        return [
            'id' => (string) $appointment->id,
            'farm_id' => (string) $appointment->farm_id,
            'farm_name' => $appointment->farm?->name,
            'requester_name' => $appointment->requester?->name,
            'requester_phone' => $appointment->requester?->phone,
            'veterinarian_profile_id' => (string) $appointment->veterinarian_profile_id,
            'veterinarian_name' => $appointment->veterinarian?->user?->name,
            'animal_type' => $appointment->animal_type,
            'animal_name' => $appointment->animal_name,
            'service_type' => $appointment->service_type,
            'service_price' => $appointment->service_price_snapshot === null ? null : (int) ceil((float) $appointment->service_price_snapshot),
            'service_currency' => $appointment->service_currency_snapshot,
            'duration_minutes' => $appointment->duration_minutes,
            'reason' => $appointment->reason,
            'location' => $appointment->location,
            'scheduled_at' => $appointment->scheduled_at?->toIso8601String(),
            'status' => $appointment->status,
            'consultation_notes' => $appointment->consultation_notes,
            'diagnosis' => $appointment->diagnosis,
            'treatment' => $appointment->treatment,
            'follow_up_at' => $appointment->follow_up_at?->toIso8601String(),
            'completed_at' => $appointment->completed_at?->toIso8601String(),
            'medical_record_id' => $appointment->medicalRecord?->id ? (string) $appointment->medicalRecord->id : null,
            'latest_payment' => $appointment->payments()->latest()->first()?->only(['id', 'amount', 'currency', 'status', 'invoice_number', 'refund_status', 'refund_reason', 'refund_review_note', 'refund_amount', 'paid_at']),
        ];
    }
}
