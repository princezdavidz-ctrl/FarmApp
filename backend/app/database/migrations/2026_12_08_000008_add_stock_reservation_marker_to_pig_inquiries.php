<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('pig_inquiries', function (Blueprint $table): void {
            $table->timestamp('stock_reserved_at')->nullable()->after('status');
        });
    }

    public function down(): void
    {
        Schema::table('pig_inquiries', function (Blueprint $table): void {
            $table->dropColumn('stock_reserved_at');
        });
    }
};
