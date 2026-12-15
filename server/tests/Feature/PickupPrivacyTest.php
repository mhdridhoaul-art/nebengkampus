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
    public function test_chat_is_private_and_bound_to_one_booking(): void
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
        $chat = "$api/chat/$id";
        $payload = ['after'=>0,'message'=>'Tunggu di gerbang','nonce'=>(string) \Illuminate\Support\Str::uuid()];
        Sanctum::actingAs($pass);
        $this->postJson($chat,$payload)->assertOk()->assertJsonPath('messages.0.mine',true);
        $this->postJson($chat,$payload)->assertOk()->assertJsonCount(1,'messages');
        $row = DB::table('booking_messages')->first();
        $this->assertNotSame($payload['message'],$row->ciphertext);
        $this->assertSame($payload['message'],Crypt::decryptString($row->ciphertext));
        Sanctum::actingAs($other);
        $this->postJson($chat,['after'=>0])->assertForbidden();
        $this->postJson($chat,$payload)->assertForbidden();
        Sanctum::actingAs(User::factory()->create(['is_admin'=>true]));
        $this->postJson($chat,['after'=>0])->assertForbidden();
        Sanctum::actingAs($driver);
        $this->getJson($api)->assertOk()->assertJsonPath('rides.0.unread',1)
            ->assertJsonMissingPath('rides.0.phone')->assertJsonPath('rides.0.stop','Royal Plaza');
        $this->postJson($chat,['after'=>0])->assertJsonPath('messages.0.text',$payload['message']);
        $this->postJson($chat,['after'=>$row->id])->assertJsonCount(0,'messages');
        $this->getJson($api)->assertJsonPath('rides.0.unread',0);
        DB::table('bookings')->where('id',$id)->delete();
        $this->assertDatabaseCount('booking_messages',0);
        $second = DB::table('bookings')->insertGetId($booking);
        $this->postJson($chat,$payload)->assertStatus(410);
        $chat = "$api/chat/$second";
        $this->postJson($chat,['after'=>0])->assertJsonCount(0,'messages');
        $this->postJson($chat,$payload)->assertOk();
        $this->postJson("/api/trips/$ride/finish")->assertNoContent();
        $this->postJson($chat,$payload)->assertStatus(410);
        $this->getJson('/api/trips')->assertJsonMissingPath('0.stop')->assertJsonMissingPath('0.link');
        $this->artisan('chat:purge')->assertExitCode(0);
        $this->assertDatabaseCount('booking_messages',1);
        $this->travel(25)->hours();
        $this->artisan('chat:purge')->assertExitCode(0);
        $this->assertDatabaseCount('booking_messages',0);
    }
}
