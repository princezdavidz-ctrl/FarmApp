<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('farms', function (Blueprint $table): void {
            $table->string('account_type', 20)->default('individual');
            $table->string('organization_name')->nullable();
            $table->string('organization_registration_number', 100)->nullable();
            $table->string('organization_type', 40)->nullable();
        });
    }

    public function down(): void
    {
        Schema::table('farms', function (Blueprint $table): void {
            $table->dropColumn([
                'account_type',
                'organization_name',
                'organization_registration_number',
                'organization_type',
            ]);
        });
    }
};
