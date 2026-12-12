<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::table('rides', fn (Blueprint $t) => $t->string('state')->default('active'));
        Schema::create('cancelled_bookings', function (Blueprint $t) {
            $t->id();
            $t->foreignId('ride_id')->constrained()->cascadeOnDelete();
            $t->string('passenger')->index();
            $t->string('stop');
            $t->timestamp('cancelled_at');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('cancelled_bookings');
        Schema::table('rides', fn (Blueprint $t) => $t->dropColumn('state'));
    }
};
