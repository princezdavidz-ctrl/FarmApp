<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasOne;
use Illuminate\Database\Eloquent\Relations\HasMany;

class VeterinaryAppointment extends Model
{
    protected $fillable = [
        'farm_id', 'requester_user_id', 'veterinarian_profile_id', 'animal_type',
        'animal_name', 'service_type', 'reason', 'location', 'scheduled_at',
        'veterinary_service_id', 'service_name_snapshot', 'service_price_snapshot', 'service_currency_snapshot', 'duration_minutes',
        'status', 'consultation_notes', 'diagnosis', 'treatment', 'follow_up_at',
        'reviewed_by', 'reviewed_at', 'completed_at',
    ];

    protected function casts(): array
    {
        return [
            'scheduled_at' => 'datetime',
            'follow_up_at' => 'datetime',
            'reviewed_at' => 'datetime',
            'completed_at' => 'datetime',
            'service_price_snapshot' => 'decimal:2',
            'duration_minutes' => 'integer',
        ];
    }

    public function farm(): BelongsTo
    {
        return $this->belongsTo(Farm::class);
    }

    public function requester(): BelongsTo
    {
        return $this->belongsTo(User::class, 'requester_user_id');
    }

    public function veterinarian(): BelongsTo
    {
        return $this->belongsTo(VeterinarianProfile::class, 'veterinarian_profile_id');
    }

    public function reviewer(): BelongsTo
    {
        return $this->belongsTo(User::class, 'reviewed_by');
    }

    public function medicalRecord(): HasOne
    {
        return $this->hasOne(HealthRecord::class, 'veterinary_appointment_id');
    }

    public function attachments(): HasMany
    {
        return $this->hasMany(VeterinaryAppointmentAttachment::class, 'veterinary_appointment_id');
    }

    public function payments(): HasMany
    {
        return $this->hasMany(VeterinaryAppointmentPayment::class, 'veterinary_appointment_id');
    }
}
