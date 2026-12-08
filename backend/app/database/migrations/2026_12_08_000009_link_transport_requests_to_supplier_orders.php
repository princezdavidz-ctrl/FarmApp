<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('transport_requests', function (Blueprint $table): void {
            $table->foreignId('supplier_product_order_id')
                ->nullable()
                ->unique()
                ->after('pig_inquiry_id')
                ->constrained('supplier_product_orders')
                ->nullOnDelete();
        });
    }

    public function down(): void
    {
        Schema::table('transport_requests', function (Blueprint $table): void {
            $table->dropConstrainedForeignId('supplier_product_order_id');
        });
    }
};
