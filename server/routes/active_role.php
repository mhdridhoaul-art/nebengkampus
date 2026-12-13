<?php

use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Route;

// Lock the same user before switching roles and before creating either kind of transaction.
function lockStudentRole(int $id, ?string $expected = null): object
{
    $user = DB::table('users')->where('id',$id)->lockForUpdate()->first();
    abort_if(!$user || $user->is_admin, 403);
    abort_if($expected && $user->active_role !== $expected, 409, 'Peran berubah. Segarkan beranda.');
    return $user;
}

Route::post('/active-role', function (Request $request) {
    $role = $request->validate(['role'=>'required|string|in:driver,passenger'])['role'];
    $id = $request->user()->id;
    return DB::transaction(function () use ($request,$id,$role) {
        $user = lockStudentRole($id);
        if ($user->active_role === $role) {
            return ['role'=>$role];
        }
        $driving = DB::table('rides')->where('driver_id',$id)->where('state','active')->exists();
        $booked = DB::table('bookings as b')->join('rides as r','r.id','=','b.ride_id')
            ->where('b.passenger','user:'.$id)->where('r.state','active')->exists();
        abort_if($driving || $booked,409,'Masih ada perjalanan atau pesanan aktif. Periksa menu Aktivitas dahulu.');
        if ($role === 'driver') {
            abort_if(DB::table('pickup_requests as p')->join('rides as r','r.id','=','p.ride_id')
                ->where('p.user_id',$id)->where('p.status','pending')->where('r.state','active')
                ->where('r.depart','>',now('UTC'))->exists(),409,'Tarik pengajuan di menu Jemput dahulu.');
            requireApproval($request,'KTM');
            requireApproval($request,'SIM C');
        }
        DB::table('users')->where('id',$id)->update(['active_role'=>$role]);
        return ['role'=>$role];
    },3);
})->middleware('auth:sanctum');
