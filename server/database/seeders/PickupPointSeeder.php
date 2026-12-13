<?php

namespace Database\Seeders;

use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;

class PickupPointSeeder extends Seeder
{
    public function run(): void
    {
        // OpenStreetMap via Mapcarta: Royal Plaza, Gedung G2 FEB, Graha UNESA.
        DB::table('pickup_points')->upsert([
            [
                'name' => 'Royal Plaza',
                'latitude' => -7.309140,
                'longitude' => 112.734230,
            ],
            [
                'name' => 'UNESA Ketintang',
                'latitude' => -7.314050,
                'longitude' => 112.728400,
            ],
            [
                'name' => 'UNESA Lidah Wetan',
                'latitude' => -7.299060,
                'longitude' => 112.665750,
            ],
        ], ['name'], ['latitude', 'longitude']);
    }
}