<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\DB;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class PickupPrivacyTest extends TestCase
{
    use RefreshDatabase;

    #[\PHPUnit\Framework\Attributes\RunInSeparateProcess]
    #[\PHPUnit\Framework\Attributes\PreserveGlobalState(false)]
    public function test_sharing_is_optional_and_bound_to_a_booking(): void
    {
        $driver = User::factory()->create(['active_role'=>'driver']);
        $pass = User::factory()->create(['active_role'=>'passenger']);
        $other = User::factory()->create(['active_role'=>'passenger']);
        $ride = DB::table('rides')->insertGetId([
            'origin'=>'Royal Plaza','destination'=>'UNESA Ketintang','stops'=>'["Royal Plaza"]',
            'depart'=>now('UTC')->subMinute(),'driver_id'=>$driver->id,'seats'=>1,'fee'=>3000,
        ]);
        $booking = ['passenger'=>'user:'.$pass->id,'ride_id'=>$ride,'stop'=>'Royal Plaza'];
        $id = DB::table('bookings')->insertGetId($booking);
        $api = '/api/coordination';
        $grant = ['booking_id'=>$id,'share'=>true];
        DB::table('ride_contacts')->insert(['user_id'=>$pass->id,'phone'=>'6281234567890']);
        $migration = require database_path('migrations/2026_12_15_130000_protect_contacts.php');
        $migration->up();
        $legacy = DB::table('ride_contacts')->first();
        $this->assertSame('', $legacy->phone);
        $this->assertSame('6281234567890', Crypt::decryptString($legacy->encrypted_phone));
        Sanctum::actingAs($pass);
        $this->postJson("$api/phone",['phone'=>'081234567890'])->assertNoContent();
        $row = DB::table('ride_contacts')->first();
        $this->assertSame('', $row->phone);
        $this->assertSame('6281234567890', Crypt::decryptString($row->encrypted_phone));
        Sanctum::actingAs($driver);
        $this->getJson($api)->assertOk()->assertJsonPath('rides.0.phone',null)
            ->assertJsonPath('rides.0.stop','Royal Plaza')->assertJsonPath('rides.0.due',true);
        Sanctum::actingAs($other);
        $this->postJson("$api/$ride/share",$grant)->assertForbidden();
        $this->getJson($api)->assertJsonCount(0,'rides');
        Sanctum::actingAs($pass);
        $this->postJson("$api/$ride/share",$grant)->assertNoContent();
        Sanctum::actingAs($driver);
        $this->getJson($api)->assertJsonPath('rides.0.phone','6281234567890');
        Sanctum::actingAs($pass);
        $this->postJson("$api/$ride/share",['booking_id'=>$id,'share'=>false])->assertNoContent();
        $this->assertDatabaseCount('contact_grants',0);
        $this->postJson("$api/$ride/share",$grant)->assertNoContent();
        DB::table('bookings')->where('id',$id)->delete();
        $this->assertDatabaseCount('contact_grants',0);
        $second = DB::table('bookings')->insertGetId($booking);
        $this->postJson("$api/$ride/share",$grant)->assertStatus(409);
        $this->postJson("$api/$ride/share",['booking_id'=>$second,'share'=>true])->assertNoContent();
        Sanctum::actingAs($driver);
        $this->postJson("/api/trips/$ride/finish")->assertNoContent();
        $this->assertDatabaseCount('contact_grants',0);
        $this->getJson($api)->assertJsonCount(0,'rides');
        $this->getJson('/api/trips')->assertJsonMissingPath('0.stop')->assertJsonMissingPath('0.link');
        Sanctum::actingAs($pass);
        $this->postJson("$api/phone",['phone'=>''])->assertNoContent();
        $this->assertDatabaseCount('ride_contacts',0);
    }
}
