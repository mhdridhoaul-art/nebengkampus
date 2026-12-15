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
    if (basename($path) === '2026_12_15_130000_protect_contacts.php') { continue; }
    if (!in_array(basename($path, '.php'), $ran, true)) {
        fwrite(fopen('php://stderr','w'), "Migrasi tertunda. Tinjau sebelum rilis.\n");
        exit(1);
    }
}
Illuminate\Support\Facades\DB::table('pickup_points')->count();
PHP
# Only this reviewed migration may run. Other pending migrations still block releases.
php artisan migrate --force --path=database/migrations/2026_12_15_130000_protect_contacts.php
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
  for attempt in 1 2 3; do
    if [[ "$(curl -fsS --max-time 10 "$url/nk-release.txt?v=$id")" == "$sha" ]] &&
       curl -fsS --max-time 10 "$url/api/pickup-points" | php -r 'exit(is_array(json_decode(stream_get_contents(STDIN))) ? 0 : 1);' &&
       curl -fsS --max-time 10 "$url/" | grep -F "flutter_bootstrap.js?v=$sha" >/dev/null &&
       curl -fsS --max-time 15 "$url/flutter_bootstrap.js?v=$sha" | grep -F "$asset" >/dev/null &&
       [[ "$(curl -fsS --max-time 20 "$url/$asset" | sha256sum | cut -d' ' -f1)" == "$expected" ]]; then
      healthy=true
      break
    fi
    sleep 3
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
