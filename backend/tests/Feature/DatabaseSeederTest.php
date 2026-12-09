<?php

namespace Tests\Feature;

use App\Models\Trade;
use App\Models\User;
use Database\Seeders\AdminSeeder;
use Database\Seeders\TradeSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use InvalidArgumentException;
use Tests\TestCase;

class DatabaseSeederTest extends TestCase
{
    use RefreshDatabase;

    public function test_trade_seeder_inserts_requested_trades_once(): void
    {
        $seeder = new TradeSeeder;
        $seeder->run();
        $seeder->run();

        $this->assertDatabaseCount('trades', 13);
        $this->assertSame(
            [
                'Albañil',
                'Carpintero',
                'Cerrajero',
                'Cocinero',
                'Electricista',
                'Gasfitero',
                'Jardinero',
                'Limpieza',
                'Paseador',
                'Pintor',
                'Soldador',
                'Techador',
                'Yesero',
            ],
            Trade::query()->orderBy('name')->pluck('name')->all(),
        );
    }

    public function test_admin_seeder_uses_configured_credentials_and_is_idempotent(): void
    {
        config([
            'admin.email' => 'remote-admin@example.test',
            'admin.password' => 'a-strong-password-not-shared',
        ]);

        $seeder = new AdminSeeder;
        $seeder->run();

        $admin = User::where('email', 'remote-admin@example.test')->firstOrFail();
        $this->assertSame('admin', $admin->role);
        $this->assertTrue(Hash::check('a-strong-password-not-shared', $admin->password));

        $admin->update(['password' => Hash::make('manually-updated-password')]);
        $seeder->run();

        $this->assertTrue(Hash::check('manually-updated-password', $admin->fresh()->password));
        $this->assertDatabaseCount('users', 1);
    }

    public function test_admin_seeder_requires_a_valid_email_and_strong_password(): void
    {
        config(['admin.email' => null, 'admin.password' => null]);

        try {
            (new AdminSeeder)->run();
            $this->fail('The admin seeder should reject missing credentials.');
        } catch (InvalidArgumentException $exception) {
            $this->assertStringContainsString('ADMIN_EMAIL', $exception->getMessage());
        }

        config(['admin.email' => 'admin@example.test', 'admin.password' => 'short']);

        $this->expectException(InvalidArgumentException::class);
        $this->expectExceptionMessage('ADMIN_PASSWORD');
        (new AdminSeeder)->run();
    }
}
