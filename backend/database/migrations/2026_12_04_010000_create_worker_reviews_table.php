<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('worker_reviews', function (Blueprint $table) {
            $table->id();
            $table->foreignId('job_request_id')->unique()->constrained()->cascadeOnDelete();
            $table->foreignId('worker_profile_id')->constrained()->cascadeOnDelete();
            $table->foreignId('client_id')->constrained('users')->cascadeOnDelete();
            $table->unsignedTinyInteger('rating');
            $table->text('comment')->nullable();
            $table->timestamps();
            $table->index(['worker_profile_id', 'rating']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('worker_reviews');
    }
};
