<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class BuyerOrderPayment extends Model
{
    protected $fillable = [
        'supplier_product_order_id', 'buyer_user_id', 'amount', 'currency', 'phone',
        'status', 'merchant_request_id', 'checkout_request_id', 'mpesa_receipt',
        'result_description', 'paid_at',
    ];

    protected function casts(): array
    {
        return ['amount' => 'decimal:2', 'paid_at' => 'datetime'];
    }

    public function supplierProductOrder(): BelongsTo
    {
        return $this->belongsTo(SupplierProductOrder::class);
    }

    public function buyer(): BelongsTo
    {
        return $this->belongsTo(User::class, 'buyer_user_id');
    }
}
