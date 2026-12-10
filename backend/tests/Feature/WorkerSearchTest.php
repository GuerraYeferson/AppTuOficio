<?php

namespace Tests\Feature;

use App\Models\JobRequest;
use App\Models\Trade;
use App\Models\User;
use App\Models\WorkerProfile;
use App\Models\WorkerReview;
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

    public function test_workers_filtered_by_trade_are_sorted_by_rating_with_unreviewed_last(): void
    {
        $client = User::factory()->create(['role' => 'client']);
        Sanctum::actingAs($client);

        $trade = Trade::create(['name' => 'Electricidad']);
        $createWorker = function (string $firstName) use ($trade): WorkerProfile {
            $user = User::factory()->create(['role' => 'worker']);
            $worker = WorkerProfile::create([
                'user_id' => $user->id,
                'first_name' => $firstName,
                'last_name' => 'Rojas',
                'phone' => '900000000',
                'district' => ['Pocollay'],
                'description' => 'Instalaciones eléctricas para el hogar.',
                'years_experience' => 5,
                'is_available' => true,
            ]);
            $worker->trades()->attach($trade->id);

            return $worker;
        };
        $unreviewed = $createWorker('Ana');
        $lowRated = $createWorker('Beto');
        $middleRated = $createWorker('Cata');
        $topRated = $createWorker('Dante');

        $addReview = function (WorkerProfile $worker, int $rating) use ($client): void {
            $jobRequest = JobRequest::create([
                'client_id' => $client->id,
                'worker_profile_id' => $worker->id,
                'type' => 'contact',
                'status' => 'completed',
            ]);
            WorkerReview::create([
                'job_request_id' => $jobRequest->id,
                'worker_profile_id' => $worker->id,
                'client_id' => $client->id,
                'rating' => $rating,
            ]);
        };

        $addReview($lowRated, 2);
        $addReview($middleRated, 4);
        $addReview($topRated, 4);
        $addReview($topRated, 5);

        $this->getJson("/api/workers?trade_id={$trade->id}")
            ->assertOk()
            ->assertJsonPath('data.0.id', $topRated->id)
            ->assertJsonPath('data.1.id', $middleRated->id)
            ->assertJsonPath('data.2.id', $lowRated->id)
            ->assertJsonPath('data.3.id', $unreviewed->id);

        $this->getJson('/api/workers')
            ->assertOk()
            ->assertJsonPath('data.0.id', $unreviewed->id)
            ->assertJsonPath('data.1.id', $lowRated->id)
            ->assertJsonPath('data.2.id', $middleRated->id)
            ->assertJsonPath('data.3.id', $topRated->id);
    }
}
