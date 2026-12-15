<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        // Additive DDL, safe to resume after a MariaDB implicit commit.
        if (!Schema::hasColumn('ride_contacts', 'encrypted_phone')) {
            Schema::table('ride_contacts', function (Blueprint $t) {
                $t->text('encrypted_phone')->nullable();
            });
        }
        if (!Schema::hasTable('contact_grants')) {
            Schema::create('contact_grants', function (Blueprint $t) {
                $t->foreignId('booking_id')->constrained()->cascadeOnDelete();
                $t->foreignId('user_id')->constrained('ride_contacts','user_id')->cascadeOnDelete();
                $t->primary(['booking_id','user_id']);
            });
        }
        DB::transaction(function () {
            foreach (DB::table('ride_contacts')->where('phone','<>','')->lockForUpdate()->get() as $row) {
                $cipher = Crypt::encryptString($row->phone);
                if (Crypt::decryptString($cipher) !== $row->phone) {
                    throw new RuntimeException('Enkripsi gagal.');
                }
                DB::table('ride_contacts')->where('user_id',$row->user_id)
                    ->update(['phone'=>'','encrypted_phone'=>$cipher]);
            }
        });
    }

    public function down(): void
    {
        throw new RuntimeException('Pemulihan otomatis ke nomor tanpa enkripsi dinonaktifkan.');
    }
};
