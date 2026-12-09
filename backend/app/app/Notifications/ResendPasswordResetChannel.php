<?php

namespace App\Notifications;

use App\Models\User;
use Illuminate\Support\Facades\Http;
use InvalidArgumentException;
use RuntimeException;

class ResendPasswordResetChannel
{
    public function send(object $notifiable, PasswordResetNotification $notification): void
    {
        if (! $notifiable instanceof User) {
            throw new InvalidArgumentException('Password reset notifications require a user recipient.');
        }

        $apiKey = trim((string) config('services.resend.key'));
        $fromAddress = trim((string) config('mail.from.address'));
        $fromName = trim((string) config('mail.from.name', 'Agricore'));
        $resetBaseUrl = rtrim((string) config('services.password_reset.frontend_url'), '/');

        if ($apiKey === '' || ! filter_var($fromAddress, FILTER_VALIDATE_EMAIL)) {
            throw new RuntimeException('Password reset email delivery is not configured.');
        }

        if (! filter_var($resetBaseUrl, FILTER_VALIDATE_URL)
            || ! in_array(parse_url($resetBaseUrl, PHP_URL_SCHEME), ['https'], true)) {
            throw new RuntimeException('The secure password reset URL is not configured.');
        }

        $resetPath = str_ends_with($resetBaseUrl, '/reset-password')
            ? $resetBaseUrl
            : $resetBaseUrl.'/reset-password';
        $resetUrl = $resetPath.'?'.http_build_query([
            'token' => $notification->token,
            'email' => $notifiable->getEmailForPasswordReset(),
        ], '', '&', PHP_QUERY_RFC3986);
        $expiresIn = (int) config(
            'auth.passwords.'.config('auth.defaults.passwords').'.expire',
            60,
        );

        $response = Http::acceptJson()
            ->withToken($apiKey)
            ->connectTimeout(3)
            ->timeout(10)
            ->post('https://api.resend.com/emails', [
                'from' => $fromName.' <'.$fromAddress.'>',
                'to' => [$notifiable->getEmailForPasswordReset()],
                'subject' => 'Reset your Agricore password',
                'text' => "Hello {$notifiable->name},\n\n"
                    ."We received a request to reset your Agricore password.\n"
                    ."Use this secure link to choose a new password:\n{$resetUrl}\n\n"
                    ."This link expires in {$expiresIn} minutes. If you did not request it, ignore this email.",
            ]);

        if ($response->failed()) {
            throw new RuntimeException('The email provider could not accept the password reset message.');
        }
    }
}
