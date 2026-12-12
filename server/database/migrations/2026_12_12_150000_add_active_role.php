<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->string('active_role', 12)->default('passenger');
        });
        DB::table('users')->where('is_admin',false)
            ->whereIn('id', DB::table('rides')->select('driver_id')->where('state','active'))
            ->update(['active_role'=>'driver']);
    }

    public function down(): void
    {
        Schema::table('users', fn (Blueprint $table) => $table->dropColumn('active_role'));
    }
};
