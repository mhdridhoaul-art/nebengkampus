<?php
use Illuminate\Support\Facades\Crypt;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Route;

function studentFare(int $m): int {
    return match (true) {
        $m <= 1000 => 3000, $m <= 2000 => 4000, $m <= 3000 => 5000,
        $m <= 5000 => 6000, $m <= 7000 => 7000,
        default => intdiv($m + 999, 1000) * 1000,
    };
}

function checkRideFee(array &$data): void {
    $a = DB::table('pickup_points')->where('name',$data['origin'])->first();
    $b = DB::table('pickup_points')->where('name',$data['destination'])->first();
    $m = (int)$data['fare_m'];
    abort_if(strcasecmp($data['origin'],$data['destination']) === 0,422,'Tujuan harus berbeda.');
    if ($a && $b) {
        $h = sin(deg2rad($a->latitude-$b->latitude)/2)**2
            + cos(deg2rad($a->latitude))*cos(deg2rad($b->latitude))
            * sin(deg2rad($a->longitude-$b->longitude)/2)**2;
        $line = (int)round(12742000*asin(sqrt(min(1,$h))));
        if (!$data['by_road']) {
            $m = $line;
        }
    } else {
        abort_unless($data['by_road'],422,'Isi jarak jalan untuk lokasi baru.');
    }
    abort_if($m < 1 || $m > 100000,422,'Jarak harus antara 1 meter dan 100 km.');
    $data['fare_m'] = $m;
    $base = studentFare($m);
    abort_if($data['fee'] > intdiv($base*12,10),422,'Iuran melebihi batas 120%.');
}

function rejectRemaining(int $ride): void {
    DB::table('pickup_requests')->where('ride_id',$ride)->where('status','pending')
        ->update(['status'=>'rejected','link'=>null]);
}

