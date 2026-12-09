<?php

namespace Database\Seeders;

use App\Models\User;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\Hash;
use InvalidArgumentException;

class AdminSeeder extends Seeder
{
    public function run(): void
    {
        $email = config('admin.email');
        $password = config('admin.password');

        if (! is_string($email) || ! filter_var($email, FILTER_VALIDATE_EMAIL)) {
            throw new InvalidArgumentException('Set a valid ADMIN_EMAIL before seeding the administrator.');
        }

        if (! is_string($password) || strlen($password) < 12) {
            throw new InvalidArgumentException('Set an ADMIN_PASSWORD with at least 12 characters before seeding the administrator.');
        }

        User::firstOrCreate(
            ['email' => $email],
            [
                'name' => 'Administrador TuOficio',
                'password' => Hash::make($password),
                'role' => 'admin',
            ]
        );
    }
}
