<?php

namespace App\\Console\\Commands;

use App\\Models\\FarmNotification;
use App\\Models\\VeterinaryAppointment;
use Illuminate\\Console\\Command;
use Illuminate\\Support\\Carbon;
use Illuminate\\Support\\Facades\\DB;

class SendVeterinaryAppointmentReminders extends Command
{
    protected $signature = 'veterinary:send-appointment-reminders';

    protected $description = 'Create due in-app reminders for farmers and veterinarians before appointments.';

    public function handle(): int
    {
        $now = now();
        $windows = [
            '24h' => [$now->copy()->addHours(23)->addMinutes(45), $now->copy()->addHours(24)],
            '2h' => [$now->copy()->addHours(1)->addMinutes(45), $now->copy()->addHours(2)],
        ];

        foreach ($windows as $stage => [$from, $to]) {
            VeterinaryAppointment::query()
                ->with(['requester:id,name', 'veterinarian.user:id,name'])
                ->whereIn('status', ['pending', 'confirmed'])
                ->whereBetween('scheduled_at', [$from, $to])
                ->orderBy('id')
                ->chunkById(100, function ($appointments) use ($stage): void {
                    foreach ($appointments as $appointment) {
                        DB::transaction(function () use ($appointment, $stage): void {
                            $locked = VeterinaryAppointment::query()
                                ->with(['requester:id,name', 'veterinarian.user:id,name'])
                                ->lockForUpdate()
                                ->find($appointment->id);

                            if ($locked === null || ! in_array($locked->status, ['pending', 'confirmed'], true)) {
                                return;
                            }

                            $recipients = array_values(array_unique(array_filter([
                                $locked->requester_user_id,
                                $locked->veterinarian?->user_id,
                            ])));

                            $scheduled = Carbon::parse($locked->scheduled_at)->timezone(config('app.timezone'));
                            $stageLabel = $stage === '24h' ? 'tomorrow' : 'in about two hours';
                            $statusLabel = $locked->status === 'pending' ? 'awaiting veterinarian confirmation' : 'confirmed';
                            $details = trim(($locked->service_name_snapshot ?: $locked->service_type).' · '.$locked->animal_type.' · '.$scheduled->format('D, d M Y H:i'));

                            foreach ($recipients as $recipientId) {
                                $relatedType = 'veterinary_appointment_reminder_'.$stage;
                                $exists = FarmNotification::query()
                                    ->where('farm_id', $locked->farm_id)
                                    ->where('recipient_id', $recipientId)
                                    ->where('type', 'veterinary_appointment_reminder')
                                    ->where('related_type', $relatedType)
                                    ->where('related_id', $locked->id)
                                    ->exists();

                                if ($exists) {
                                    continue;
                                }

                                FarmNotification::query()->create([
                                    'farm_id' => $locked->farm_id,
                                    'recipient_id' => $recipientId,
                                    'type' => 'veterinary_appointment_reminder',
                                    'title' => 'Veterinary appointment reminder',
                                    'body' => 'Your veterinary appointment is '.$stageLabel.' ('.$statusLabel.'). '.$details,
                                    'severity' => 'info',
                                    'related_type' => $relatedType,
                                    'related_id' => $locked->id,
                                    'action_route' => '/veterinary',
                                ]);
                            }
                        });
                    }
                });
        }

        return self::SUCCESS;
    }
}
