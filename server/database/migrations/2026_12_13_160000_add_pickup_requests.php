<?php
use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration {
    public function up(): void {
        Schema::table('rides', function(Blueprint $t) {
            $t->boolean('flexible')->default(false);
            $t->unsignedInteger('fare_m')->nullable();
            $t->boolean('by_road')->default(false);
        });
        Schema::create('ride_contacts', function(Blueprint $t) {
            $t->foreignId('user_id')->primary()->constrained()->cascadeOnDelete();
            $t->string('phone',16);
        });
        Schema::create('pickup_requests', function(Blueprint $t) {
            $t->id();
            $t->foreignId('ride_id')->constrained()->cascadeOnDelete();
            $t->foreignId('user_id')->constrained()->cascadeOnDelete();
            $t->string('stop',80);
            $t->text('link')->nullable();
            $t->string('status',16)->default('pending');
            $t->unique(['ride_id','user_id']);
        });
    }
    public function down(): void {
        Schema::dropIfExists('pickup_requests');
        Schema::dropIfExists('ride_contacts');
        Schema::table('rides', fn(Blueprint $t) => $t->dropColumn(['flexible','fare_m','by_road']));
    }
};
