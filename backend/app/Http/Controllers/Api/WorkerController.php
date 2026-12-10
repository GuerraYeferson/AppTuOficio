<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\WorkerProfile;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class WorkerController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $hasTradeFilter = $request->filled('trade_id');

        $query = WorkerProfile::with('trades:id,name')
            ->withAvg('reviews', 'rating')
            ->withCount('reviews')
            ->where('is_available', true)
            ->whereHas('user', fn ($q) => $q->where('is_active', true));

        if ($hasTradeFilter) {
            $tradeId = $request->integer('trade_id');
            $query->whereHas('trades', function ($q) use ($tradeId) {
                $q->where('trades.id', $tradeId);
            });
        }

        if ($request->filled('district')) {
            $district = $request->string('district')->toString();

            // Aparece si cubre ese distrito o si cubre "Todo Tacna"
            $query->where(function ($q) use ($district) {
                $q->whereJsonContains('district', $district)
                    ->orWhereJsonContains('district', config('districts.all'));
            });
        }

        if ($request->filled('search')) {
            $search = $request->string('search')->toString();
            $query->where(function ($q) use ($search) {
                $q->where('first_name', 'like', "%{$search}%")
                    ->orWhere('last_name', 'like', "%{$search}%")
                    ->orWhere('other_trades', 'like', "%{$search}%")
                    ->orWhere('district', 'like', "%{$search}%")
                    ->orWhereHas('trades', fn ($trades) => $trades
                        ->where('trades.name', 'like', "%{$search}%"));
            });
        }

        if ($hasTradeFilter) {
            $query
                ->orderByRaw(
                    'CASE WHEN EXISTS (SELECT 1 FROM worker_reviews WHERE worker_reviews.worker_profile_id = worker_profiles.id) THEN 0 ELSE 1 END'
                )
                ->orderByDesc('reviews_avg_rating')
                ->orderByDesc('reviews_count')
                ->orderBy('first_name')
                ->orderBy('last_name');
        } else {
            $query->orderBy('first_name');
        }

        $workers = $query->paginate(10);
        $workers->getCollection()->makeHidden(['phone']);

        return response()->json($workers);
    }

    public function show(int $id): JsonResponse
    {
        $worker = WorkerProfile::with('trades:id,name')
            ->withReviewDetails()
            ->whereHas('user', fn ($q) => $q->where('is_active', true))
            ->find($id);

        if (! $worker) {
            return response()->json(['message' => 'Trabajador no encontrado'], 404);
        }

        $worker->makeHidden(['phone']);

        return response()->json(['worker' => $worker]);
    }
}
