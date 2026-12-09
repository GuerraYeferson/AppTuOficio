<?php

namespace Tests\Feature;

use App\Models\JobPost;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class JobPostEditingTest extends TestCase
{
    use RefreshDatabase;

    public function test_closed_post_cannot_be_edited_or_receive_photos_but_can_be_deleted(): void
    {
        $client = User::factory()->create(['role' => 'client']);
        $post = JobPost::create([
            'user_id' => $client->id,
            'title' => 'Reparar tubería',
            'description' => 'Hay una fuga debajo del lavadero.',
            'district' => 'Tacna',
            'urgency' => 'urgent',
            'status' => 'closed',
        ]);

        Sanctum::actingAs($client);

        $this->putJson("/api/job-posts/{$post->id}", [
            'title' => 'Cambiar el título',
            'description' => 'El anuncio ya no debe modificarse.',
            'other_trade' => 'Plomería',
            'urgency' => 'urgent',
        ])->assertConflict()
            ->assertJsonPath('message', 'Los anuncios cerrados solo se pueden eliminar.');

        $this->postJson("/api/job-posts/{$post->id}/photos", [
            'photos' => [],
        ])->assertConflict()
            ->assertJsonPath('message', 'Los anuncios cerrados solo se pueden eliminar.');

        $this->assertDatabaseHas('job_posts', [
            'id' => $post->id,
            'title' => 'Reparar tubería',
            'status' => 'closed',
        ]);

        $this->deleteJson("/api/job-posts/{$post->id}")
            ->assertOk();

        $this->assertDatabaseMissing('job_posts', ['id' => $post->id]);
    }

    public function test_open_post_can_still_be_edited(): void
    {
        $client = User::factory()->create(['role' => 'client']);
        $post = JobPost::create([
            'user_id' => $client->id,
            'title' => 'Reparar tubería',
            'description' => 'Hay una fuga debajo del lavadero.',
            'district' => 'Tacna',
            'urgency' => 'urgent',
            'status' => 'open',
        ]);

        Sanctum::actingAs($client);

        $this->putJson("/api/job-posts/{$post->id}", [
            'title' => 'Reparar tubería del baño',
            'description' => 'Hay una fuga en el baño.',
            'other_trade' => 'Plomería',
            'urgency' => 'urgent',
        ])->assertOk()
            ->assertJsonPath('job_post.title', 'Reparar tubería del baño');
    }
}
