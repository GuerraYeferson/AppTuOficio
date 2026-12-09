<?php

namespace Tests\Feature;

use App\Models\User;
use App\Models\WorkerProfile;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class NewUserOnboardingTest extends TestCase
{
    use RefreshDatabase;

    public function test_new_client_can_register_login_complete_profile_and_find_workers(): void
    {
        $this->postJson('/api/register', [
            'name' => 'Cliente Nuevo',
            'email' => 'nuevo@example.test',
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'role' => 'client',
        ])->assertCreated()
            ->assertJsonPath('user.role', 'client')
            ->assertJsonPath('user.profile_completed', false);

        $login = $this->postJson('/api/login', [
            'email' => 'nuevo@example.test',
            'password' => 'password123',
        ])->assertOk()
            ->assertJsonPath('user.role', 'client')
            ->assertJsonPath('user.profile_completed', false);

        $this->withToken($login->json('token'));

        $this->getJson('/api/profile')->assertNotFound();
        $this->postJson('/api/profile', [
            'first_name' => 'Cliente',
            'last_name' => 'Nuevo',
            'phone' => '900000001',
            'district' => 'Tacna',
        ])->assertCreated();

        $workerUser = User::factory()->create(['role' => 'worker']);
        $worker = WorkerProfile::create([
            'user_id' => $workerUser->id,
            'first_name' => 'Trabajador',
            'last_name' => 'Disponible',
            'phone' => '900000002',
            'district' => ['Tacna'],
            'description' => 'Servicios para el hogar.',
            'years_experience' => 3,
            'is_available' => true,
        ]);

        $this->getJson('/api/workers')
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.id', $worker->id);
    }

    public function test_registration_rejects_duplicate_email_and_login_rejects_wrong_password(): void
    {
        User::factory()->create([
            'role' => 'client',
            'email' => 'existente@example.test',
        ]);

        $this->postJson('/api/register', [
            'name' => 'Cliente Duplicado',
            'email' => 'existente@example.test',
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'role' => 'client',
        ])->assertUnprocessable();

        $this->postJson('/api/login', [
            'email' => 'existente@example.test',
            'password' => 'incorrecta',
        ])->assertUnauthorized()
            ->assertJsonPath('message', 'Correo o contraseña incorrectos');
    }

    public function test_registration_rejects_names_over_50_characters_or_without_letters(): void
    {
        foreach ([
            str_repeat('A', 51),
            '123456',
            'Juan Perez 2',
        ] as $invalidName) {
            $this->postJson('/api/register', [
                'name' => $invalidName,
                'email' => uniqid('invalid-', true) . '@example.test',
                'password' => 'password123',
                'password_confirmation' => 'password123',
                'role' => 'client',
            ])->assertUnprocessable()
                ->assertJsonValidationErrors('name');
        }
    }

    public function test_registration_accepts_accented_multi_part_names(): void
    {
        $this->postJson('/api/register', [
            'name' => "María José O'Connor",
            'email' => 'nombre-valido@example.test',
            'password' => 'password123',
            'password_confirmation' => 'password123',
            'role' => 'client',
        ])->assertCreated()
            ->assertJsonPath('user.name', "María José O'Connor");
    }
}
