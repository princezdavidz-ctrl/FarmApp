<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('pig_inquiries', function (Blueprint $table): void {
            $table->decimal('unit_price', 12, 2)->nullable()->after('quantity');
            $table->char('currency', 3)->nullable()->after('unit_price');
        });
    }

    public function down(): void
    {
        Schema::table('pig_inquiries', function (Blueprint $table): void {
            $table->dropColumn(['unit_price', 'currency']);
        });
    }
};
