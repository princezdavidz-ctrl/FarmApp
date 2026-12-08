<?php

namespace App\\Models;

use Illuminate\\Database\\Eloquent\\Model;

class MpesaCallbackEvent extends Model
{
    protected $fillable = [
        'event_type',
        'outcome',
        'payment_type',
        'payment_id',
        'checkout_request_id',
        'provider_result_code',
        'receipt_reference',
        'message',
    ];

    protected function casts(): array
    {
        return [
            'payment_id' => 'integer',
            'provider_result_code' => 'integer',
        ];
    }
}
