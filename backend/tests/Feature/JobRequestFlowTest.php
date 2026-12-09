<?php

namespace Tests\Feature;

use App\Models\ClientProfile;
use App\Models\JobPost;
use App\Models\JobRequest;
use App\Models\User;
use App\Models\WorkerProfile;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class JobRequestFlowTest extends TestCase
{
    use RefreshDatabase;

    public function test_worker_application_can_be_accepted_and_opens_a_private_conversation(): void
    {
        [$client, $worker, $post] = $this->createHiringPair();

        Sanctum::actingAs($worker);
        $this->postJson("/api/job-posts/{$post->id}/applications", [
            'message' => 'Tengo experiencia en este tipo de reparación.',
        ])->assertCreated()
            ->assertJsonPath('job_request.status', 'pending');

        $jobRequest = JobRequest::firstOrFail();
        $this->postJson("/api/job-posts/{$post->id}/applications")
            ->assertConflict();
        $otherWorker = User::factory()->create(['role' => 'worker']);
        $otherProfile = WorkerProfile::create([
            'user_id' => $otherWorker->id,
            'first_name' => 'Marta',
            'last_name' => 'Trabajadora',
            'phone' => '900000003',
            'district' => ['Tacna'],
            'description' => 'Más experiencia.',
            'years_experience' => 5,
            'is_available' => true,
        ]);
        $otherApplication = JobRequest::create([
            'job_post_id' => $post->id,
            'worker_profile_id' => $otherProfile->id,
            'type' => 'application',
            'status' => 'pending',
        ]);

        Sanctum::actingAs($client);
        $this->postJson("/api/requests/{$jobRequest->id}/respond", [
            'action' => 'accept',
        ])->assertOk()
            ->assertJsonPath('job_request.status', 'accepted')
            ->assertJsonPath('job_request.job_post.status', 'in_progress')
            ->assertJsonPath('conversation.job_request_id', $jobRequest->id);

        $this->assertSame('in_progress', $post->fresh()->status);
        $this->assertSame('closed', $otherApplication->fresh()->status);
        $requests = $this->getJson('/api/requests?folder=received')
            ->assertOk()
            ->json('data');
        $acceptedRequest = collect($requests)->firstWhere('id', $jobRequest->id);
        $this->assertNotNull($acceptedRequest);
        $this->assertSame('accepted', $acceptedRequest['status']);
        $this->assertSame('in_progress', $acceptedRequest['job_post']['status']);
        $conversationId = $jobRequest->conversation()->value('id');

        Sanctum::actingAs($worker);
        $this->postJson("/api/conversations/{$conversationId}/messages", [
            'body' => 'Puedo comenzar mañana.',
        ])->assertCreated()
            ->assertJsonPath('data.is_mine', true);

        Sanctum::actingAs($client);
        $this->getJson("/api/conversations/{$conversationId}/messages")
            ->assertOk()
            ->assertJsonPath('data.0.body', 'Puedo comenzar mañana.')
            ->assertJsonPath('data.0.is_mine', false);
    }

    public function test_client_can_invite_a_worker_and_only_that_worker_can_accept(): void
    {
        [$client, $worker, $post, $workerProfile] = $this->createHiringPair();

        Sanctum::actingAs($client);
        $this->postJson("/api/workers/{$workerProfile->id}/invitations", [
            'job_post_id' => $post->id,
            'message' => '¿Te interesa este trabajo?',
        ])->assertCreated()
            ->assertJsonPath('job_request.type', 'invitation');
        $this->postJson("/api/workers/{$workerProfile->id}/invitations", [
            'job_post_id' => $post->id,
        ])->assertConflict();

        $jobRequest = JobRequest::firstOrFail();
        Sanctum::actingAs(User::factory()->create(['role' => 'worker']));
        $this->postJson("/api/requests/{$jobRequest->id}/respond", [
            'action' => 'accept',
        ])->assertForbidden();

        Sanctum::actingAs($worker);
        $this->postJson("/api/requests/{$jobRequest->id}/respond", [
            'action' => 'accept',
        ])->assertOk()
            ->assertJsonPath('job_request.status', 'accepted');

        $conversationId = $jobRequest->conversation()->value('id');
        Sanctum::actingAs(User::factory()->create(['role' => 'worker']));
        $this->getJson("/api/conversations/{$conversationId}/messages")
            ->assertNotFound();
    }

    public function test_client_can_review_closed_contract_and_rating_is_visible_on_worker_profile(): void
    {
        [$client, $worker, $post, $workerProfile] = $this->createHiringPair();
        $jobRequest = JobRequest::create([
            'job_post_id' => $post->id,
            'worker_profile_id' => $workerProfile->id,
            'type' => 'application',
            'status' => 'accepted',
        ]);
        $post->update(['status' => 'in_progress']);

        Sanctum::actingAs($client);
        $this->getJson('/api/profile')
            ->assertOk()
            ->assertJsonPath('completed_jobs_count', 0);

        $this->postJson("/api/requests/{$jobRequest->id}/review", [
            'rating' => 5,
        ])->assertConflict();

        $this->postJson("/api/requests/{$jobRequest->id}/complete")
            ->assertOk()
            ->assertJsonPath('job_post.status', 'closed');
        $this->getJson('/api/profile')
            ->assertOk()
            ->assertJsonPath('completed_jobs_count', 1);
        $this->postJson("/api/requests/{$jobRequest->id}/review", [
            'rating' => 5,
            'comment' => 'Excelente trabajo.',
        ])->assertCreated()
            ->assertJsonPath('review.rating', 5);

        $this->postJson("/api/requests/{$jobRequest->id}/review", [
            'rating' => 4,
        ])->assertConflict();

        $workerResponse = $this->getJson("/api/workers/{$workerProfile->id}")
            ->assertOk()
            ->assertJsonPath('worker.reviews.0.rating', 5)
            ->assertJsonPath('worker.reviews.0.comment', 'Excelente trabajo.')
            ->assertJsonPath(
                'worker.reviews.0.client.client_profile.first_name',
                'Ana',
            );
        $this->assertEquals(5, $workerResponse->json('worker.reviews_avg_rating'));
        $this->assertSame(1, $workerResponse->json('worker.reviews_count'));

        $this->getJson('/api/workers')
            ->assertOk()
            ->assertJsonPath('data.0.reviews_avg_rating', 5)
            ->assertJsonPath('data.0.reviews_count', 1);

        Sanctum::actingAs($worker);
        $this->getJson('/api/profile')
            ->assertOk()
            ->assertJsonPath('profile.reviews.0.rating', 5)
            ->assertJsonPath('profile.reviews_avg_rating', 5)
            ->assertJsonPath('profile.reviews_count', 1)
            ->assertJsonPath(
                'profile.reviews.0.client.client_profile.first_name',
                'Ana',
            );
    }

    public function test_client_can_load_received_requests_with_worker_rating_summary(): void
    {
        [$client, , $post, $workerProfile] = $this->createHiringPair();
        JobRequest::create([
            'job_post_id' => $post->id,
            'worker_profile_id' => $workerProfile->id,
            'type' => 'application',
            'status' => 'pending',
        ]);

        Sanctum::actingAs($client);
        $this->getJson('/api/requests?folder=received')
            ->assertOk()
            ->assertJsonPath('data.0.worker_profile.first_name', 'Luis')
            ->assertJsonPath('data.0.worker_profile.years_experience', 3)
            ->assertJsonPath('data.0.worker_profile.reviews_count', 0);
    }

    public function test_only_client_can_complete_an_accepted_contract_and_repeated_completion_is_safe(): void
    {
        [$client, $worker, $post, $workerProfile] = $this->createHiringPair();
        $jobRequest = JobRequest::create([
            'job_post_id' => $post->id,
            'worker_profile_id' => $workerProfile->id,
            'type' => 'application',
            'status' => 'pending',
        ]);

        Sanctum::actingAs($client);
        $this->postJson("/api/requests/{$jobRequest->id}/complete")
            ->assertConflict();
        $this->assertSame('open', $post->fresh()->status);

        $jobRequest->update(['status' => 'accepted']);
        $post->update(['status' => 'in_progress']);

        Sanctum::actingAs($worker);
        $this->postJson("/api/requests/{$jobRequest->id}/complete")
            ->assertForbidden();
        $this->assertSame('in_progress', $post->fresh()->status);

        Sanctum::actingAs($client);
        $this->postJson("/api/requests/{$jobRequest->id}/complete")
            ->assertOk()
            ->assertJsonPath('job_post.status', 'closed');
        $this->assertSame('closed', $post->fresh()->status);

        $this->postJson("/api/requests/{$jobRequest->id}/complete")
            ->assertOk()
            ->assertJsonPath('job_post.status', 'closed');
    }

    public function test_client_can_contact_worker_without_creating_a_job_post(): void
    {
        [$client, $worker, , $workerProfile] = $this->createHiringPair();

        Sanctum::actingAs($worker);
        $this->postJson("/api/workers/{$workerProfile->id}/contacts", [
            'message' => 'Necesito reparar una fuga en la cocina.',
        ])->assertForbidden();

        Sanctum::actingAs($client);
        $this->postJson("/api/workers/{$workerProfile->id}/contacts", [
            'message' => 'Necesito reparar una fuga en la cocina.',
        ])->assertCreated()
            ->assertJsonPath('job_request.type', 'contact')
            ->assertJsonPath('job_request.job_post_id', null)
            ->assertJsonPath('job_request.status', 'pending');

        $jobRequest = JobRequest::firstOrFail();
        $this->assertNull($jobRequest->job_post_id);
        $this->assertSame($client->id, $jobRequest->client_id);

        $this->postJson("/api/workers/{$workerProfile->id}/contacts", [
            'message' => 'Quiero conversar sobre otro trabajo.',
        ])->assertConflict();

        $this->getJson('/api/requests?folder=sent')
            ->assertOk()
            ->assertJsonPath('data.0.type', 'contact')
            ->assertJsonPath('data.0.client.client_profile.first_name', 'Ana');

        Sanctum::actingAs($worker);
        $this->getJson('/api/requests?folder=received')
            ->assertOk()
            ->assertJsonPath('data.0.type', 'contact')
            ->assertJsonPath('data.0.message', 'Necesito reparar una fuga en la cocina.');

        $this->postJson("/api/requests/{$jobRequest->id}/respond", [
            'action' => 'accept',
        ])->assertOk()
            ->assertJsonPath('job_request.status', 'accepted')
            ->assertJsonPath('conversation.job_request_id', $jobRequest->id);

        $conversationId = $jobRequest->conversation()->value('id');
        Sanctum::actingAs(User::factory()->create(['role' => 'client']));
        $this->getJson("/api/conversations/{$conversationId}/messages")
            ->assertNotFound();

        Sanctum::actingAs($client);
        $this->postJson("/api/conversations/{$conversationId}/messages", [
            'body' => '¿Cuándo podrías venir?',
        ])->assertCreated();
    }

    public function test_direct_contact_must_be_hired_before_completion_and_can_be_reviewed(): void
    {
        [$client, $worker, , $workerProfile] = $this->createHiringPair();

        Sanctum::actingAs($client);
        $this->postJson("/api/workers/{$workerProfile->id}/contacts", [
            'message' => 'Necesito instalar una ducha nueva.',
        ])->assertCreated();
        $jobRequest = JobRequest::firstOrFail();

        Sanctum::actingAs(User::factory()->create(['role' => 'client']));
        $this->postJson("/api/requests/{$jobRequest->id}/hire")
            ->assertForbidden();

        Sanctum::actingAs($client);
        $this->postJson("/api/requests/{$jobRequest->id}/hire")
            ->assertConflict();
        $this->postJson("/api/requests/{$jobRequest->id}/complete")
            ->assertConflict();

        Sanctum::actingAs($worker);
        $this->postJson("/api/requests/{$jobRequest->id}/respond", [
            'action' => 'accept',
        ])->assertOk();

        Sanctum::actingAs($client);
        $this->postJson("/api/requests/{$jobRequest->id}/hire")
            ->assertOk()
            ->assertJsonPath('job_request.status', 'accepted');
        $this->assertNotNull($jobRequest->fresh()->hired_at);

        $this->postJson("/api/requests/{$jobRequest->id}/complete")
            ->assertOk()
            ->assertJsonPath('job_request.status', 'completed')
            ->assertJsonPath('job_post', null);
        $this->assertNotNull($jobRequest->fresh()->completed_at);
        $this->getJson('/api/profile')
            ->assertOk()
            ->assertJsonPath('completed_jobs_count', 1);

        $this->postJson("/api/requests/{$jobRequest->id}/review", [
            'rating' => 4,
            'comment' => 'Buen trabajo.',
        ])->assertCreated()
            ->assertJsonPath('review.rating', 4);

        $this->getJson("/api/workers/{$workerProfile->id}")
            ->assertOk()
            ->assertJsonPath('worker.reviews.0.rating', 4);
    }

    private function createHiringPair(): array
    {
        $client = User::factory()->create(['role' => 'client']);
        ClientProfile::create([
            'user_id' => $client->id,
            'first_name' => 'Ana',
            'last_name' => 'Cliente',
            'phone' => '900000001',
            'district' => 'Tacna',
        ]);
        $worker = User::factory()->create(['role' => 'worker']);
        $workerProfile = WorkerProfile::create([
            'user_id' => $worker->id,
            'first_name' => 'Luis',
            'last_name' => 'Trabajador',
            'phone' => '900000002',
            'district' => ['Tacna'],
            'description' => 'Experiencia en reparaciones.',
            'years_experience' => 3,
            'is_available' => true,
        ]);
        $post = JobPost::create([
            'user_id' => $client->id,
            'title' => 'Reparar una tubería',
            'description' => 'Hay una fuga en la cocina.',
            'district' => 'Tacna',
            'urgency' => 'urgent',
            'status' => 'open',
        ]);

        return [$client, $worker, $post, $workerProfile];
    }
}
