<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class VeterinaryService extends Model
{
    protected $fillable = ['veterinarian_profile_id', 'name', 'description', 'price', 'currency', 'duration_minutes', 'active'];

    protected function casts(): array
    {
        return ['price' => 'decimal:2', 'duration_minutes' => 'integer', 'active' => 'boolean'];
    }

    public function veterinarian(): BelongsTo
    {
        return $this->belongsTo(VeterinarianProfile::class, 'veterinarian_profile_id');
    }
}
