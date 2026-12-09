<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('job_requests', function (Blueprint $table) {
            $table->foreignId('client_id')->nullable()->after('job_post_id')
                ->constrained('users')->cascadeOnDelete();
            $table->timestamp('hired_at')->nullable()->after('message');
            $table->timestamp('completed_at')->nullable()->after('hired_at');
            $table->foreignId('job_post_id')->nullable()->change();
        });
    }

    public function down(): void
    {
        $directRequestIds = DB::table('job_requests')
            ->whereNull('job_post_id')
            ->where('type', 'contact')
            ->pluck('id');

        if ($directRequestIds->isNotEmpty()) {
            DB::table('conversations')
                ->whereIn('job_request_id', $directRequestIds)
                ->delete();
            DB::table('worker_reviews')
                ->whereIn('job_request_id', $directRequestIds)
                ->delete();
            DB::table('job_requests')
                ->whereIn('id', $directRequestIds)
                ->delete();
        }

        Schema::table('job_requests', function (Blueprint $table) {
            $table->dropForeign(['client_id']);
            $table->dropColumn(['client_id', 'hired_at', 'completed_at']);
            $table->foreignId('job_post_id')->nullable(false)->change();
        });
    }
};
