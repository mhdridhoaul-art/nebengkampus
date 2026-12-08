<?php
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Route;
use Illuminate\Support\Carbon;

Route::get('/rides', function () {
    return DB::table('rides')->leftJoin('bookings','rides.id','=','bookings.ride_id')
        ->select('rides.*','bookings.stop as booked')->where('depart','>',now('UTC'))
        ->orderBy('depart')->get()->map(function ($ride) {
            $ride->stops = json_decode($ride->stops);
            $ride->free = $ride->seats - ($ride->booked !== null ? 1 : 0);
            $ride->depart = Carbon::parse($ride->depart,'UTC')->toIso8601String();
            return $ride;
        });
});

Route::post('/rides', function (Request $req) {
    $data = $req->validate([
        'origin'=>'required|string|max:80','destination'=>'required|string|max:80',
        'stops'=>'required|array|min:1|max:6','stops.*'=>'required|string|distinct|max:80',
        'depart'=>'required|date|after:now','seats'=>'required|integer|between:1,6',
        'fee'=>'required|integer|between:0,100000',
    ]);
    $data['depart'] = Carbon::parse($data['depart'])->utc()->toDateTimeString();
    $data['stops'] = json_encode($data['stops'],JSON_THROW_ON_ERROR);
    return response()->json(['id'=>DB::table('rides')->insertGetId($data)],201);
});

Route::post('/rides/{id}/book', function (Request $req, int $id) {
    $stop = $req->validate(['stop'=>'required|string|max:80'])['stop'];
    $inserted = DB::affectingStatement(
        'INSERT OR IGNORE INTO bookings (ride_id,passenger,stop)
         SELECT id,?,? FROM rides WHERE id=? AND depart>? AND
         EXISTS (SELECT 1 FROM json_each(stops) WHERE value=?) AND
         seats>(SELECT COUNT(*) FROM bookings WHERE ride_id=rides.id)',
        ['Naya',$stop,$id,now('UTC')->toDateTimeString(),$stop]
    );
    abort_unless($inserted,409,'Kursi atau titik jemput tidak tersedia, atau sudah dipesan.');
    return response()->json(['message'=>'Kursi dipesan.'],201);
});
Route::delete('/rides/{id}/book',function(int $id) {
    DB::table('bookings')->where('ride_id',$id)->where('passenger','Naya')->delete();
    return response()->noContent();
});
