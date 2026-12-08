<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class SubscriptionPlan extends Model
{
    use HasFactory;

    protected $fillable = [
        'code',
        'name',
        'description',
        'amount',
        'currency',
        'pig_limit',
        'duration_days',
        'grace_period_days',
        'active',
    ];

    protected function casts(): array
    {
        return [
            'amount' => 'decimal:2',
            'pig_limit' => 'integer',
            'duration_days' => 'integer',
            'grace_period_days' => 'integer',
            'active' => 'boolean',
        ];
    }
}