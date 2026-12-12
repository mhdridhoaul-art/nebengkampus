<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::table('users', fn (Blueprint $t) => $t->boolean('is_admin')->default(false));
        Schema::create('verifications', function (Blueprint $t) {
            $t->id();
            $t->foreignId('user_id')->constrained();
            $t->string('kind');
            $t->string('document');
            $t->string('motor')->nullable();
            $t->string('status')->default('Menunggu');
            $t->string('reason')->nullable();
            $t->foreignId('reviewer')->nullable()->constrained('users');
            $t->timestamps();
            $t->index(['user_id','kind','status']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('verifications');
        Schema::table('users', fn (Blueprint $t) => $t->dropColumn('is_admin'));
    }
};
