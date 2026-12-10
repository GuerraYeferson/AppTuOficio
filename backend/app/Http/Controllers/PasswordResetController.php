<?php

namespace App\Http\Controllers;

use App\Models\User;
use Illuminate\Contracts\View\View;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Password;
use Illuminate\Support\Str;
use Throwable;

class PasswordResetController extends Controller
{
    public function sendResetLink(Request $request): JsonResponse
    {
        $data = $request->validate([
            'email' => ['required', 'email', 'max:255'],
        ]);

        if (
            config('mail.default') === 'resend'
            && blank(config('resend.api_key') ?? config('services.resend.key'))
        ) {
            Log::error('Password reset email is unavailable because the Resend API key is missing.');

            return response()->json([
                'message' => 'El servicio de correo no está configurado. Intenta más tarde.',
            ], 503);
        }

        try {
            Password::sendResetLink($data);
        } catch (Throwable $exception) {
            report($exception);

            return response()->json([
                'message' => 'No se pudo enviar el correo de recuperación. Intenta más tarde.',
            ], 503);
        }

        return response()->json([
            'message' => 'Si el correo está asociado a una cuenta, recibirás un enlace para restablecer tu contraseña.',
        ]);
    }

    public function showResetForm(Request $request, string $token): View
    {
        return view('auth.reset-password', [
            'token' => $token,
            'email' => $request->query('email', ''),
        ]);
    }

    public function resetPassword(Request $request): RedirectResponse
    {
        $data = $request->validate([
            'token' => ['required', 'string'],
            'email' => ['required', 'email', 'max:255'],
            'password' => ['required', 'string', 'min:8', 'confirmed'],
        ]);

        $status = Password::reset($data, function (User $user, string $password): void {
            $user->forceFill([
                'password' => Hash::make($password),
                'remember_token' => Str::random(60),
            ])->save();

            $user->tokens()->delete();
        });

        if ($status === Password::PASSWORD_RESET) {
            return redirect()->route('password.reset.complete');
        }

        $message = match ($status) {
            Password::INVALID_TOKEN => 'El enlace no es válido o ya venció. Solicita uno nuevo.',
            Password::INVALID_USER => 'No se pudo restablecer la contraseña con esos datos.',
            default => 'No se pudo restablecer la contraseña. Solicita un enlace nuevo.',
        };

        return back()
            ->withInput($request->only('email'))
            ->with('reset_error', $message);
    }

    public function showResetComplete(): View
    {
        return view('auth.reset-password-complete');
    }
}
