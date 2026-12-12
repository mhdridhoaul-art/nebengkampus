<?php

namespace Database\Seeders;

use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;

class AdminSeeder extends Seeder
{
    public function run(): void
    {
        if (!app()->environment('local')) {
            $this->command->error('Seeder ini khusus lingkungan lokal.');
            return;
        }

        $email = 'admin@nebengkampus.test';

        $existing = DB::table('users')
            ->where('email', $email)
            ->first();

        if ($existing) {
            $this->command->info(
                $existing->is_admin
                    ? 'Akun admin sudah tersedia.'
                    : 'Email sudah digunakan akun lain.'
            );
            return;
        }

        $password = $this->command->secret(
            'Masukkan password admin (minimal 8 karakter)'
        );

        if (!$password || strlen($password) < 8) {
            $this->command->error('Password minimal 8 karakter.');
            return;
        }

        DB::table('users')->insert([
            'name' => 'Admin NebengKampus',
            'email' => $email,
            'nim' => null,
            'password' => Hash::make($password),
            'is_admin' => true,
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $this->command->info('Akun admin berhasil dibuat!');
    }
}