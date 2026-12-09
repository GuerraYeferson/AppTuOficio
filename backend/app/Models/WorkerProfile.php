<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\Relations\HasMany;

class WorkerProfile extends Model
{
    protected $fillable = [
        'user_id',
        'first_name',
        'last_name',
        'phone',
        'district',
        'description',
        'years_experience',
        'is_available',
        'other_trades',
    ];

    protected function casts(): array
    {
        return [
            'is_available' => 'boolean',
            'years_experience' => 'integer',
            'district' => 'array',
        ];
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function trades(): BelongsToMany
    {
        return $this->belongsToMany(Trade::class, 'worker_trades');
    }

    public function reviews(): HasMany
    {
        return $this->hasMany(WorkerReview::class);
    }

    public function scopeWithReviewDetails(Builder $query): Builder
    {
        return $query
            ->with([
                'reviews' => fn ($reviews) => $reviews
                    ->select('id', 'worker_profile_id', 'client_id', 'rating', 'comment', 'created_at')
                    ->latest(),
                'reviews.client:id,name',
                'reviews.client.clientProfile:id,user_id,first_name,last_name',
            ])
            ->withAvg('reviews', 'rating')
            ->withCount('reviews');
    }
}