<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::table('rides', fn (Blueprint $t) => $t->dateTime('closed_at', 6)->nullable());
        Schema::create('hidden_trip_history', function (Blueprint $t) {
            $t->id();
            $t->foreignId('user_id')->constrained()->cascadeOnDelete();
            $t->string('entry', 48);
            $t->unique(['user_id','entry']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('hidden_trip_history');
        Schema::table('rides', fn (Blueprint $t) => $t->dropColumn('closed_at'));
    }
};
