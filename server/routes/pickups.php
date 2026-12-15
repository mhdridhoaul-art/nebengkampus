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
    Route::post('/coordination/phone', function(Request $r) {
        $raw = $r->validate(['phone'=>'present|nullable|string|max:24'])['phone'] ?? '';
        $uid = $r->user()->id;
        DB::transaction(function () use ($uid,$raw) {
            lockStudentRole($uid);
            $key = ['user_id'=>$uid];
            DB::table('contact_grants')->where($key)->delete();
            if ($raw === '') {
                DB::table('ride_contacts')->where($key)->delete();
                return;
            }
            $phone = preg_replace('/^(?:0|[+]62)/','62',str_replace([' ','-'],'',$raw));
            abort_unless(preg_match('/^628[0-9]{8,11}$/D',$phone),422,'Periksa nomor WhatsApp Indonesia.');
            DB::table('ride_contacts')->updateOrInsert($key,[
                'phone'=>'','encrypted_phone'=>Crypt::encryptString($phone),
            ]);
        },3);
        return response()->noContent();
    });

    Route::post('/coordination/{ride}/share', function(Request $r,int $ride) {
        $data = $r->validate(['booking_id'=>'required|integer','share'=>'required|boolean']);
        $uid = $r->user()->id;
        DB::transaction(function () use ($uid,$ride,$data) {
            $user = lockStudentRole($uid);
            $trip = DB::table('rides')->where('id',$ride)->lockForUpdate()->first();
            abort_unless($trip && $trip->state === 'active',409);
            $booking = DB::table('bookings')->where('ride_id',$ride)
                ->where('id',$data['booking_id'])->lockForUpdate()->first();
            abort_unless($booking,409,'Pesanan berubah. Segarkan halaman.');
            abort_unless(($user->active_role === 'driver' && (int)$trip->driver_id === (int)$uid)
                || ($user->active_role === 'passenger' && $booking->passenger === 'user:'.$uid),403);
            $key = ['user_id'=>$uid,'booking_id'=>$booking->id];
            if ($data['share']) {
                abort_unless(DB::table('ride_contacts')->where('user_id',$uid)
                    ->whereNotNull('encrypted_phone')->exists(),409,'Simpan nomor dahulu.');
                if (!DB::table('contact_grants')->where($key)->exists()) {
                    DB::table('contact_grants')->insert($key);
                }
            } else {
                DB::table('contact_grants')->where($key)->delete();
            }
        },3);
        return response()->noContent();
    })->whereNumber('ride');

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
            ->leftJoin('contact_grants as g',function($j) use ($driver) {
                $j->on('g.booking_id','=','b.id')->on('g.user_id','=',$driver ? 'u.id' : 'd.id');
            })
            ->leftJoin('ride_contacts as c','c.user_id','=','g.user_id')
            ->leftJoin('contact_grants as mine',function($j) use ($id) {
                $j->on('mine.booking_id','=','b.id')->where('mine.user_id',$id);
            })
            ->leftJoin('pickup_requests as p',function($j){
                $j->on('p.ride_id','=','r.id')->on('p.user_id','=','u.id')->where('p.status','accepted');
            })
            ->where('r.state','active')->where($driver ? 'r.driver_id' : 'u.id',$id)
            ->select('r.id as ride_id','r.origin','r.destination','r.depart','r.fee','b.stop','p.link','b.id as booking_id',
                'mine.user_id as sharing','c.encrypted_phone',
                $driver ? 'u.name' : 'd.name')->orderBy('r.depart')->get();
        foreach ($rides as $ride) {
            $ride->sharing = $ride->sharing !== null;
            $cipher = $ride->encrypted_phone;
            unset($ride->encrypted_phone);
            $ride->phone = $cipher === null ? null : Crypt::decryptString($cipher);
            $ride->due = $ride->depart <= $now;
        }
        if (!$driver) {
            foreach ($requests->concat($rides) as $item) {
                unset($item->link);
            }
        }
        return response()->json(['driver'=>$driver,'requests'=>$requests,'rides'=>$rides,
            'has_phone'=>DB::table('ride_contacts')->where('user_id',$id)->whereNotNull('encrypted_phone')->exists()])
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
