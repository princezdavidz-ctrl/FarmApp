<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\SoftDeletes;

class VeterinaryAppointmentAttachment extends Model
{
    use SoftDeletes;

    protected $fillable = [
        'farm_id',
        'veterinary_appointment_id',
        'health_record_id',
        'uploaded_by',
        'disk',
        'storage_path',
        'original_name',
        'mime_type',
        'size_bytes',
        'sha256',
        'category',
        'description',
    ];

    protected function casts(): array
    {
        return ['size_bytes' => 'integer'];
    }

    public function appointment(): BelongsTo
    {
        return $this->belongsTo(VeterinaryAppointment::class, 'veterinary_appointment_id');
    }

    public function healthRecord(): BelongsTo
    {
        return $this->belongsTo(HealthRecord::class);
    }

    public function uploader(): BelongsTo
    {
        return $this->belongsTo(User::class, 'uploaded_by');
    }
}
