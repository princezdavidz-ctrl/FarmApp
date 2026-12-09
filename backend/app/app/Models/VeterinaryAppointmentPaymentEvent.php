<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class VeterinaryAppointmentPaymentEvent extends Model
{
    protected $fillable = [
        'veterinary_appointment_payment_id', 'actor_user_id', 'event', 'metadata',
    ];

    protected function casts(): array
    {
        return ['metadata' => 'array'];
    }

    public function payment(): BelongsTo
    {
        return $this->belongsTo(VeterinaryAppointmentPayment::class, 'veterinary_appointment_payment_id');
    }

    public function actor(): BelongsTo
    {
        return $this->belongsTo(User::class, 'actor_user_id');
    }
}
