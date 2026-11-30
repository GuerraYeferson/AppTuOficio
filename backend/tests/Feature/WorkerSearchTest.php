<?php

namespace Tests\Feature;

use App\Models\Trade;
use App\Models\User;
use App\Models\WorkerProfile;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class WorkerSearchTest extends TestCase
{
    use RefreshDatabase;

    public function test_workers_can_be_searched_by_trade_and_district(): void
    {
        Sanctum::actingAs(User::factory()->create(['role' => 'client']));

        $workerUser = User::factory()->create(['role' => 'worker']);
        $worker = WorkerProfile::create([
            'user_id' => $workerUser->id,
            'first_name' => 'María',
            'last_name' => 'Rojas',
            'phone' => '900000000',
            'district' => ['Pocollay'],
            'description' => 'Instalaciones eléctricas para el hogar.',
            'years_experience' => 5,
            'is_available' => true,
        ]);
        $trade = Trade::create(['name' => 'Electricidad']);
        $worker->trades()->attach($trade->id);

        $this->getJson('/api/workers?search=Electricidad')
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.id', $worker->id);

        $this->getJson('/api/workers?search=Pocollay')
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.id', $worker->id)
            ->assertJsonMissingPath('data.0.phone');

        $this->getJson("/api/workers/{$worker->id}")
            ->assertOk()
            ->assertJsonMissingPath('worker.phone');
    }
}
