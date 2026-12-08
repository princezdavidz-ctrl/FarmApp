<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('supplier_product_orders', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('supplier_profile_id')->constrained()->cascadeOnDelete();
            $table->foreignId('supplier_product_id')->constrained()->restrictOnDelete();
            $table->foreignId('buyer_id')->constrained()->cascadeOnDelete();
            $table->unsignedInteger('quantity');
            $table->decimal('unit_price', 12, 2);
            $table->char('currency', 3)->default('KES');
            $table->string('unit', 50);
            $table->string('status', 30)->default('pending');
            $table->text('message')->nullable();
            $table->timestamp('accepted_at')->nullable();
            $table->timestamp('completed_at')->nullable();
            $table->timestamp('cancelled_at')->nullable();
            $table->timestamps();
            $table->index(['buyer_id', 'created_at']);
            $table->index(['supplier_profile_id', 'status', 'created_at'], 'supplier_orders_queue_idx');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('supplier_product_orders');
    }
};
