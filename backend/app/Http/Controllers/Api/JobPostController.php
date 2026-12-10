<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\JobPost;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use RuntimeException;
use Symfony\Component\HttpFoundation\Response;
use Throwable;

class JobPostController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $user = $request->user();

        $query = JobPost::with([
            'trade:id,name',
            'user.clientProfile:id,user_id,first_name,last_name',
            'photos:id,job_post_id',
        ]);

        if ($user->isClient()) {
            $query->where('user_id', $user->id);
        } else {
            $query->where('status', 'open')
                ->where('is_blocked', false)
                ->whereHas('user', fn ($q) => $q->where('is_active', true));
        }

        if ($request->filled('status') && in_array($request->query('status'), ['open', 'in_progress', 'closed'], true)) {
            $query->where('status', $request->query('status'));
        }

        if ($request->filled('trade_id')) {
            $query->where('trade_id', $request->integer('trade_id'));
        }

        if ($request->filled('district')) {
            $query->where('district', 'like', '%'.$request->string('district').'%');
        }

        if ($request->filled('urgency')) {
            $query->where('urgency', $request->string('urgency'));
        }

        if ($request->filled('search')) {
            $search = $request->string('search')->toString();
            $query->where(function ($q) use ($search) {
                $q->where('title', 'like', "%{$search}%")
                    ->orWhere('description', 'like', "%{$search}%")
                    ->orWhere('other_trade', 'like', "%{$search}%")
                    ->orWhere('district', 'like', "%{$search}%")
                    ->orWhereHas('trade', fn ($trade) => $trade
                        ->where('name', 'like', "%{$search}%"));
            });
        }

        $perPage = min(max($request->integer('per_page', 10), 1), 100);
        $posts = $query->latest()->paginate($perPage);

        return response()->json($posts);
    }

    public function store(Request $request): JsonResponse
    {
        $user = $request->user();

        if (! $user->isClient()) {
            return response()->json(['message' => 'Solo los clientes pueden crear anuncios'], 403);
        }

        if (! $user->clientProfile()->exists()) {
            return response()->json(['message' => 'Primero completa tu perfil'], 403);
        }

        $data = $request->validate($this->rules());
        $data = $this->cleanData($data);
        $data['district'] = $user->clientProfile->district; // viene del perfil

        $post = $user->jobPosts()->create($data);
        $post->load('trade:id,name', 'photos:id,job_post_id');

        return response()->json([
            'message' => 'Anuncio creado correctamente',
            'job_post' => $post,
        ], 201);
    }

    public function show(Request $request, int $id): JsonResponse
    {
        $post = JobPost::with([
            'trade:id,name',
            'user.clientProfile:id,user_id,first_name,last_name,district',
            'photos:id,job_post_id',
        ])->find($id);

        if (! $post) {
            return response()->json(['message' => 'Anuncio no encontrado'], 404);
        }

        $user = $request->user();
        $isOwner = $post->user_id === $user->id;

        if (
            ! $isOwner
            && ! ($user->isAdmin() || ($user->isWorker() && $post->status === 'open' && ! $post->is_blocked))
        ) {
            return response()->json(['message' => 'No tienes acceso a este anuncio'], 403);
        }

        return response()->json(['job_post' => $post]);
    }

    public function uploadPhotos(Request $request, int $id): JsonResponse
    {
        $post = JobPost::find($id);

        if (! $post) {
            return response()->json(['message' => 'Anuncio no encontrado'], 404);
        }

        if ($post->user_id !== $request->user()->id) {
            return response()->json(['message' => 'No puedes modificar este anuncio'], 403);
        }

        if ($post->status === 'closed' || $post->is_blocked) {
            return response()->json([
                'message' => $post->is_blocked
                    ? 'Este anuncio está bloqueado y no se puede editar.'
                    : 'Los anuncios cerrados solo se pueden eliminar.',
            ], 409);
        }

        $data = $request->validate([
            'photos' => ['required', 'array', 'min:1', 'max:5'],
            'photos.*' => ['required', 'image', 'mimes:jpg,jpeg,png,webp', 'max:5120'],
        ]);

        if ($post->photos()->count() + count($data['photos']) > 5) {
            return response()->json([
                'message' => 'Cada anuncio permite un máximo de 5 fotos.',
            ], 422);
        }

        $storedPaths = [];
        $disk = config('filesystems.default');

        try {
            $photos = DB::transaction(function () use ($post, $data, &$storedPaths, $disk) {
                $records = [];

                foreach ($data['photos'] as $file) {
                    $path = $file->store("job-posts/{$post->id}", $disk);
                    if ($path === false) {
                        throw new RuntimeException('No se pudo guardar una foto del anuncio.');
                    }

                    $storedPaths[] = $path;
                    $records[] = ['path' => $path];
                }

                $post->photos()->createMany($records);

                return $post->photos()->get();
            });
        } catch (Throwable $exception) {
            Storage::disk($disk)->delete($storedPaths);
            throw $exception;
        }

        return response()->json([
            'message' => 'Fotos agregadas correctamente.',
            'photos' => $photos,
        ], 201);
    }

    public function showPhoto(Request $request, int $id, int $photoId): Response
    {
        $post = JobPost::find($id);

        if (! $post) {
            return response()->json(['message' => 'Anuncio no encontrado'], 404);
        }

        if (
            ! $request->user()->isAdmin()
            && $post->user_id !== $request->user()->id
            && ! ($request->user()->isWorker() && $post->status === 'open' && ! $post->is_blocked)
        ) {
            return response()->json(['message' => 'No tienes acceso a esta foto'], 403);
        }

        $photo = $post->photos()->find($photoId);
        $disk = Storage::disk(config('filesystems.default'));
        if (! $photo || ! $disk->exists($photo->path)) {
            return response()->json(['message' => 'Foto no encontrada'], 404);
        }

        $stream = $disk->readStream($photo->path);
        if (! is_resource($stream)) {
            throw new RuntimeException('No se pudo leer la foto del anuncio.');
        }

        $mimeType = match (strtolower(pathinfo($photo->path, PATHINFO_EXTENSION))) {
            'jpg', 'jpeg' => 'image/jpeg',
            'png' => 'image/png',
            'webp' => 'image/webp',
            default => 'application/octet-stream',
        };

        return response()->stream(function () use ($stream): void {
            try {
                fpassthru($stream);
            } finally {
                fclose($stream);
            }
        }, 200, [
            'Cache-Control' => 'private, max-age=300',
            'Content-Type' => $mimeType,
            'X-Content-Type-Options' => 'nosniff',
        ]);
    }

    public function update(Request $request, int $id): JsonResponse
    {
        $post = JobPost::find($id);

        if (! $post) {
            return response()->json(['message' => 'Anuncio no encontrado'], 404);
        }

        if ($post->user_id !== $request->user()->id) {
            return response()->json(['message' => 'No puedes editar este anuncio'], 403);
        }

        if ($post->status === 'closed' || $post->is_blocked) {
            return response()->json([
                'message' => $post->is_blocked
                    ? 'Este anuncio está bloqueado y no se puede modificar.'
                    : 'Los anuncios cerrados solo se pueden eliminar.',
            ], 409);
        }

        $data = $request->validate($this->rules(true));
        $data = $this->cleanData($data);

        $post->update($data);
        $post->load('trade:id,name', 'photos:id,job_post_id');

        return response()->json([
            'message' => 'Anuncio actualizado correctamente',
            'job_post' => $post,
        ]);
    }

    public function destroy(Request $request, int $id): JsonResponse
    {
        $post = JobPost::find($id);

        if (! $post) {
            return response()->json(['message' => 'Anuncio no encontrado'], 404);
        }

        if ($post->user_id !== $request->user()->id) {
            return response()->json(['message' => 'No puedes eliminar este anuncio'], 403);
        }

        $post->delete();

        return response()->json(['message' => 'Anuncio eliminado correctamente']);
    }

    private function rules(bool $isUpdate = false): array
    {
        $rules = [
            'title' => ['required', 'string', 'max:120'],
            'description' => ['required', 'string', 'max:2000'],
            'trade_id' => ['nullable', 'integer', 'exists:trades,id', 'required_without:other_trade'],
            'other_trade' => ['nullable', 'string', 'max:100', 'required_without:trade_id'],
            'budget' => ['nullable', 'numeric', 'min:0', 'max:99999999'],
            'location_link' => ['nullable', 'url', 'max:500'],
            'urgency' => ['required', 'in:urgent,scheduled'],
            'desired_date' => ['nullable', 'date', 'after_or_equal:today'],
        ];

        if ($isUpdate) {
            $rules['status'] = ['sometimes', 'in:open,in_progress,closed'];
        }

        return $rules;
    }

    private function cleanData(array $data): array
    {
        // Si eligió un oficio de la lista, se ignora el campo "otro"
        if (! empty($data['trade_id'])) {
            $data['other_trade'] = null;
        } else {
            $data['trade_id'] = null;
        }

        // Si es urgente, no tiene fecha programada
        if (($data['urgency'] ?? null) === 'urgent') {
            $data['desired_date'] = null;
        }

        return $data;
    }
}
