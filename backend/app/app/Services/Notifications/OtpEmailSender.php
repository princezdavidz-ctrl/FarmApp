<?php

namespace App\Services\Notifications;

use App\Models\User;
use Illuminate\Support\Facades\Http;
use RuntimeException;

class OtpEmailSender
{
    public function send(User $user, string $code): void
    {
        $apiKey = trim((string) config('services.resend.key'));
        $fromAddress = trim((string) config('mail.from.address'));
        $fromName = trim((string) config('mail.from.name', 'Agricore'));

        if ($apiKey === '' || ! filter_var($fromAddress, FILTER_VALIDATE_EMAIL)) {
            throw new RuntimeException('OTP email delivery is not configured.');
        }

        $response = Http::acceptJson()
            ->withToken($apiKey)
            ->connectTimeout(3)
            ->timeout(10)
            ->post('https://api.resend.com/emails', [
                'from' => $fromName.' <'.$fromAddress.'>',
                'to' => [$user->email],
                'subject' => 'Your Agricore verification code',
                'text' => "Your Agricore verification code is: {$code}\n\n"
                    ."This code expires in 10 minutes. If you did not request it, you can ignore this email.",
            ]);

        if ($response->failed()) {
            throw new RuntimeException('The email provider could not accept the OTP message.');
        }
    }
}
