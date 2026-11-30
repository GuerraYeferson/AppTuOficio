<?php

namespace Tests\Feature;

use App\Models\JobPost;
use App\Models\Trade;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class JobPostSearchTest extends TestCase
{
    use RefreshDatabase;

    public function test_workers_can_search_open_posts_by_title_trade_description_and_district(): void
    {
        Sanctum::actingAs(User::factory()->create(['role' => 'worker']));

        $client = User::factory()->create(['role' => 'client']);
        $trade = Trade::create(['name' => 'Electricidad']);

        $post = JobPost::create([
            'user_id' => $client->id,
            'trade_id' => $trade->id,
            'title' => 'Revisar instalación de cocina',
            'description' => 'El horno provoca un cortocircuito.',
            'district' => 'Pocollay',
            'urgency' => 'urgent',
            'status' => 'open',
        ]);

        JobPost::create([
            'user_id' => $client->id,
            'trade_id' => null,
            'other_trade' => 'Jardinería',
            'title' => 'Podar árbol del patio',
            'description' => 'Retirar ramas secas.',
            'district' => 'Tacna',
            'urgency' => 'scheduled',
            'status' => 'open',
        ]);

        foreach (['cocina', 'cortocircuito', 'Electricidad', 'Pocollay'] as $term) {
            $this->getJson('/api/job-posts?search=' . urlencode($term))
                ->assertOk()
                ->assertJsonCount(1, 'data')
                ->assertJsonPath('data.0.id', $post->id);
        }
    }
}
