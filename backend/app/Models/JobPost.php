<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Support\Facades\Storage;

class JobPost extends Model
{
    protected $fillable = [
        'user_id',
        'trade_id',
        'other_trade',
        'title',
        'description',
        'budget',
        'district',
        'location_link',
        'urgency',
        'desired_date',
        'status',
    ];

    protected function casts(): array
    {
        return [
            'budget' => 'decimal:2',
            'desired_date' => 'date',
        ];
    }

    protected static function booted(): void
    {
        static::deleting(function (JobPost $jobPost) {
            Storage::disk('local')->delete($jobPost->photos()->pluck('path')->all());
        });
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function trade(): BelongsTo
    {
        return $this->belongsTo(Trade::class);
    }

    public function photos(): HasMany
    {
        return $this->hasMany(JobPostPhoto::class);
    }
}