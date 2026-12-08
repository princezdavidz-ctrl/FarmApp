<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class DriverEarningAudit extends Model
{
    protected $fillable = ['driver_earning_id', 'actor_user_id', 'action', 'metadata'];

    protected function casts(): array
    {
        return ['metadata' => 'array'];
    }

    public function earning(): BelongsTo
    {
        return $this->belongsTo(DriverEarning::class, 'driver_earning_id');
    }

    public function actor(): BelongsTo
    {
        return $this->belongsTo(User::class, 'actor_user_id');
    }
}
