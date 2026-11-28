#!/bin/sh
# The OO-Amp card for the catalog (owner, 2026-11-28): OO-Amp's test card
# (its `make testcard`, OODOS and OO-Amp on A:) built against this checkout,
# with the owner's seed folder for media: the SIDs on C:, the MP3s on D: and
# on F: and G: as they need (oodos-32m drives), the WAVs on E:. Names are cut
# to unique 8.3 ones; README.TXT on A: gets ooamp-readme-section.txt and the
# name map (each 8.3 name and the file it came from), and each drive a
# playlist (C:ALL.M3U and C:SIDS.M3U, D:TALKS.M3U, E:WAVS.M3U; no #EXTINF, so
# OO-Amp's PROBE reads the titles).
# usage: make_ooamp_card.sh SEED OOAMP OUT.img.gz
#   SEED   the seed folder: sid/*.sid, mp3/*.mp3, wav/*.wav (anything else is left out)
#   OOAMP  an OO-Amp checkout whose `make testcard` takes MEDIA_DIR (its feat/media-dir)
# Needs Docker, and hostpath (or HOST_WORKSPACE) for OO-Amp's bind mounts: the
# work is in this checkout's build/ooamp-card/, which must be under the
# host-shared workspace.
set -eu
seed=$(cd "$1" && pwd) amp=$(cd "$2" && pwd) out=$3
repo=$(cd "$(dirname "$0")/../.." && pwd)
work=$repo/build/ooamp-card
rm -rf "$work/media" "$work/readme"
mkdir -p "$work/media" "$work/readme" "$work/ooamp"

# The media layout, the playlists and the name map.
python3 -I - "$seed" "$work/media" "$work/readme/map.txt" <<'PY'
import os, re, sys
seed, media, mapfile = sys.argv[1:4]
BIG = 4088 * 8192            # an oodos-32m drive's data: 4,096 blocks of 8 KB, less the directory's 8
used, rows = set(), []

def short(name, ext):
    """A unique 8.3 name: letters and digits, upper case, cut to 8; a clash ends in digits."""
    base = re.sub('[^A-Z0-9]', '', os.path.splitext(name)[0].upper())[:8] or 'FILE'
    n, k = base, 1
    while f'{n}.{ext}' in used:
        n, k = base[:8 - len(str(k))] + str(k), k + 1
    used.add(f'{n}.{ext}')
    return f'{n}.{ext}'

def files(sub, ext):
    d = os.path.join(seed, sub)
    return sorted((n for n in os.listdir(d) if n.lower().endswith('.' + ext) and not n.startswith('.')), key=str.lower)

drives = {d: [] for d in 'CDEFG'}
def put(drive, src, name):
    os.makedirs(os.path.join(media, drive), exist_ok=True)
    data = open(src, 'rb').read()
    open(os.path.join(media, drive, name), 'wb').write(data)
    drives[drive].append((name, len(data)))
    rows.append((drive, name, os.path.basename(src)))

for n in files('sid', 'sid'):
    put('C', os.path.join(seed, 'sid', n), short(n, 'SID'))
# The MP3s, largest first, each on the first of D:, F:, G: with room.
mp3 = sorted(files('mp3', 'mp3'), key=lambda n: (-os.path.getsize(os.path.join(seed, 'mp3', n)), n.lower()))
room = {d: BIG for d in 'DFG'}
named = {n: short(n, 'MP3') for n in files('mp3', 'mp3')}
for n in mp3:
    size = -(-os.path.getsize(os.path.join(seed, 'mp3', n)) // 8192) * 8192
    d = next((d for d in 'DFG' if room[d] >= size), None)
    if d is None:
        sys.exit(f'{n}: no room on D:, F: or G:')
    room[d] -= size
    put(d, os.path.join(seed, 'mp3', n), named[n])
for n in files('wav', 'wav'):
    put('E', os.path.join(seed, 'wav', n), short(n, 'WAV'))

def text(path, lines):
    b = ''.join(l + '\r\n' for l in lines).encode('ascii')
    open(path, 'wb').write(b + b'\x1a' * (128 - len(b) % 128))

entry = lambda d, n: f'{d}:{n}'
sids = [entry('C', n) for n, _ in drives['C']]
talks = [entry(d, n) for d in 'DFG' for n, _ in sorted(drives[d])]
wavs = [entry('E', n) for n, _ in drives['E']]
text(os.path.join(media, 'C', 'SIDS.M3U'), ['#EXTM3U'] + sids)
text(os.path.join(media, 'C', 'ALL.M3U'), ['#EXTM3U'] + sids + talks + wavs)
text(os.path.join(media, 'D', 'TALKS.M3U'), ['#EXTM3U'] + talks)
text(os.path.join(media, 'E', 'WAVS.M3U'), ['#EXTM3U'] + wavs)

with open(mapfile, 'w', newline='\n') as f:
    for d, n, src in sorted(rows):
        f.write(f'  {d}:{n:<12}  {src}\n')
for d in 'CDEFG':
    if drives[d]:
        print(f'{d}: {len(drives[d])} files, {sum(s for _, s in drives[d]):,} bytes', file=sys.stderr)
PY

# The card: OO-Amp's test card with this layout, built against this checkout.
make -s -C "$amp" SIX="$repo" BUILD="$work/ooamp" MEDIA_DIR="$work/media" testcard >"$work/testcard.log" 2>&1 ||
  { tail -30 "$work/testcard.log" >&2; exit 1; }

# README.TXT on A:: OO-Amp's lines, then the section and the name map.
cp "$(dirname "$0")/ooamp-readme-section.txt" "$work/readme/section.txt"
cp "$repo/oodos/diskdefs" "$work/readme/diskdefs"
tmpout="$out.part"
(cd "$work" && tar -cf - readme -C "$work/ooamp" testcard.img) |
docker run --rm -i debian:bookworm@sha256:854dd8ab51d62866dbd8f5431d15ce77b12983a2a4a1e1fe43a2395dc7ef9f61 sh -euc '
mkdir /w; cd /w; tar xf -; apt-get -qq update >/dev/null 2>&1; apt-get -qq install -y mtools cpmtools python3 faketime >/dev/null 2>&1
export MTOOLS_SKIP_CHECK=1 TZ=UTC
# Stamped at the moment build_card.sh uses, so the same inputs make the same card.
at() { faketime "2026-10-26 12:00:00" "$@"; }
cat readme/diskdefs >> /etc/cpmtools/diskdefs
I=testcard.img@@1048576
mcopy -n -i $I ::/OODOS/A.IMG A.IMG
cpmcp -t -f oodos-8m A.IMG 0:readme.txt OLD.TXT
python3 - <<PY
old = open("OLD.TXT", "rb").read().split(b"\x1a")[0].decode("ascii").replace("\r\n", "\n")
sec = open("readme/section.txt").read()
names = open("readme/map.txt").read()
new = old.rstrip("\n") + "\n\n" + sec.rstrip("\n") + "\n" + names
new.encode("ascii")
open("README.TXT", "w", newline="\n").write(new)
PY
at cpmrm -f oodos-8m A.IMG 0:readme.txt
at cpmcp -t -f oodos-8m A.IMG README.TXT 0:
fsck.cpm -f oodos-8m -n A.IMG >&2
at mcopy -o -i $I A.IMG ::/OODOS/A.IMG
gzip -9 -n -c testcard.img' > "$tmpout"
mv "$tmpout" "$out"
ls -l "$out"
