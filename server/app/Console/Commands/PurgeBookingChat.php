<?php

namespace App\Console\Commands;

use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;

class PurgeBookingChat extends Command
{
    protected $signature = 'chat:purge';
    protected $description = 'Hapus percakapan 24 jam setelah perjalanan ditutup';

    public function handle(): int
    {
        $expired = DB::table('bookings as b')->join('rides as r','r.id','=','b.ride_id')
            ->where('r.state','<>','active')
            ->where('r.closed_at','<=',now('UTC')->subDay())
            ->select('b.id');
        $count = DB::table('booking_messages')->whereIn('booking_id',$expired)->delete();
        $this->info("Pesan dihapus: $count");
        return self::SUCCESS;
    }
}
