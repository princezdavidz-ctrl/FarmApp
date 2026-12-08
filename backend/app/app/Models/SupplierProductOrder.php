<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class SupplierProductOrder extends Model
{
    use HasFactory;

    protected $fillable = [
        'supplier_profile_id', 'supplier_product_id', 'buyer_id', 'quantity',
        'unit_price', 'currency', 'unit', 'status', 'message',
        'accepted_at', 'completed_at', 'cancelled_at',
    ];

    protected function casts(): array
    {
        return [
            'quantity' => 'integer',
            'unit_price' => 'decimal:2',
            'accepted_at' => 'datetime',
            'completed_at' => 'datetime',
            'cancelled_at' => 'datetime',
        ];
    }

    public function supplierProfile(): BelongsTo
    {
        return $this->belongsTo(SupplierProfile::class);
    }

    public function product(): BelongsTo
    {
        return $this->belongsTo(SupplierProduct::class, 'supplier_product_id');
    }

    public function transportRequest(): \Illuminate\Database\Eloquent\Relations\HasOne
    {
        return $this->hasOne(TransportRequest::class);
    }

    public function payments(): HasMany
    {
        return $this->hasMany(BuyerOrderPayment::class);
    }

    public function buyer(): BelongsTo
    {
        return $this->belongsTo(Buyer::class);
    }
}
