<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Conversation;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class ConversationController extends Controller
{
    public function messages(Request $request, int $id): JsonResponse
    {
        $conversation = $this->findForUser($request, $id);
        if (! $conversation) {
            return response()->json(['message' => 'No tienes acceso a esta conversación.'], 404);
        }

        $messages = $conversation->messages()
                ->with('sender:id,name')
                ->latest('id')
                ->limit(100)
                ->get()
                ->reverse()
                ->values()
                ->map(function ($message) use ($request) {
                    $message->setAttribute(
                        'is_mine',
                        $message->sender_id === $request->user()->id,
                    );

                    return $message;
                });

        return response()->json(['data' => $messages]);
    }

    public function send(Request $request, int $id): JsonResponse
    {
        $data = $request->validate([
            'body' => ['required', 'string', 'max:2000'],
        ]);
        $conversation = $this->findForUser($request, $id);
        if (! $conversation) {
            return response()->json(['message' => 'No tienes acceso a esta conversación.'], 404);
        }

        $message = $conversation->messages()->create([
            'sender_id' => $request->user()->id,
            'body' => trim($data['body']),
        ]);
        $conversation->update(['last_message_at' => $message->created_at]);
        $message->load('sender:id,name');
        $message->setAttribute('is_mine', true);

        return response()->json([
            'message' => 'Mensaje enviado.',
            'data' => $message,
        ], 201);
    }

    private function findForUser(Request $request, int $id): ?Conversation
    {
        return Conversation::query()
            ->whereKey($id)
            ->whereHas('jobRequest', function ($requests) use ($request) {
                $requests->whereIn('status', ['accepted', 'completed'])
                    ->where(function ($participants) use ($request) {
                        $participants->whereHas('jobPost', fn ($posts) => $posts
                            ->where('user_id', $request->user()->id))
                            ->orWhere('client_id', $request->user()->id)
                            ->orWhereHas('workerProfile', fn ($profiles) => $profiles
                                ->where('user_id', $request->user()->id));
                    });
            })
            ->first();
    }
}
