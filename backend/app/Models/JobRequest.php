<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasOne;

class JobRequest extends Model
{
    protected $fillable = [
        'job_post_id',
        'client_id',
        'worker_profile_id',
        'type',
        'status',
        'message',
        'hired_at',
        'completed_at',
    ];

    protected function casts(): array
    {
        return [
            'hired_at' => 'datetime',
            'completed_at' => 'datetime',
        ];
    }

    public function jobPost(): BelongsTo
    {
        return $this->belongsTo(JobPost::class);
    }

    public function client(): BelongsTo
    {
        return $this->belongsTo(User::class, 'client_id');
    }

    public function workerProfile(): BelongsTo
    {
        return $this->belongsTo(WorkerProfile::class);
    }

    public function conversation(): HasOne
    {
        return $this->hasOne(Conversation::class);
    }

    public function workerReview(): HasOne
    {
        return $this->hasOne(WorkerReview::class);
    }
}
