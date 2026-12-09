<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class VeterinaryAvailabilityException extends Model
{
    protected $fillable = ['veterinarian_profile_id', 'exception_date', 'available', 'start_time', 'end_time', 'reason'];

    protected function casts(): array
    {
        return ['exception_date' => 'date', 'available' => 'boolean'];
    }

    public function veterinarian(): BelongsTo
    {
        return $this->belongsTo(VeterinarianProfile::class, 'veterinarian_profile_id');
    }
}
