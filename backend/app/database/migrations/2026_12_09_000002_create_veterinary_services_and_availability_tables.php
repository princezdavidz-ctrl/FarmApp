<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('veterinary_services', function (Blueprint $table) {
            $table->id();
            $table->foreignId('veterinarian_profile_id')->constrained('veterinarian_profiles')->cascadeOnDelete();
            $table->string('name', 150);
            $table->text('description')->nullable();
            $table->decimal('price', 12, 2);
            $table->string('currency', 3)->default('KES');
            $table->unsignedSmallInteger('duration_minutes')->default(60);
            $table->boolean('active')->default(true);
            $table->timestamps();
            $table->index(['veterinarian_profile_id', 'active']);
        });

        Schema::create('veterinary_availabilities', function (Blueprint $table) {
            $table->id();
            $table->foreignId('veterinarian_profile_id')->constrained('veterinarian_profiles')->cascadeOnDelete();
            $table->unsignedTinyInteger('day_of_week');
            $table->time('start_time')->nullable();
            $table->time('end_time')->nullable();
            $table->boolean('enabled')->default(false);
            $table->timestamps();
            $table->unique(['veterinarian_profile_id', 'day_of_week'], 'vet_availability_profile_day_unique');
        });

        Schema::create('veterinary_availability_exceptions', function (Blueprint $table) {
            $table->id();
            $table->foreignId('veterinarian_profile_id')->constrained('veterinarian_profiles')->cascadeOnDelete();
            $table->date('exception_date');
            $table->boolean('available')->default(false);
            $table->time('start_time')->nullable();
            $table->time('end_time')->nullable();
            $table->string('reason', 255)->nullable();
            $table->timestamps();
            $table->unique(['veterinarian_profile_id', 'exception_date'], 'vet_availability_exception_unique');
        });

        Schema::table('veterinary_appointments', function (Blueprint $table) {
            $table->foreignId('veterinary_service_id')->nullable()->after('veterinarian_profile_id')->constrained('veterinary_services')->nullOnDelete();
            $table->string('service_name_snapshot', 150)->nullable();
            $table->decimal('service_price_snapshot', 12, 2)->nullable();
            $table->string('service_currency_snapshot', 3)->nullable();
            $table->unsignedSmallInteger('duration_minutes')->default(60);
        });
    }

    public function down(): void
    {
        Schema::table('veterinary_appointments', function (Blueprint $table) {
            $table->dropConstrainedForeignId('veterinary_service_id');
            $table->dropColumn(['service_name_snapshot', 'service_price_snapshot', 'service_currency_snapshot', 'duration_minutes']);
        });
        Schema::dropIfExists('veterinary_availability_exceptions');
        Schema::dropIfExists('veterinary_availabilities');
        Schema::dropIfExists('veterinary_services');
    }
};
