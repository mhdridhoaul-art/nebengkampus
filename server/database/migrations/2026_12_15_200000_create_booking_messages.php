<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void
    {
        Schema::create('booking_messages', function (Blueprint $table) {
            $table->id();
            $table->foreignId('booking_id')->constrained()->cascadeOnDelete();
            $table->foreignId('sender_id')->constrained('users')->cascadeOnDelete();
            $table->uuid('nonce');
            $table->text('ciphertext');
            $table->dateTime('sent_at');
            $table->boolean('seen')->default(false);
            $table->unique(['booking_id','sender_id','nonce']);
            $table->index(['booking_id','id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('booking_messages');
    }
};
