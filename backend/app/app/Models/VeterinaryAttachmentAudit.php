<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class VeterinaryAttachmentAudit extends Model
{
    protected $fillable = [
        'farm_id',
        'veterinary_appointment_id',
        'attachment_id',
        'actor_user_id',
        'action',
        'metadata',
    ];

    protected function casts(): array
    {
        return ['metadata' => 'array'];
    }

    public function attachment(): BelongsTo
    {
        return $this->belongsTo(VeterinaryAppointmentAttachment::class, 'attachment_id');
    }

    public function actor(): BelongsTo
    {
        return $this->belongsTo(User::class, 'actor_user_id');
    }
}
