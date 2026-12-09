<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\VeterinarianProfile;
use App\Models\VeterinaryAppointment;
use App\Models\VeterinaryAvailability;
use App\Models\VeterinaryAvailabilityException;
use App\Models\VeterinaryService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;

class VeterinaryConfigurationController extends Controller
{
    public function services(Request $request): JsonResponse
    {
        $profile = $this->activeVeterinarian($request);
        return response()->json(['data' => $profile->services()->orderBy('name')->get()]);
    }

    public function storeService(Request $request): JsonResponse
    {
        $profile = $this->activeVeterinarian($request);
        $data = $request->validate([
            'name' => ['required', 'string', 'max:150'],
            'description' => ['nullable', 'string', 'max:2000'],
            'price' => ['required', 'numeric', 'min:0', 'max:9999999999.99'],
            'duration_minutes' => ['required', 'integer', 'min:15', 'max:480'],
            'active' => ['sometimes', 'boolean'],
        ]);
        $service = $profile->services()->create([...$data, 'currency' => 'KES']);
        return response()->json(['data' => $service], 201);
    }

    public function updateService(Request $request, VeterinaryService $veterinaryService): JsonResponse
    {
        $profile = $this->activeVeterinarian($request);
        abort_unless((int) $veterinaryService->veterinarian_profile_id === (int) $profile->id, 404);
        $data = $request->validate([
            'name' => ['sometimes', 'required', 'string', 'max:150'],
            'description' => ['sometimes', 'nullable', 'string', 'max:2000'],
            'price' => ['sometimes', 'required', 'numeric', 'min:0', 'max:9999999999.99'],
            'duration_minutes' => ['sometimes', 'required', 'integer', 'min:15', 'max:480'],
            'active' => ['sometimes', 'required', 'boolean'],
        ]);
        $veterinaryService->update($data);
        return response()->json(['data' => $veterinaryService->fresh()]);
    }

    public function weeklyAvailability(Request $request): JsonResponse
    {
        $profile = $this->activeVeterinarian($request);
        return response()->json(['data' => $profile->availabilities()->orderBy('day_of_week')->get()]);
    }

    public function saveWeeklyAvailability(Request $request): JsonResponse
    {
        $profile = $this->activeVeterinarian($request);
        $data = $request->validate([
            'days' => ['required', 'array', 'size:7'],
            'days.*.day_of_week' => ['required', 'integer', 'between:1,7', 'distinct'],
            'days.*.enabled' => ['required', 'boolean'],
            'days.*.start_time' => ['nullable', 'date_format:H:i'],
            'days.*.end_time' => ['nullable', 'date_format:H:i', 'after:days.*.start_time'],
        ]);

        foreach ($data['days'] as $day) {
            if ($day['enabled']) {
                abort_unless(! empty($day['start_time']) && ! empty($day['end_time']), 422, 'Enabled days need a start and end time.');
            }
        }

        DB::transaction(function () use ($profile, $data): void {
            foreach ($data['days'] as $day) {
                $profile->availabilities()->updateOrCreate(
                    ['day_of_week' => $day['day_of_week']],
                    [
                        'enabled' => $day['enabled'],
                        'start_time' => $day['enabled'] ? $day['start_time'] : null,
                        'end_time' => $day['enabled'] ? $day['end_time'] : null,
                    ],
                );
            }
        });

        return $this->weeklyAvailability($request);
    }

    public function exceptions(Request $request): JsonResponse
    {
        $profile = $this->activeVeterinarian($request);
        return response()->json(['data' => $profile->availabilityExceptions()->whereDate('exception_date', '>=', today())->orderBy('exception_date')->get()]);
    }

