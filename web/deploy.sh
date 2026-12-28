#!/bin/sh
# Puts the finished page and the packed city on https://www.winterinnyc.com. --dry-run uploads nothing.
# Needs `npx wrangler login` once. The city: ../data/web, or WINTER_CITY.
set -e
cd "$(dirname "$0")"
city=${WINTER_CITY:-../data/web} out=../build/winter
[ -f "$city/index.json" ] || { echo "no packed city in $city" >&2; exit 1; }
export VITE_PACK=$(cd "$city" && find . -type f | LC_ALL=C sort | xargs shasum | shasum | cut -c1-8)
./build.sh; npx tsc --noEmit; npx vite build
# (Made afresh each time, by this script alone.)
rm -rf "$out"; mkdir -p "$out"
cp -R dist/. "$out/"
cp -cR "$city" "$out/city" 2>/dev/null || cp -R "$city" "$out/city"
cp ../CREDITS.md "$out/credits.txt"
# Search engines may list the page, but not the city's data files. Names with a hash in them never change.
cat > "$out/_headers" <<'H'
/*
  Strict-Transport-Security: max-age=86400
/assets/*
  Cache-Control: public, max-age=31536000, immutable
/city/*
  X-Robots-Tag: noindex
  Cache-Control: public, max-age=3600
H
big=$(find "$out" -type f -size +25600k); [ -z "$big" ] || { echo "over Cloudflare's 25 MiB a file: $big" >&2; exit 1; }
echo "$(find "$out" -type f | wc -l) files, $(du -sh "$out" | cut -f1)"
npx --yes wrangler deploy "$@"
