<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\JobPost;
use App\Models\JobRequest;
use App\Models\WorkerProfile;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class JobRequestController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $user = $request->user();
        $folder = $request->query('folder', 'received');
        if (! in_array($folder, ['received', 'sent'], true)) {
            return response()->json(['message' => 'La bandeja solicitada no es válida.'], 422);
        }

        $query = JobRequest::query()
            ->with([
                'jobPost:id,user_id,title,district,status,budget,trade_id,other_trade',
                'jobPost.trade:id,name',
                'jobPost.user.clientProfile:id,user_id,first_name,last_name',
                'client:id,name',
                'client.clientProfile:id,user_id,first_name,last_name',
                'workerProfile' => fn ($profile) => $profile
                    ->select('id', 'user_id', 'first_name', 'last_name', 'years_experience')
                    ->withAvg('reviews', 'rating')
                    ->withCount('reviews'),
                'workerProfile.user:id,name',
                'workerReview:id,job_request_id,rating,comment',
                'conversation:id,job_request_id',
            ]);

        if ($user->isClient()) {
            if ($folder === 'received') {
                $query->where('type', 'application')
                    ->whereHas('jobPost', fn (Builder $posts) => $posts
                        ->where('user_id', $user->id));
            } else {
                $query->where(function (Builder $requests) use ($user) {
                    $requests->where(function (Builder $invitations) use ($user) {
                        $invitations->where('type', 'invitation')
                            ->whereHas('jobPost', fn (Builder $posts) => $posts
                                ->where('user_id', $user->id));
                    })->orWhere(function (Builder $contacts) use ($user) {
                        $contacts->where('type', 'contact')
                            ->where('client_id', $user->id);
                    });
                });
            }
        } elseif ($user->isWorker()) {
            $profileId = $user->workerProfile()->value('id');
            if ($profileId === null) {
                return response()->json(['data' => []]);
            }

            $query->where('worker_profile_id', $profileId);
            if ($folder === 'received') {
                $query->whereIn('type', ['invitation', 'contact']);
            } else {
                $query->where('type', 'application');
            }
        } else {
            return response()->json(['message' => 'No tienes acceso a las solicitudes.'], 403);
        }

        return response()->json($query->latest()->paginate(20));
    }

    public function apply(Request $request, int $jobPostId): JsonResponse
    {
        if (! $request->user()->isWorker()) {
            return response()->json(['message' => 'Solo los trabajadores pueden postularse.'], 403);
        }

        $data = $request->validate([
            'message' => ['nullable', 'string', 'max:1000'],
        ]);
        $profile = $request->user()->workerProfile;
        if (! $profile) {
            return response()->json(['message' => 'Completa tu perfil antes de postularte.'], 403);
        }
        if (! $profile->is_available) {
            return response()->json(['message' => 'Activa tu disponibilidad antes de postularte.'], 403);
        }

        $post = JobPost::with('user')->find($jobPostId);
        if (! $post || $post->status !== 'open' || $post->is_blocked || ! $post->user?->is_active) {
            return response()->json(['message' => 'Este anuncio ya no está disponible.'], 409);
        }

        $result = DB::transaction(function () use ($post, $profile, $data) {
            $lockedPost = JobPost::query()->lockForUpdate()->find($post->id);
            if (! $lockedPost || $lockedPost->status !== 'open' || $lockedPost->is_blocked) {
                return null;
            }

            $jobRequest = JobRequest::firstOrNew([
                'job_post_id' => $lockedPost->id,
                'worker_profile_id' => $profile->id,
            ]);
            if ($jobRequest->exists && in_array($jobRequest->status, ['pending', 'accepted'], true)) {
                return ['request' => $jobRequest, 'created' => false];
            }

            $jobRequest->fill([
                'type' => 'application',
                'status' => 'pending',
                'message' => $data['message'] ?? null,
            ])->save();

            return ['request' => $jobRequest, 'created' => true];
        });

        if ($result === null) {
            return response()->json(['message' => 'Este anuncio ya no está disponible.'], 409);
        }
        if (! $result['created']) {
            $message = $result['request']->type === 'application'
                ? 'Ya tienes una postulación activa para este anuncio.'
                : 'Ya enviaste una invitación a este trabajador para el anuncio.';

            return response()->json(['message' => $message], 409);
        }

        return response()->json([
            'message' => 'Tu postulación fue enviada.',
            'job_request' => $result['request'],
        ], 201);
    }

    public function invite(Request $request, int $workerProfileId): JsonResponse
    {
        if (! $request->user()->isClient()) {
            return response()->json(['message' => 'Solo los clientes pueden invitar trabajadores.'], 403);
        }

        $data = $request->validate([
            'job_post_id' => ['required', 'integer', 'exists:job_posts,id'],
            'message' => ['nullable', 'string', 'max:1000'],
        ]);

        $post = JobPost::query()
            ->where('user_id', $request->user()->id)
            ->where('status', 'open')
            ->where('is_blocked', false)
            ->find($data['job_post_id']);
        if (! $post) {
            return response()->json(['message' => 'Selecciona uno de tus anuncios abiertos.'], 422);
        }

        $worker = WorkerProfile::query()
            ->where('is_available', true)
            ->whereHas('user', fn (Builder $users) => $users->where('is_active', true))
            ->find($workerProfileId);
        if (! $worker) {
            return response()->json(['message' => 'Este trabajador no está disponible.'], 409);
        }

        $result = DB::transaction(function () use ($post, $worker, $data) {
            $lockedPost = JobPost::query()->lockForUpdate()->find($post->id);
            if (! $lockedPost || $lockedPost->status !== 'open' || $lockedPost->is_blocked) {
                return null;
            }

            $jobRequest = JobRequest::firstOrNew([
                'job_post_id' => $lockedPost->id,
                'worker_profile_id' => $worker->id,
            ]);
            if ($jobRequest->exists && in_array($jobRequest->status, ['pending', 'accepted'], true)) {
                return ['request' => $jobRequest, 'created' => false];
            }

            $jobRequest->fill([
                'type' => 'invitation',
                'status' => 'pending',
                'message' => $data['message'] ?? null,
            ])->save();

            return ['request' => $jobRequest, 'created' => true];
        });

        if ($result === null) {
            return response()->json(['message' => 'Este anuncio ya no está disponible.'], 409);
        }
        if (! $result['created']) {
            $message = $result['request']->type === 'invitation'
                ? 'Ya enviaste una invitación a este trabajador para el anuncio.'
                : 'Este trabajador ya postuló al anuncio.';

            return response()->json(['message' => $message], 409);
        }

        return response()->json([
            'message' => 'La invitación fue enviada.',
            'job_request' => $result['request'],
        ], 201);
    }

    public function contact(Request $request, int $workerProfileId): JsonResponse
    {
        if (! $request->user()->isClient()) {
            return response()->json(['message' => 'Solo los clientes pueden contactar trabajadores.'], 403);
        }

        $data = $request->validate([
            'message' => ['required', 'string', 'min:10', 'max:1000'],
        ]);

        $result = DB::transaction(function () use ($request, $workerProfileId, $data) {
            $worker = WorkerProfile::query()
                ->where('is_available', true)
                ->whereHas('user', fn (Builder $users) => $users->where('is_active', true))
                ->lockForUpdate()
                ->find($workerProfileId);
            if (! $worker) {
                return ['error' => 'Este trabajador no está disponible.', 'status' => 409];
            }

            $existing = JobRequest::query()
                ->whereNull('job_post_id')
                ->where('client_id', $request->user()->id)
                ->where('worker_profile_id', $worker->id)
                ->where('type', 'contact')
                ->whereIn('status', ['pending', 'accepted'])
                ->first();
            if ($existing) {
                return ['error' => 'Ya tienes un contacto activo con este trabajador.', 'status' => 409];
            }

            $jobRequest = JobRequest::create([
                'client_id' => $request->user()->id,
                'worker_profile_id' => $worker->id,
                'type' => 'contact',
                'status' => 'pending',
                'message' => trim($data['message']),
            ]);

            return ['request' => $jobRequest];
        });

        if (isset($result['error'])) {
            return response()->json(['message' => $result['error']], $result['status']);
        }

        return response()->json([
            'message' => 'Tu solicitud de contacto fue enviada.',
            'job_request' => $result['request'],
        ], 201);
    }

    public function respond(Request $request, int $id): JsonResponse
    {
        $data = $request->validate([
            'action' => ['required', 'in:accept,reject,cancel'],
        ]);

        $result = DB::transaction(function () use ($request, $id, $data) {
            $requestSnapshot = JobRequest::find($id);
            if (! $requestSnapshot) {
                return ['error' => 'No se encontró la solicitud.', 'status' => 404];
            }

            $jobPost = $requestSnapshot->job_post_id === null
                ? null
                : JobPost::query()->lockForUpdate()->find($requestSnapshot->job_post_id);
            $jobRequest = JobRequest::query()->lockForUpdate()->find($id);
            if (! $jobRequest || $jobRequest->job_post_id !== $requestSnapshot->job_post_id) {
                return ['error' => 'No se encontró la solicitud.', 'status' => 404];
            }
            $profile = WorkerProfile::find($jobRequest->worker_profile_id);
            $user = $request->user();
            $isDirectContact = $jobRequest->type === 'contact'
                && $jobRequest->job_post_id === null;
            $isResponder = $isDirectContact
                ? $user->isWorker() && $profile?->user_id === $user->id
                : ($jobRequest->type === 'application'
                    ? $user->isClient() && $jobPost?->user_id === $user->id
                    : $user->isWorker() && $profile?->user_id === $user->id);
            $isSender = $isDirectContact
                ? $user->isClient() && $jobRequest->client_id === $user->id
                : ($jobRequest->type === 'application'
                    ? $user->isWorker() && $profile?->user_id === $user->id
                    : $user->isClient() && $jobPost?->user_id === $user->id);

            if (($data['action'] === 'cancel' && ! $isSender)
                || ($data['action'] !== 'cancel' && ! $isResponder)) {
                return ['error' => 'No tienes permiso para responder esta solicitud.', 'status' => 403];
            }
            if ($jobRequest->status !== 'pending') {
                return ['error' => 'Esta solicitud ya fue atendida.', 'status' => 409];
            }
            if ($data['action'] === 'accept'
                && ! $isDirectContact
                && (! $jobPost || $jobPost->status !== 'open' || $jobPost->is_blocked)) {
                return ['error' => 'El anuncio ya no está disponible.', 'status' => 409];
            }

            $newStatus = match ($data['action']) {
                'accept' => 'accepted',
                'reject' => 'rejected',
                default => 'cancelled',
            };
            $jobRequest->update(['status' => $newStatus]);
            $conversation = null;

            if ($newStatus === 'accepted') {
                if ($jobPost) {
                    $jobPost->update(['status' => 'in_progress']);
                }
                $conversation = $jobRequest->conversation()->firstOrCreate();
            }

            return [
                'job_request' => $jobRequest->load([
                    'jobPost:id,user_id,title,district,status,budget,trade_id,other_trade',
                    'jobPost.trade:id,name',
                    'workerProfile:id,user_id,first_name,last_name',
                    'conversation:id,job_request_id',
                ]),
                'conversation' => $conversation,
                'status' => 200,
            ];
        });

        if (isset($result['error'])) {
            return response()->json(['message' => $result['error']], $result['status']);
        }

        return response()->json([
            'message' => match ($result['job_request']->status) {
                'accepted' => 'Solicitud aceptada. Ya pueden conversar en el chat.',
                'rejected' => 'Solicitud rechazada.',
                default => 'Solicitud cancelada.',
            },
            'job_request' => $result['job_request'],
            'conversation' => $result['conversation'],
        ]);
    }

    public function hire(Request $request, int $id): JsonResponse
    {
        if (! $request->user()->isClient()) {
            return response()->json(['message' => 'Solo el cliente puede confirmar la contratación.'], 403);
        }

        $result = DB::transaction(function () use ($request, $id) {
            $jobRequest = JobRequest::query()->lockForUpdate()->find($id);
            if (! $jobRequest) {
                return ['error' => 'No se encontró el contacto.', 'status' => 404];
            }
            if ($jobRequest->type !== 'contact'
                || $jobRequest->job_post_id !== null
                || $jobRequest->client_id !== $request->user()->id) {
                return ['error' => 'No puedes confirmar esta contratación.', 'status' => 403];
            }
            if ($jobRequest->status !== 'accepted') {
                return ['error' => 'El trabajador debe aceptar el contacto antes de contratarlo.', 'status' => 409];
            }

            if ($jobRequest->hired_at === null) {
                $jobRequest->update(['hired_at' => now()]);
            }

            return ['job_request' => $jobRequest->fresh()];
        });

        if (isset($result['error'])) {
            return response()->json(['message' => $result['error']], $result['status']);
        }

        return response()->json([
            'message' => 'Contratación confirmada. Ya puedes marcar el trabajo como terminado cuando finalice.',
            'job_request' => $result['job_request'],
        ]);
    }

    public function complete(Request $request, int $id): JsonResponse
    {
        if (! $request->user()->isClient()) {
            return response()->json(['message' => 'Solo el cliente puede marcar el trabajo como terminado.'], 403);
        }

        $result = DB::transaction(function () use ($request, $id) {
            $requestSnapshot = JobRequest::find($id);
            if (! $requestSnapshot) {
                return ['error' => 'No se encontró la contratación.', 'status' => 404];
            }

            $jobPost = $requestSnapshot->job_post_id === null
                ? null
                : JobPost::query()->lockForUpdate()->find($requestSnapshot->job_post_id);
            $jobRequest = JobRequest::query()->lockForUpdate()->find($id);
            if (! $jobRequest || $jobRequest->job_post_id !== $requestSnapshot->job_post_id) {
                return ['error' => 'No se encontró la contratación.', 'status' => 404];
            }
            if ($jobRequest->type === 'contact' && $jobRequest->job_post_id === null) {
                if ($jobRequest->client_id !== $request->user()->id) {
                    return ['error' => 'No tienes permiso para cerrar este trabajo.', 'status' => 403];
                }
                if ($jobRequest->status === 'completed' && $jobRequest->completed_at !== null) {
                    return ['direct' => true, 'already_closed' => true, 'job_request' => $jobRequest];
                }
                if ($jobRequest->status !== 'accepted' || $jobRequest->hired_at === null) {
                    return ['error' => 'Confirma la contratación antes de cerrar este trabajo.', 'status' => 409];
                }

                $jobRequest->update([
                    'status' => 'completed',
                    'completed_at' => now(),
                ]);

                return ['direct' => true, 'already_closed' => false, 'job_request' => $jobRequest->fresh()];
            }

            if (! $jobPost || $jobPost->user_id !== $request->user()->id) {
                return ['error' => 'No tienes permiso para cerrar este trabajo.', 'status' => 403];
            }
            if ($jobRequest->status !== 'accepted') {
                return ['error' => 'Solo puedes cerrar una contratación aceptada.', 'status' => 409];
            }
            if (! in_array($jobPost->status, ['in_progress', 'closed'], true)) {
                return ['error' => 'El anuncio no está en proceso.', 'status' => 409];
            }

            $alreadyClosed = $jobPost->status === 'closed';
            if (! $alreadyClosed) {
                $jobPost->update(['status' => 'closed']);
            }

            return ['direct' => false, 'job_post' => $jobPost->fresh(), 'already_closed' => $alreadyClosed];
        });

        if (isset($result['error'])) {
            return response()->json(['message' => $result['error']], $result['status']);
        }

        return response()->json([
            'message' => $result['already_closed']
                ? 'Este trabajo ya estaba marcado como terminado.'
                : 'Trabajo marcado como terminado. Ya puedes calificar al trabajador.',
            'job_request' => isset($result['job_request']) ? [
                'id' => $result['job_request']->id,
                'status' => $result['job_request']->status,
                'completed_at' => $result['job_request']->completed_at,
            ] : null,
            'job_post' => $result['direct'] ? null : [
                'id' => $result['job_post']->id,
                'status' => $result['job_post']->status,
            ],
        ]);
    }
}
