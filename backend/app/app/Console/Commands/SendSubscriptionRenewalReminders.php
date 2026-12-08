<?php

namespace App\\Console\\Commands;

use App\\Models\\Farm;
use App\\Models\\FarmNotification;
use Illuminate\\Console\\Command;
use Illuminate\\Support\\Facades\\DB;

class SendSubscriptionRenewalReminders extends Command
{
    protected $signature = 'subscriptions:send-renewal-reminders';

    protected $description = 'Create idempotent in-app reminders for upcoming subscription expiry and grace deadlines.';

    public function handle(): int
    {
        $today = today();

        Farm::query()
            ->whereNotNull('created_by')
            ->whereNotNull('subscription_expires_at')
            ->whereNotNull('subscription_grace_ends_at')
            ->where('account_status', 'active')
            ->whereDate('subscription_grace_ends_at', '>=', $today->toDateString())
            ->chunkById(100, function ($farms) use ($today): void {
                foreach ($farms as $farm) {
                    $expiryDate = $farm->subscription_expires_at->toDateString();
                    $graceDate = $farm->subscription_grace_ends_at->toDateString();
                    $daysToExpiry = $today->diffInDays($farm->subscription_expires_at->copy()->startOfDay(), false);
                    $daysToGraceEnd = $today->diffInDays($farm->subscription_grace_ends_at->copy()->startOfDay(), false);

                    $reminder = match (true) {
                        $daysToExpiry === 7 => ['expiry_7d', 'Subscription renewal in 7 days', 'Your farm subscription expires in 7 days. Renew early to avoid interruption.', '/settings/billing'],
                        $daysToExpiry === 3 => ['expiry_3d', 'Subscription renewal in 3 days', 'Your farm subscription expires in 3 days. Review your plan and payment options.', '/settings/billing'],
                        $daysToExpiry === 1 => ['expiry_1d', 'Subscription expires tomorrow', 'Your farm subscription expires tomorrow. Renew now to keep farm updates available.', '/settings/billing'],
                        $daysToExpiry === 0 => ['expiry_today', 'Subscription expires today', 'Your farm subscription expires today. Renew to avoid entering the grace period.', '/settings/billing'],
                        $daysToExpiry < 0 && $daysToGraceEnd === 3 => ['grace_3d', 'Grace period ends in 3 days', 'Your subscription grace period ends in 3 days. Renew now to restore uninterrupted farm updates.', '/settings/billing'],
                        $daysToExpiry < 0 && $daysToGraceEnd === 1 => ['grace_1d', 'Grace period ends tomorrow', 'Your subscription grace period ends tomorrow. Renew now to avoid restricted farm access.', '/settings/billing'],
                        $daysToExpiry < 0 && $daysToGraceEnd === 0 => ['grace_today', 'Grace period ends today', 'Your subscription grace period ends today. Renew now to restore farm updates.', '/settings/billing'],
                        default => null,
                    };

                    if ($reminder === null) {
                        continue;
                    }

                    [$key, $title, $body, $route] = $reminder;
                    DB::transaction(function () use ($farm, $key, $title, $body, $route, $expiryDate, $graceDate): void {
                        $lockedFarm = Farm::query()->lockForUpdate()->find($farm->id);
                        if ($lockedFarm === null
                            || $lockedFarm->account_status !== 'active'
                            || $lockedFarm->subscription_expires_at?->toDateString() !== $expiryDate
                            || $lockedFarm->subscription_grace_ends_at?->toDateString() !== $graceDate) {
                            return;
                        }

                        $alreadySent = FarmNotification::query()
                            ->where('farm_id', $lockedFarm->id)
                            ->where('recipient_id', $lockedFarm->created_by)
                            ->where('type', 'subscription_renewal_reminder')
                            ->where('related_type', 'subscription_reminder')
                            ->where('related_id', $this->reminderFingerprint($expiryDate, $graceDate, $key))
                            ->exists();

                        if ($alreadySent) {
                            return;
                        }

                        FarmNotification::query()->create([
                            'farm_id' => $lockedFarm->id,
                            'recipient_id' => $lockedFarm->created_by,
                            'type' => 'subscription_renewal_reminder',
                            'title' => $title,
                            'body' => $body,
                            'severity' => str_starts_with($key, 'grace_') || $key === 'expiry_today' ? 'warning' : 'info',
                            'related_type' => 'subscription_reminder',
                            'related_id' => $this->reminderFingerprint($expiryDate, $graceDate, $key),
                            'action_route' => $route,
                        ]);
                    });
                }
            });

        return self::SUCCESS;
    }

    private function reminderFingerprint(string $expiryDate, string $graceDate, string $key): int
    {
        return (int) sprintf('%u', crc32($expiryDate.'|'.$graceDate.'|'.$key));
    }
}