    public function storeException(Request $request): JsonResponse
    {
        $profile = $this->activeVeterinarian($request);
        $data = $request->validate([
            'exception_date' => ['required', 'date', 'after_or_equal:today', 'unique:veterinary_availability_exceptions,exception_date,NULL,id,veterinarian_profile_id,'.$profile->id],
            'available' => ['required', 'boolean'],
            'start_time' => ['nullable', 'date_format:H:i'],
            'end_time' => ['nullable', 'date_format:H:i', 'after:start_time'],
            'reason' => ['nullable', 'string', 'max:255'],
        ]);
        if ($data['available']) {
            abort_unless(! empty($data['start_time']) && ! empty($data['end_time']), 422, 'An open exception needs working hours.');
        }
        $exception = $profile->availabilityExceptions()->create($data);
        return response()->json(['data' => $exception], 201);
    }

    public function deleteException(Request $request, VeterinaryAvailabilityException $veterinaryAvailabilityException): JsonResponse
    {
        $profile = $this->activeVeterinarian($request);
        abort_unless((int) $veterinaryAvailabilityException->veterinarian_profile_id === (int) $profile->id, 404);
        $veterinaryAvailabilityException->delete();
        return response()->json(['message' => 'Availability exception removed.']);
    }

    public function availableSlots(Request $request, VeterinarianProfile $veterinarianProfile): JsonResponse
    {
        $data = $request->validate([
            'date' => ['required', 'date', 'after_or_equal:today', 'before_or_equal:'.today()->addDays(90)->toDateString()],
            'service_id' => ['required', 'integer'],
        ]);
        abort_unless($veterinarianProfile->status === 'approved' && $veterinarianProfile->subscription_expires_at?->isFuture(), 404);
        $service = $veterinarianProfile->services()->whereKey($data['service_id'])->where('active', true)->firstOrFail();
        $date = Carbon::parse($data['date'])->startOfDay();
        $exception = $veterinarianProfile->availabilityExceptions()->whereDate('exception_date', $date->toDateString())->first();

        if ($exception) {
            if (! $exception->available) return response()->json(['data' => [], 'message' => 'The veterinarian is unavailable on this date.']);
            $start = $exception->start_time;
            $end = $exception->end_time;
        } else {
            $weekly = $veterinarianProfile->availabilities()->where('day_of_week', $date->isoWeekday())->first();
            if (! $weekly || ! $weekly->enabled) return response()->json(['data' => [], 'message' => 'The veterinarian is not working on this day.']);
            $start = $weekly->start_time;
            $end = $weekly->end_time;
        }

        $windowStart = Carbon::parse($date->toDateString().' '.$start);
        $windowEnd = Carbon::parse($date->toDateString().' '.$end);
        $duration = (int) $service->duration_minutes;
        $existing = VeterinaryAppointment::query()
            ->where('veterinarian_profile_id', $veterinarianProfile->id)
            ->whereIn('status', ['pending', 'confirmed'])
            ->whereBetween('scheduled_at', [$windowStart->copy()->subMinutes(480), $windowEnd])
            ->get(['scheduled_at', 'duration_minutes']);

        $slots = [];
        for ($slot = $windowStart->copy(); $slot->copy()->addMinutes($duration)->lte($windowEnd); $slot->addMinutes(30)) {
            if ($slot->lte(now())) continue;
            $slotEnd = $slot->copy()->addMinutes($duration);
            $conflict = $existing->contains(function (VeterinaryAppointment $appointment) use ($slot, $slotEnd): bool {
                $existingStart = Carbon::parse($appointment->scheduled_at);
                $existingEnd = $existingStart->copy()->addMinutes((int) $appointment->duration_minutes);
                return $slot->lt($existingEnd) && $slotEnd->gt($existingStart);
            });
            if (! $conflict) $slots[] = $slot->toIso8601String();
        }

        return response()->json(['data' => $slots, 'service' => [
            'id' => (string) $service->id,
            'name' => $service->name,
            'price' => $service->price,
            'currency' => $service->currency,
            'duration_minutes' => $duration,
        ]]);
    }

    private function activeVeterinarian(Request $request): VeterinarianProfile
    {
        $profile = $request->user()->veterinarianProfile()->firstOrFail();
        abort_unless($profile->status === 'approved' && $profile->subscription_expires_at?->isFuture(), 403, 'An approved veterinarian account with an active subscription is required.');
        return $profile;
    }
}
