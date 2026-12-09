<?php

namespace App\Notifications;

use App\Models\User;
use App\Services\Notifications\OtpEmailSender;
use InvalidArgumentException;

class ResendOtpChannel
{
    public function __construct(private readonly OtpEmailSender $sender)
    {
    }

    public function send(object $notifiable, LoginOtpNotification $notification): void
    {
        if (! $notifiable instanceof User) {
            throw new InvalidArgumentException('OTP email notifications require a user recipient.');
        }

        $this->sender->send($notifiable, $notification->code());
    }
}
