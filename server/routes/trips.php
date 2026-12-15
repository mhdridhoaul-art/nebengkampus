<?php

use Illuminate\Http\Request;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Route;

Route::middleware('auth:sanctum')->group(function () {
    Route::post('/trips/{id}/{action}', function (Request $request, int $id, string $action) {
        abort_if($request->user()->is_admin, 403);
        DB::transaction(function () use ($request, $id, $action) {
            $ride = DB::table('rides')->where('id', $id)->lockForUpdate()->first();
            abort_unless($ride, 404);
            abort_unless((int) $ride->driver_id === (int) $request->user()->id, 403);
            abort_unless($ride->state === 'active', 409);
            if ($action === 'finish') {
                abort_if(Carbon::parse($ride->depart, 'UTC')->isFuture(), 409);
            }
            DB::table('contact_grants')->whereIn('booking_id',
                DB::table('bookings')->where('ride_id',$id)->select('id'))->delete();
            DB::table('pickup_requests')->where('ride_id', $id)->delete();
            DB::table('rides')->where('id', $id)->update([
                'closed_at'=>now('UTC')->format('Y-m-d H:i:s.u'),
                'state' => $action === 'finish' ? 'completed' : 'cancelled',
            ]);
        }, 3);
        return response()->noContent();
    })->whereNumber('id')->whereIn('action', ['finish','cancel']);

    Route::get('/trips', fn (Request $request) => tripActivity($request));

    Route::post('/trips/hide', function (Request $request) {
        abort_if($request->user()->is_admin, 403);
        $data = $request->validate([
            'entries'=>'required|array|min:1',
            'entries.*'=>'required|string|distinct|max:48',
        ]);
        return DB::transaction(function () use ($request, $data) {
            $uid = $request->user()->id;
            abort_unless(in_array($request->query('role'), ['passenger','driver'], true),422);
            lockStudentRole($uid, $request->query('role'));
            $allowed = collect(tripActivity($request))->whereStrict('active',false)->pluck('entry');
            abort_if(collect($data['entries'])->diff($allowed)->isNotEmpty(),409);
            foreach (array_chunk($data['entries'], 300) as $chunk) {
                DB::table('hidden_trip_history')->insert(array_map(
                    fn ($entry) => ['user_id'=>$uid, 'entry'=>$entry], $chunk
                ));
            }
            return response()->noContent();
        }, 3);
    });
});

function tripActivity(Request $request): array
{
    $uid = $request->user()->id;
    $admin = (bool) $request->user()->is_admin;
    $role = $admin ? 'admin' : $request->user()->active_role;
    abort_unless($request->query('role', $role) === $role,403,'Peran sudah berubah.');
    $hidden = $admin ? [] : array_flip(DB::table('hidden_trip_history')
        ->where('user_id',$uid)->pluck('entry')->all());
    $key = 'user:'.$uid;
    $rows = DB::table('rides as r')->leftJoin('users as d','r.driver_id','=','d.id')
        ->where(function ($query) use ($uid, $key, $admin) {
            if ($admin) { return; }
            $query->where('r.driver_id', $uid);
            foreach (['bookings','cancelled_bookings'] as $table) {
                $query->orWhereExists(fn ($q) => $q->from($table)
                    ->whereColumn('ride_id','r.id')->where('passenger',$key));
            }
        })->orderByDesc('r.depart')->get(['r.*','d.name as driver']);
    $bookings = DB::table('bookings')->whereIn('ride_id',$rows->pluck('id'))->get();
    $cancelled = DB::table('cancelled_bookings')
        ->when(!$admin, fn ($q) => $q->where('passenger',$key))->get();
    $names = DB::table('users')->whereIn('id',$bookings->concat($cancelled)->map(
        fn ($b) => (int) substr($b->passenger,5)
    ))->pluck('name','id');
    $links = collect();
    if (!$admin && $role === 'driver') {
        $links = DB::table('pickup_requests')
            ->where('status', 'accepted')
            ->whereIn('ride_id', $rows->where('driver_id', $uid)->where('state', 'active')->pluck('id'))
            ->get()->keyBy('ride_id');
    }
    $byRide = $bookings->groupBy('ride_id');
    $past = $cancelled->groupBy('ride_id');
    $result = [];
    foreach ($rows as $r) {
        $own = (int) $r->driver_id === (int) $uid;
        $list = $byRide->get($r->id,collect());
        $my = $list->firstWhere('passenger',$key);
        $depart = Carbon::parse($r->depart,'UTC');
        $future = $depart->isFuture();
        $base = [
            'id'=>$r->id, 'route'=>$r->origin.' → '.$r->destination,
            'depart'=>$depart->toIso8601String(), 'fee'=>$r->fee, 'own'=>$own,
            'driver'=>$r->driver ?? 'Demo',
        ];
        if ($admin || ($own && $role !== 'passenger') || ($my && $role !== 'driver')) {
            if (!$admin && $own && $role === 'driver' && $r->state === 'active' && $list->isNotEmpty()) {
                $booking = $list->first();
                $pickup = $links->get($r->id);
                $base['stop'] = $booking->stop;
                if ($pickup && $booking->passenger === 'user:'.$pickup->user_id) {
                    $base['link'] = $pickup->link;
                }
            }
            $status = match ($r->state) {
                'completed'=>'Selesai', 'cancelled'=>'Dibatalkan pengemudi',
                default=>!$future ? 'Menunggu penyelesaian' :
                    (($own || $admin) ? ($list->count() >= $r->seats ? 'Penuh' : 'Tersedia') : 'Dipesan'),
            };
            $result[] = $base + [
                'entry'=>'ride-'.$r->id, 'event'=>$r->closed_at,
                'status'=>$status, 'active'=>$r->state === 'active', 'future'=>$future,
                'detail'=>($own || $admin) ? $list->map(fn ($b) =>
                    ($names[(int) substr($b->passenger,5)] ?? 'Demo').($r->state === 'active' ? ' · '.$b->stop : '')
                )->implode("\n") : ($r->state === 'active' ? 'Jemput di '.$my->stop : ''),
            ];
        }
        if ($role === 'driver') { continue; }
        foreach ($past->get($r->id,[]) as $old) {
            $result[] = $base + ['entry'=>'cancel-'.$old->id,'event'=>$old->cancelled_at,'status'=>$admin ? 'Dibatalkan penumpang' : 'Pesanan kamu batalkan',
                'cancelled_at'=>Carbon::parse($old->cancelled_at,'UTC')->toIso8601String(),'active'=>false,
                'detail'=>$admin ? ($names[(int) substr($old->passenger,5)] ?? 'Demo') : ''];
        }
    }
    $visible = array_values(array_filter($result, fn ($item) =>
        $item['active'] || !isset($hidden[$item['entry']])
    ));
    usort($visible, function ($a, $b) {
        // Only legacy rides lack a recorded closing time.
        return (($b['event'] !== null) <=> ($a['event'] !== null))
            ?: strcmp($b['event'] ?? $b['depart'], $a['event'] ?? $a['depart'])
            ?: strnatcmp($b['entry'], $a['entry']);
    });
    foreach ($visible as &$item) {
        if (!$item['active']) {
            unset($item['stop'],$item['link']);
        }
        if ($item['event'] !== null) {
            $item['event'] = Carbon::parse($item['event'],'UTC')->toIso8601String();
        }
    }
    unset($item);
    return $visible;
}
