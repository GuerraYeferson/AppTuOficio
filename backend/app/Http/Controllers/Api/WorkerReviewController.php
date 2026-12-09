<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\JobRequest;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class WorkerReviewController extends Controller
{
    public function store(Request $request, int $jobRequestId): JsonResponse
    {
        if (! $request->user()->isClient()) {
            return response()->json(['message' => 'Solo los clientes pueden calificar.'], 403);
        }

        $data = $request->validate([
            'rating' => ['required', 'integer', 'between:1,5'],
            'comment' => ['nullable', 'string', 'max:1000'],
        ]);

        $result = DB::transaction(function () use ($request, $jobRequestId, $data) {
            $jobRequest = JobRequest::query()->lockForUpdate()->find($jobRequestId);
            if (! $jobRequest) {
                return ['error' => 'No se encontró la contratación.', 'status' => 404];
            }

            $jobPost = $jobRequest->jobPost()->first();
            $isDirectContact = $jobRequest->type === 'contact'
                && $jobRequest->client_id === $request->user()->id;
            $isPostContract = $jobPost
                && $jobPost->user_id === $request->user()->id
                && $jobRequest->status === 'accepted';
            if (! $isDirectContact && ! $isPostContract) {
                return ['error' => 'No puedes calificar esta contratación.', 'status' => 403];
            }
            if ($isDirectContact
                ? ($jobRequest->status !== 'completed' || $jobRequest->completed_at === null)
                : $jobPost->status !== 'closed') {
                return ['error' => 'Podrás calificar cuando marques el trabajo como terminado.', 'status' => 409];
            }
            if ($jobRequest->workerReview()->exists()) {
                return ['error' => 'Esta contratación ya fue calificada.', 'status' => 409];
            }

            $review = $jobRequest->workerReview()->create([
                'worker_profile_id' => $jobRequest->worker_profile_id,
                'client_id' => $request->user()->id,
                'rating' => $data['rating'],
                'comment' => isset($data['comment']) ? trim($data['comment']) : null,
            ]);

            return ['review' => $review];
        });

        if (isset($result['error'])) {
            return response()->json(['message' => $result['error']], $result['status']);
        }

        return response()->json([
            'message' => 'Gracias por calificar al trabajador.',
            'review' => $result['review'],
        ], 201);
    }
}
