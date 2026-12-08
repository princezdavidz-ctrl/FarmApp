<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('buyer_order_payments', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('supplier_product_order_id')->constrained()->restrictOnDelete();
            $table->foreignId('buyer_user_id')->constrained('users')->restrictOnDelete();
            $table->decimal('amount', 12, 2);
            $table->char('currency', 3)->default('KES');
            $table->string('phone', 20);
            $table->string('status', 20)->default('pending');
            $table->string('merchant_request_id')->nullable()->index();
            $table->string('checkout_request_id')->nullable()->unique();
            $table->string('mpesa_receipt', 40)->nullable()->unique();
            $table->text('result_description')->nullable();
            $table->timestamp('paid_at')->nullable();
            $table->timestamps();
            $table->index(['supplier_product_order_id', 'status']);
            $table->index(['buyer_user_id', 'created_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('buyer_order_payments');
    }
};