Route::middleware('auth:sanctum')->group(function () {
    Route::post('/coordination/chat/{booking}', function (Request $request, int $booking) {
        $user = $request->user();
        abort_if($user->is_admin,403);
        $uid = (int) $user->id;
        $input = $request->validate([
            'after'=>'required|integer|min:0',
            'message'=>'sometimes|required|string|max:500',
            'nonce'=>'required_with:message|uuid',
        ]);
        $rideId = DB::table('bookings')->where('id',$booking)->value('ride_id');
        abort_if(!$rideId,410);
        return DB::transaction(function () use ($booking,$rideId,$uid,$user,$input) {
            // Follow the ride lock order used by cancellation and completion.
            $ride = DB::table('rides')->where('id',$rideId)->lockForUpdate()->first();
            $seat = DB::table('bookings')->where('id',$booking)->where('ride_id',$rideId)
                ->lockForUpdate()->first();
            abort_unless($seat && $ride && $ride->state === 'active',410);
            abort_unless(($user->active_role === 'driver' && (int)$ride->driver_id === $uid)
                || ($user->active_role === 'passenger' && $seat->passenger === 'user:'.$uid),403);
            $messages = DB::table('booking_messages')->where('booking_id',$booking);
            $after = (int)$input['after'];
            if ($after > 0) {
                abort_unless((clone $messages)->where('id',$after)->exists(),409);
                (clone $messages)->where('sender_id','<>',$uid)->where('id','<=',$after)
                    ->where('seen',false)->update(['seen'=>true]);
            }
            if (isset($input['message'])) {
                $key = ['booking_id'=>$booking,'sender_id'=>$uid,'nonce'=>$input['nonce']];
                if (!(clone $messages)->where($key)->exists()) {
                    abort_if((clone $messages)->where('sender_id',$uid)
                        ->where('sent_at','>=',now('UTC')->subMinute())->count() >= 30,429);
                    DB::table('booking_messages')->insert($key + [
                        'ciphertext'=>Crypt::encryptString($input['message']),
                        'sent_at'=>now('UTC'),
                    ]);
                }
            }
            $rows = (clone $messages)->where('id','>',$after)->orderBy('id')->limit(100)->get()
                ->map(fn ($m) => [
                    'id'=>(int)$m->id, 'mine'=>(int)$m->sender_id === $uid,
                    'text'=>Crypt::decryptString($m->ciphertext),
                    'time'=>substr($m->sent_at,0,10).'T'.substr($m->sent_at,11,8).'Z',
                ]);
            return response()->json(['messages'=>$rows])->header('Cache-Control','private, no-store');
        },3);
    })->whereNumber('booking')->middleware('throttle:90,1');

    Route::get('/coordination', function(Request $r) {
        $user = $r->user();
        abort_if($user->is_admin,403);
        $driver = $user->active_role === 'driver';
        $id = $user->id;
        $now = now('UTC')->toDateTimeString();
        $requests = DB::table('pickup_requests as p')->join('rides as r','r.id','=','p.ride_id')
            ->join('users as u','u.id','=','p.user_id')
            ->where($driver ? 'r.driver_id' : 'p.user_id',$id)
            ->where('r.state','active')->where('r.depart','>',$now)
            ->whereIn('p.status',$driver ? ['pending'] : ['pending','rejected'])
            ->select('p.*','r.origin','r.destination','r.depart','r.fee','u.name')
            ->orderByDesc('p.id')->get();
        $rides = DB::table('bookings as b')->join('rides as r','r.id','=','b.ride_id')
            ->join('users as u',DB::raw(DB::connection()->getDriverName() === 'sqlite'
                ? "'user:' || u.id" : "CONCAT('user:', u.id)"),'=','b.passenger')
            ->join('users as d','d.id','=','r.driver_id')
            ->leftJoin('pickup_requests as p',function($j){
                $j->on('p.ride_id','=','r.id')->on('p.user_id','=','u.id')->where('p.status','accepted');
            })
            ->where('r.state','active')->where($driver ? 'r.driver_id' : 'u.id',$id)
            ->select('r.id as ride_id','r.origin','r.destination','r.depart','r.fee','b.stop','p.link','b.id as booking_id',
                $driver ? 'u.name' : 'd.name')->orderBy('r.depart')->get();
        $counts = DB::table('booking_messages')->whereIn('booking_id',$rides->pluck('booking_id'))
            ->where('sender_id','<>',$id)->where('seen',false)->groupBy('booking_id')
            ->selectRaw('booking_id, count(*) as total')->pluck('total','booking_id');
        foreach ($rides as $ride) {
            $ride->unread = (int)($counts[$ride->booking_id] ?? 0);
            $ride->due = $ride->depart <= $now;
        }
        if (!$driver) {
            foreach ($requests->concat($rides) as $item) {
                unset($item->link);
            }
        }
        return response()->json(['driver'=>$driver,'requests'=>$requests,'rides'=>$rides])
            ->header('Cache-Control','private, no-store');
    });

    Route::post('/coordination/{ride}/{action}', function(Request $r,int $ride,string $action) {
        $uid = $r->user()->id;
        $pass = in_array($action,['ask','withdraw'],true);
        if ($action === 'ask') {
            requireApproval($r,'KTM');
            $r->validate(['stop'=>'required|string|max:80','link'=>['required','string','max:1500',
                'regex:~^https://(?:maps[.]app[.]goo[.]gl/[a-zA-Z0-9_-]+|goo[.]gl/maps/[a-zA-Z0-9_-]+|(?:www[.])?google[.]com/maps/[^[:space:]]+|maps[.]google[.]com/[?]q=[^[:space:]]+)(?:[?][^[:space:]]+)?$~D']]);
        } else {
            $r->validate(['request_id'=>'required|integer']);
        }
        return DB::transaction(function() use($r,$uid,$ride,$action,$pass) {
            lockStudentRole($uid,$pass ? 'passenger':'driver');
            $trip = DB::table('rides')->where('id',$ride)->lockForUpdate()->first();
            abort_unless($trip && $trip->flexible && $trip->vehicle === 'Motor' && (int)$trip->seats === 1
                && $trip->state === 'active' && $trip->depart > now('UTC')->toDateTimeString(),409,'Perjalanan ditutup.');
            abort_if($pass === ((int)$trip->driver_id === (int)$uid),403);
            $q = DB::table('pickup_requests')->where('ride_id',$ride);
            if ($action === 'ask') {
                abort_if(DB::table('bookings')->where('ride_id',$ride)->exists(),409,'Kursi sudah terisi.');
                abort_if($q->where('user_id',$uid)->exists(),409,'Pengajuan sudah ada. Cek menu Jemput.');
                DB::table('pickup_requests')->insert(['ride_id'=>$ride,'user_id'=>$uid,
                    'stop'=>$r->input('stop'),'link'=>$r->input('link')]);
            } else {
                $q->where('id',$r->input('request_id'))->where('status','pending');
                $p = (clone $q)->lockForUpdate()->first();
                abort_unless($p,409,'Pengajuan sudah berubah.');
                if ($action === 'withdraw') {
                    abort_unless((int)$p->user_id === (int)$uid,403);
                    $q->delete();
                } elseif ($action === 'reject') {
                    $q->update(['status'=>'rejected','link'=>null]);
                } else {
                    lockStudentRole($p->user_id,'passenger');
                    abort_unless(DB::table('verifications')->where('user_id',$p->user_id)->where('kind','KTM')
                        ->where('status','Disetujui')->exists(),403,'KTM belum disetujui.');
                    abort_if(DB::table('bookings')->where('ride_id',$ride)->exists(),409,'Kursi sudah terisi.');
                    DB::table('bookings')->insert(['ride_id'=>$ride,'passenger'=>'user:'.$p->user_id,'stop'=>$p->stop]);
                    $q->update(['status'=>'accepted']);
                    rejectRemaining($ride);
                }
            }
            return response()->noContent();
        },3);
    })->whereNumber('ride')->whereIn('action',['ask','withdraw','accept','reject']);
});
