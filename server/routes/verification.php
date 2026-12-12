<?php

use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Route;
use Illuminate\Support\Facades\Storage;

function requireApproval(Request $request, string $kind): void
{
    abort_unless(DB::table('verifications')->where('user_id', $request->user()->id)
        ->where('kind', $kind)->where('status', 'Disetujui')->exists(),
        403, "Verifikasi $kind diperlukan.");
}

Route::middleware('auth:sanctum')->group(function () {
    Route::get('/verification', function (Request $r) {
        $user = $r->user();
        $result = [
            'mine' => DB::table('verifications')->where('user_id', $user->id)
                ->latest('id')->get(['kind','status','reason','motor'])->unique('kind')->values(),
        ];
        if ($user->is_admin) {
            $result['queue'] = DB::table('verifications as v')->join('users as u','u.id','=','v.user_id')
                ->where('v.status','Menunggu')->where('u.id','<>',$user->id)->orderBy('v.id')
                ->get(['v.id','u.name','u.nim','v.kind','v.motor']);
            $result['users'] = DB::table('users')->count();
            $result['rides'] = DB::table('rides')->count();
        }
        return $result;
    });

    Route::post('/verification', function (Request $r) {
        abort_if($r->user()->is_admin, 403);
        $data = $r->validate([
            'kind' => 'required|in:KTM,SIM C',
            'motor' => 'required_if:kind,SIM C|nullable|string|max:80',
            'document' => 'required|image|mimes:jpeg,png|max:2048|dimensions:max_width=5000,max_height=5000',
        ]);
        $id = $r->user()->id;
        if ($data['kind'] === 'SIM C') {
            requireApproval($r, 'KTM');
        }
        $path = null;
        try {
            DB::transaction(function () use ($id, $data, &$path) {
                DB::table('users')->where('id',$id)->lockForUpdate()->first();
                abort_if(DB::table('verifications')->where('user_id',$id)->where('kind',$data['kind'])
                    ->whereIn('status',['Menunggu','Disetujui'])->exists(),409,'Sudah diajukan.');
                $path = $data['document']->store('verification','local');
                abort_unless($path,500);
                DB::table('verifications')->insert([
                    'user_id'=>$id, 'kind'=>$data['kind'], 'document'=>$path,
                    'motor'=>$data['motor'] ?? null, 'created_at'=>now(), 'updated_at'=>now(),
                ]);
            });
        } catch (Throwable $e) {
            if ($path) {
                Storage::disk('local')->delete($path);
            }
            throw $e;
        }
        return response()->noContent();
    })->middleware('throttle:10,1');

    Route::get('/verification/{id}', function (Request $r, int $id) {
        abort_unless($r->user()->is_admin,403);
        $row = DB::table('verifications')->where('id',$id)->where('status','Menunggu')
            ->where('user_id','<>',$r->user()->id)->first();
        abort_unless($row,404);
        return Storage::disk('local')->response($row->document,null,['Cache-Control'=>'private, no-store']);
    })->whereNumber('id');

    Route::post('/verification/{id}', function (Request $r, int $id) {
        abort_unless($r->user()->is_admin,403);
        $data = $r->validate([
            'status'=>'required|in:Disetujui,Ditolak',
            'reason'=>'required_if:status,Ditolak|nullable|string|max:200',
        ]);
        $changed = DB::table('verifications')->where('id',$id)->where('status','Menunggu')
            ->where('user_id','<>',$r->user()->id)->update([
                'status'=>$data['status'], 'reason'=>$data['reason'] ?? null,
                'reviewer'=>$r->user()->id, 'updated_at'=>now(),
            ]);
        abort_unless($changed,409,'Pengajuan tidak tersedia.');
        return response()->noContent();
    })->whereNumber('id');
});
