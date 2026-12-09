<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class VeterinaryAvailability extends Model
{
    protected $fillable = ['veterinarian_profile_id', 'day_of_week', 'start_time', 'end_time', 'enabled'];

    protected function casts(): array
    {
        return ['day_of_week' => 'integer', 'enabled' => 'boolean'];
    }

    public function veterinarian(): BelongsTo
    {
        return $this->belongsTo(VeterinarianProfile::class, 'veterinarian_profile_id');
    }
}
