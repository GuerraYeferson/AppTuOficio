<?php

namespace Tests\Feature;

use App\Models\JobPost;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Storage;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class JobPostPhotoAccessTest extends TestCase
{
    use RefreshDatabase;

    public function test_workers_can_view_photos_for_open_posts_but_other_clients_cannot(): void
    {
        Storage::fake('local');

        $client = User::factory()->create(['role' => 'client']);
        $post = JobPost::create([
            'user_id' => $client->id,
            'title' => 'Reparar tubería',
            'description' => 'Hay una fuga debajo del lavadero.',
            'district' => 'Tacna',
            'urgency' => 'urgent',
            'status' => 'open',
        ]);
        $path = "job-posts/{$post->id}/problem.jpg";
        Storage::disk('local')->put($path, 'photo content');
        $photo = $post->photos()->create(['path' => $path]);

        Sanctum::actingAs(User::factory()->create(['role' => 'worker']));

        $this->getJson("/api/job-posts/{$post->id}")
            ->assertOk()
            ->assertJsonPath('job_post.photos.0.id', $photo->id);
        $photoResponse = $this->get("/api/job-posts/{$post->id}/photos/{$photo->id}")
            ->assertOk();
        $this->assertSame(
            'photo content',
            $photoResponse->baseResponse->getFile()->getContent(),
        );

        Sanctum::actingAs(User::factory()->create(['role' => 'client']));

        $this->getJson("/api/job-posts/{$post->id}/photos/{$photo->id}")
            ->assertForbidden();
    }
}
