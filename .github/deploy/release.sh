#!/usr/bin/env bash
set -euo pipefail
umask 022
id=$1
sha=$2
[[ "$id" =~ ^[0-9]+-[0-9]+$ && "$sha" =~ ^[a-f0-9]{40}$ ]]
base="$HOME/nebengkampus-app/server"
root="$HOME/nk-deploy"
file="$HOME/nk-$id.tgz"
dest="$root/releases/$id"
mkdir -p "$root/releases"
exec 9>"$root/lock"
flock -n 9
previous=$(readlink "$root/current" || true)
if [[ -n "$previous" ]]; then
  [[ "$previous" == "$root/releases/"* && -d "$previous" ]]
fi
mkdir "$dest"
cleanup() {
  rm -f "$file" "$root/.next-$id"
  if [[ "$(readlink "$root/current" || true)" != "$dest" ]]; then
    rm -rf -- "$dest"
  fi
}
trap cleanup EXIT
cd "$dest"
tar -xzf "$file" --no-same-owner
rm -f "$file"
test "$(cat public/nk-release.txt)" = "$sha"
test -f "$base/.env"
test -d "$base/storage/app"
test ! -e .env
test ! -e storage/app
mkdir -p storage
ln -s "$base/.env" .env
ln -s "$base/storage/app" storage/app
# Keep writable framework caches separate for each release.
mkdir -p storage/framework/{cache/data,sessions,views} storage/logs bootstrap/cache
php artisan package:discover --no-ansi
php artisan route:list --path=api > routes-check.txt
for name in pickup-points trips coordination login; do
  grep -q "api/$name" routes-check.txt
done
rm routes-check.txt
php <<'PHP'
<?php
require 'vendor/autoload.php';
$app = require 'bootstrap/app.php';
$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();
if (!$app->environment('production') || config('app.debug') || !config('app.key')) {
    exit(1);
}
$ran = Illuminate\Support\Facades\DB::table('migrations')->pluck('migration')->all();
foreach (glob('database/migrations/*.php') as $path) {
    if (in_array(basename($path), ['2026_12_15_130000_protect_contacts.php','2026_12_15_200000_create_booking_messages.php'],true)) { continue; }
    if (!in_array(basename($path, '.php'), $ran, true)) {
        fwrite(fopen('php://stderr','w'), "Migrasi tertunda. Tinjau sebelum rilis.\n");
        exit(1);
    }
}
Illuminate\Support\Facades\DB::table('pickup_points')->count();
PHP
# Only reviewed migrations may run. Other pending migrations still block releases.
php artisan migrate --force --path=database/migrations/2026_12_15_130000_protect_contacts.php
php artisan migrate --force --path=database/migrations/2026_12_15_200000_create_booking_messages.php
asset="main.$sha.dart.js"
expected=$(sha256sum "public/$asset" | cut -d' ' -f1)
switch_to() {
  ln -s "$1" "$root/.next-$id"
  mv -Tf "$root/.next-$id" "$root/current"
}
switch_to "$dest"
if [[ -n "$previous" ]]; then
  url=https://nebengkampus.alwaysdata.net
  healthy=false
  fetch_release() {
    curl -fsS --compressed --max-time 20 -H 'Cache-Control: no-cache' "$url/$1"
  }
  check_release() {
    local probe="$id-$attempt"
    if [[ "$(fetch_release "nk-release.txt?v=$probe")" != "$sha" ]]; then
      echo "Gagal: domain belum menunjuk commit $sha"
      return 1
    fi
    if ! fetch_release "api/pickup-points?v=$probe" | php -r 'exit(is_array(json_decode(stream_get_contents(STDIN))) ? 0 : 1);'; then
      echo "Gagal: API pickup-points"
      return 1
    fi
    if ! fetch_release "" | grep -F "flutter_bootstrap.js?v=$sha" >/dev/null; then
      echo "Gagal: halaman utama belum memuat Flutter versi baru"
      if fetch_release "index.html?v=$probe" | grep -F "flutter_bootstrap.js?v=$sha" >/dev/null; then
        echo "index.html langsung sudah benar"
      fi
      return 1
    fi
    if ! fetch_release "flutter_bootstrap.js?v=$sha" | grep -F "$asset" >/dev/null; then
      echo "Gagal: bootstrap belum menunjuk $asset"
      return 1
    fi
    if [[ "$(fetch_release "$asset" | sha256sum | cut -d' ' -f1)" != "$expected" ]]; then
      echo "Gagal: checksum JavaScript berbeda"
      return 1
    fi
  }
  deadline=$((SECONDS + 150))
  for attempt in {1..16}; do
    echo "Pemeriksaan situs $attempt/16"
    if check_release; then
      healthy=true
      break
    fi
    if (( SECONDS >= deadline || attempt == 16 )); then break; fi
    sleep 10
  done
  if [[ "$healthy" != true ]]; then
    switch_to "$previous"
    echo 'Pemeriksaan situs gagal. Rilis sebelumnya dipulihkan.' >&2
    exit 1
  fi
else
  echo 'Rilis awal siap. Atur Web > Sites > Root directory menjadi nk-deploy/current/public lalu cek situs.'
fi
for old in "$root"/releases/*; do
  [[ "$old" != "$previous" && "$old" != "$dest" && -d "$old" ]] || continue
  [[ "${old##*/}" =~ ^[0-9]+-[0-9]+$ && -f "$old/public/nk-release.txt" ]] || continue
  rm -rf -- "$old"
done
