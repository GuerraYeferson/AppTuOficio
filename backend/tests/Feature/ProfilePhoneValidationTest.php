<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class ProfilePhoneValidationTest extends TestCase
{
    use RefreshDatabase;

    public function test_client_and_worker_profiles_require_exactly_nine_digits(): void
    {
        foreach (['client', 'worker'] as $role) {
            $user = User::factory()->create(['role' => $role]);
            Sanctum::actingAs($user);

            foreach (['123456', '1234567890', '12345abcd'] as $invalidPhone) {
                $this->postJson('/api/profile', $this->profileData($role, $invalidPhone))
                    ->assertUnprocessable()
                    ->assertJsonValidationErrors('phone');
            }

            $this->postJson('/api/profile', $this->profileData($role, '987654321'))
                ->assertCreated()
                ->assertJsonPath('profile.phone', '987654321');
        }
    }

    private function profileData(string $role, string $phone): array
    {
        $profile = [
            'first_name' => 'Persona',
            'last_name' => 'Prueba',
            'phone' => $phone,
        ];

        if ($role === 'worker') {
            return $profile + [
                'district' => ['Tacna'],
                'description' => 'Servicios de reparación para el hogar.',
                'years_experience' => 3,
                'is_available' => true,
                'trade_ids' => [],
            ];
        }

        return $profile + ['district' => 'Tacna'];
    }
}
