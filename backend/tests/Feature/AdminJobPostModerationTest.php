<?php

namespace Tests\Feature;

use App\Models\ClientProfile;
use App\Models\JobPost;
use App\Models\JobRequest;
use App\Models\User;
use App\Models\WorkerProfile;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Storage;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class AdminJobPostModerationTest extends TestCase
{
    use RefreshDatabase;

    public function test_admin_can_block_and_unblock_posts_and_blocked_posts_are_not_public(): void
    {
        $client = User::factory()->create(['role' => 'client']);
        $workerUser = User::factory()->create(['role' => 'worker']);
        $worker = WorkerProfile::create([
            'user_id' => $workerUser->id,
            'first_name' => 'Ana',
            'last_name' => 'Rojas',
            'phone' => '900000000',
            'district' => ['Tacna'],
            'description' => 'Trabajadora de prueba.',
            'years_experience' => 2,
            'is_available' => true,
        ]);
        $post = JobPost::create([
            'user_id' => $client->id,
            'title' => 'Anuncio para moderación',
            'description' => 'Texto de prueba.',
            'district' => 'Tacna',
            'urgency' => 'urgent',
            'status' => 'open',
        ]);
        $request = JobRequest::create([
            'job_post_id' => $post->id,
            'worker_profile_id' => $worker->id,
            'type' => 'application',
            'status' => 'pending',
        ]);
        $admin = User::factory()->create(['role' => 'admin']);
        Sanctum::actingAs($admin);

        $this->getJson('/api/admin/job-posts')
            ->assertOk()
            ->assertJsonPath('data.0.is_blocked', false)
            ->assertJsonPath('data.0.user.id', $client->id);

        $this->postJson("/api/admin/job-posts/{$post->id}/block")
            ->assertOk()
            ->assertJsonPath('message', 'Anuncio bloqueado');

        $this->assertDatabaseHas('job_posts', [
            'id' => $post->id,
            'status' => 'open',
            'is_blocked' => true,
        ]);
        $this->assertDatabaseHas('job_requests', [
            'id' => $request->id,
            'status' => 'closed',
        ]);

        Sanctum::actingAs($workerUser);
        $this->getJson('/api/job-posts')
            ->assertOk()
            ->assertJsonCount(0, 'data');
        $this->getJson("/api/job-posts/{$post->id}")
            ->assertForbidden();
        $this->postJson("/api/job-posts/{$post->id}/applications")
            ->assertConflict();

        Sanctum::actingAs($admin);
        $this->postJson("/api/admin/job-posts/{$post->id}/unblock")
            ->assertOk()
            ->assertJsonPath('message', 'Anuncio desbloqueado');

        Sanctum::actingAs($workerUser);
        $this->getJson('/api/job-posts')
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.is_blocked', false);
    }

    public function test_blocking_a_completed_post_does_not_change_the_client_completed_job_count(): void
    {
        $client = User::factory()->create(['role' => 'client']);
        ClientProfile::create([
            'user_id' => $client->id,
            'first_name' => 'Claudia',
            'last_name' => 'Soto',
            'phone' => '900000001',
            'district' => 'Tacna',
        ]);
        $workerUser = User::factory()->create(['role' => 'worker']);
        $worker = WorkerProfile::create([
            'user_id' => $workerUser->id,
            'first_name' => 'Ana',
            'last_name' => 'Rojas',
            'phone' => '900000000',
            'district' => ['Tacna'],
            'description' => 'Trabajadora de prueba.',
            'years_experience' => 2,
            'is_available' => true,
        ]);
        $post = JobPost::create([
            'user_id' => $client->id,
            'title' => 'Trabajo terminado',
            'description' => 'Anuncio ya completado.',
            'district' => 'Tacna',
            'urgency' => 'urgent',
            'status' => 'closed',
        ]);
        JobRequest::create([
            'job_post_id' => $post->id,
            'client_id' => $client->id,
            'worker_profile_id' => $worker->id,
            'type' => 'application',
            'status' => 'accepted',
        ]);
        $admin = User::factory()->create(['role' => 'admin']);

        Sanctum::actingAs($client);
        $this->getJson('/api/profile')
            ->assertOk()
            ->assertJsonPath('completed_jobs_count', 1);

        Sanctum::actingAs($admin);
        $this->postJson("/api/admin/job-posts/{$post->id}/block")->assertOk();

        $this->assertDatabaseHas('job_posts', [
            'id' => $post->id,
            'status' => 'closed',
            'is_blocked' => true,
        ]);
        Sanctum::actingAs($client);
        $this->getJson('/api/profile')
            ->assertOk()
            ->assertJsonPath('completed_jobs_count', 1);
    }

    public function test_admin_can_view_a_blocked_posts_photo_but_other_clients_cannot(): void
    {
        Storage::fake('local');
        config(['filesystems.default' => 'local']);

        $client = User::factory()->create(['role' => 'client']);
        $post = JobPost::create([
            'user_id' => $client->id,
            'title' => 'Anuncio bloqueado',
            'description' => 'Revisar imagen.',
            'district' => 'Tacna',
            'urgency' => 'urgent',
            'status' => 'open',
            'is_blocked' => true,
        ]);
        $path = "job-posts/{$post->id}/review.jpg";
        Storage::disk('local')->put($path, 'photo content');
        $photo = $post->photos()->create(['path' => $path]);

        Sanctum::actingAs(User::factory()->create(['role' => 'admin']));
        $this->get("/api/job-posts/{$post->id}/photos/{$photo->id}")
            ->assertOk()
            ->assertStreamedContent('photo content');

        Sanctum::actingAs(User::factory()->create(['role' => 'client']));
        $this->get("/api/job-posts/{$post->id}/photos/{$photo->id}")
            ->assertForbidden();
    }

    public function test_non_admin_cannot_block_a_job_post(): void
    {
        $post = JobPost::create([
            'user_id' => User::factory()->create(['role' => 'client'])->id,
            'title' => 'Anuncio de prueba',
            'description' => 'Texto.',
            'district' => 'Tacna',
            'urgency' => 'urgent',
        ]);
        Sanctum::actingAs(User::factory()->create(['role' => 'client']));

        $this->postJson("/api/admin/job-posts/{$post->id}/block")
            ->assertForbidden();
        $this->assertDatabaseHas('job_posts', [
            'id' => $post->id,
            'is_blocked' => false,
        ]);
    }
}
