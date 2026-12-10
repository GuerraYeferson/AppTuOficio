<?php

namespace Tests\Feature;

use App\Models\User;
use App\Notifications\PasswordResetNotification;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Notification;
use Illuminate\Support\Facades\Password;
use Tests\TestCase;

class PasswordRecoveryTest extends TestCase
{
    use RefreshDatabase;

    public function test_user_can_request_a_reset_link_and_open_the_reset_form(): void
    {
        Notification::fake();
        $user = User::factory()->create(['email' => 'reset@example.test']);
        $token = null;

        $this->postJson('/api/forgot-password', ['email' => $user->email])
            ->assertOk()
            ->assertJsonPath(
                'message',
                'Si el correo está asociado a una cuenta, recibirás un enlace para restablecer tu contraseña.',
            );

        Notification::assertSentTo(
            $user,
            PasswordResetNotification::class,
            function (PasswordResetNotification $notification) use (&$token): bool {
                $token = $notification->token;

                return true;
            },
        );

        $this->get(route('password.reset', [
            'token' => $token,
            'email' => $user->email,
        ]))->assertOk()
            ->assertSee('Nueva contraseña')
            ->assertSee('Guardar contraseña');
    }

    public function test_password_reset_request_does_not_disclose_unknown_emails(): void
    {
        Notification::fake();

        $this->postJson('/api/forgot-password', ['email' => 'unknown@example.test'])
            ->assertOk()
            ->assertJsonPath(
                'message',
                'Si el correo está asociado a una cuenta, recibirás un enlace para restablecer tu contraseña.',
            );

        Notification::assertNothingSent();
    }

    public function test_missing_resend_api_key_returns_a_clear_service_unavailable_response(): void
    {
        config([
            'mail.default' => 'resend',
            'resend.api_key' => null,
            'services.resend.key' => null,
        ]);
        User::factory()->create(['email' => 'reset@example.test']);

        $this->postJson('/api/forgot-password', ['email' => 'reset@example.test'])
            ->assertServiceUnavailable()
            ->assertJsonPath(
                'message',
                'El servicio de correo no está configurado. Intenta más tarde.',
            );
    }

    public function test_valid_reset_token_changes_password_and_revokes_existing_api_tokens(): void
    {
        $user = User::factory()->create([
            'email' => 'reset@example.test',
            'password' => Hash::make('old-password'),
        ]);
        $user->createToken('existing-device');
        $token = Password::createToken($user);

        $this->from(route('password.reset', [
            'token' => $token,
            'email' => $user->email,
        ]))->post(route('password.update'), [
            'token' => $token,
            'email' => $user->email,
            'password' => 'new-password',
            'password_confirmation' => 'new-password',
        ])->assertRedirect(route('password.reset.complete'));

        $this->assertTrue(Hash::check('new-password', $user->fresh()->password));
        $this->assertDatabaseMissing('password_reset_tokens', ['email' => $user->email]);
        $this->assertDatabaseCount('personal_access_tokens', 0);
    }

    public function test_reset_rejects_an_invalid_token(): void
    {
        $user = User::factory()->create(['email' => 'reset@example.test']);
        $formUrl = route('password.reset', [
            'token' => 'invalid-token',
            'email' => $user->email,
        ]);

        $this->from($formUrl)->post(route('password.update'), [
            'token' => 'invalid-token',
            'email' => $user->email,
            'password' => 'new-password',
            'password_confirmation' => 'new-password',
        ])->assertRedirect($formUrl)
            ->assertSessionHas(
                'reset_error',
                'El enlace no es válido o ya venció. Solicita uno nuevo.',
            );

        $this->assertTrue(Hash::check('password', $user->fresh()->password));
    }
}
