<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class VeterinaryAppointmentPayment extends Model
{
    protected $fillable = [
        'veterinary_appointment_id', 'farm_id', 'veterinarian_profile_id', 'payer_user_id',
        'service_name_snapshot', 'clinic_name_snapshot', 'farm_name_snapshot', 'provider_name_snapshot',
        'amount', 'currency', 'phone', 'status', 'merchant_request_id', 'checkout_request_id',
        'mpesa_receipt', 'result_description', 'paid_at', 'invoice_number',
        'refund_status', 'refund_reason', 'refund_requested_at', 'refund_review_note',
        'refund_reviewed_by', 'refund_reviewed_at', 'refund_amount', 'refund_external_reference',
        'refund_notes', 'refunded_by', 'refunded_at',
    ];

    protected function casts(): array
    {
        return [
            'amount' => 'decimal:2',
            'refund_amount' => 'decimal:2',
            'paid_at' => 'datetime',
            'refund_requested_at' => 'datetime',
            'refund_reviewed_at' => 'datetime',
            'refunded_at' => 'datetime',
        ];
    }

    public function appointment(): BelongsTo
    {
        return $this->belongsTo(VeterinaryAppointment::class, 'veterinary_appointment_id');
    }

    public function farm(): BelongsTo
    {
        return $this->belongsTo(Farm::class);
    }

    public function veterinarian(): BelongsTo
    {
        return $this->belongsTo(VeterinarianProfile::class, 'veterinarian_profile_id');
    }

    public function payer(): BelongsTo
    {
        return $this->belongsTo(User::class, 'payer_user_id');
    }

    public function refundReviewer(): BelongsTo
    {
        return $this->belongsTo(User::class, 'refund_reviewed_by');
    }

    public function refundedBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'refunded_by');
    }

    public function events(): HasMany
    {
        return $this->hasMany(VeterinaryAppointmentPaymentEvent::class, 'veterinary_appointment_payment_id');
    }
}
