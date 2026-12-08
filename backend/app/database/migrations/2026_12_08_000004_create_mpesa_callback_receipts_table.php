<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('mpesa_callback_receipts', function (Blueprint $table) {
            $table->id();
            $table->string('receipt')->unique();
            $table->string('payment_type', 80);
            $table->unsignedBigInteger('payment_id');
            $table->timestamps();
            $table->index(['payment_type', 'payment_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('mpesa_callback_receipts');
    }
};
