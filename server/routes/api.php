<?php

use App\Http\Controllers\AuthController;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Route;
use Illuminate\Support\Carbon;

Route::post('/register', [AuthController::class, 'register'])->middleware('throttle:5,1');
Route::post('/login', [AuthController::class, 'login'])->middleware('throttle:10,1');

Route::middleware('auth:sanctum')->group(function () {
    Route::get('/me', [AuthController::class, 'me']);
    Route::post('/logout', [AuthController::class, 'logout']);
});

Route::get('/pickup-points', function () {
    return DB::table('pickup_points')
        ->select('id', 'name', 'latitude', 'longitude')
        ->orderBy('name')
        ->get();
});

Route::middleware('auth:sanctum')->group(function () {
    Route::get('/rides', function (Request $request) {
        $passenger = 'user:'.$request->user()->getKey();
        $bookings = DB::table('bookings')->whereColumn('ride_id', 'rides.id');

        return DB::table('rides')->leftJoin('users as drivers', 'drivers.id', '=', 'rides.driver_id')
            ->select('rides.*', 'drivers.name as driver_name')
            ->selectSub((clone $bookings)->selectRaw('COUNT(*)'), 'total')
            ->selectSub((clone $bookings)->select('stop')->where('passenger', $passenger), 'booked')
            ->where('depart', '>', now('UTC'))->orderBy('depart')->orderBy('rides.id')->get()
            ->map(function ($ride) use ($request) {
                $ride->is_driver = (string) $ride->driver_id === (string) $request->user()->getKey();
                $ride->free = $ride->seats - $ride->total;
                unset($ride->total);
                $ride->stops = json_decode($ride->stops, true);
                $ride->depart = Carbon::parse($ride->depart, 'UTC')->toIso8601String();
                return $ride;
            });
    });

    Route::post('/rides', function (Request $req) {
        $data = $req->validate([
            'origin' => 'required|string|max:80',
            'destination' => 'required|string|max:80',
            'stops' => 'required|array|min:1|max:6',
            'stops.*' => 'required|string|distinct|max:80',
            'depart' => 'required|date|after:now',
            'seats' => 'required|integer|between:1,6',
            'fee' => 'required|integer|between:0,100000',
        ]);
        $data['driver_id'] = $req->user()->getKey();
        $data['depart'] = Carbon::parse($data['depart'])->utc()->toDateTimeString();
        $data['stops'] = json_encode($data['stops'], JSON_THROW_ON_ERROR);

        return response()->json(['id' => DB::table('rides')->insertGetId($data)], 201);
    });

    Route::post('/rides/{id}/book', function (Request $request, int $id) {
        $passenger = 'user:'.$request->user()->getKey();
        $stop = $request->validate(['stop' => 'required|string|max:80'])['stop'];

        return DB::transaction(function () use ($id, $passenger, $stop) {
            $ride = DB::table('rides')->where('id', $id)->lockForUpdate()->first();
            abort_unless($ride, 404);
            abort_if($passenger === 'user:'.$ride->driver_id, 409, 'Tidak bisa memesan perjalanan sendiri.');
            abort_if(Carbon::parse($ride->depart, 'UTC')->isPast(), 409, 'Perjalanan sudah berangkat.');
            abort_unless(in_array($stop, json_decode($ride->stops, true), true), 422, 'Titik jemput tidak tersedia.');

            $bookings = DB::table('bookings')->where('ride_id', $id);
            abort_if((clone $bookings)->where('passenger', $passenger)->exists(), 409, 'Sudah dipesan.');
            abort_if($bookings->count() >= $ride->seats, 409, 'Kursi penuh.');
            DB::table('bookings')->insert(['ride_id' => $id, 'passenger' => $passenger, 'stop' => $stop]);

            return response()->json(['message' => 'Kursi dipesan.'], 201);
        }, 3);
    })->whereNumber('id');

    Route::delete('/rides/{id}/book', function (Request $request, int $id) {
        $passenger = 'user:'.$request->user()->getKey();

        DB::transaction(function () use ($id, $passenger) {
            abort_unless(DB::table('rides')->where('id', $id)->lockForUpdate()->first(), 404);
            DB::table('bookings')->where('ride_id', $id)->where('passenger', $passenger)->delete();
        }, 3);

        return response()->noContent();
    })->whereNumber('id');
});
