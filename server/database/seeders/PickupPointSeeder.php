<?php

namespace Database\Seeders;

use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;

class PickupPointSeeder extends Seeder
{
    public function run(): void
    {
        DB::table('pickup_points')->insertOrIgnore([
            [
                'name' => 'Royal Plaza',
                'latitude' => -7.316000,
                'longitude' => 112.737000,
            ],
            [
                'name' => 'UNESA Ketintang',
                'latitude' => -7.312000,
                'longitude' => 112.727000,
            ],
        ]);
    }
}