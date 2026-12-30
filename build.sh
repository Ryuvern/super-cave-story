#!/bin/bash
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
#
# Builds the cartridge from nothing: ./build.sh <original game, zip or folder> <nxengine-evo source> [steps]
#
# It takes only what doc/BUILD.md asks for: the freeware game of 2004 in English (version 1.0.0.6), the source of nxengine-evo, and
# ca65 and ld65, gcc, g++, objdump and objcopy, make, rsync, Python 3.12 or newer with numpy and Pillow. No other folder of the machine is read.
# CC65 = the folder of ca65 and ld65, when they are not found by themselves. JOBS = programs at once (4). It can be called from any folder.
# The finished cartridge is build/Super Cave Story (USA).sfc, for emulators and the FXPak Pro; the game is not started and nothing is sent.
#
# steps: all of them in this order, or some of: unpack listing art data interface music sound join. A step needs those before it to have run once.
# Everything lands in build/. The log of each step: build/release/log/<step>.txt
#
# The cartridge gets three soundtracks. The Original comes out of the original game, every note and sound of it. Retro and Modern lie finished in music/finished, which music/finished.sha256 lists;
# without that folder the cartridge gets the Original alone, and the game's menu shows only what is there.
set -euo pipefail
root=$(cd "$(dirname "$0")" && pwd)
[ $# -ge 2 ] || { sed -n '2,12s/^# \?//p' "$0" >&2; exit 2; }
for given in "$1" "$2"; do [ -n "$given" ] && [ -e "$given" ] || { echo "'$given' is not there" >&2; exit 1; }; done
original=$(realpath "$1")
nxe=$(realpath "$2")
shift 2
steps=${*:-unpack listing art data interface music sound join}
jobs=${JOBS:-4}
ZIP=b8e1b4ed667a6b075811abc52e468ef3c534e7e24e2ef0bc44d8ff95999c83fd		# "Cave Story (en)" of cavestory.org
EXE=fa18379fe942ecb5fd69360ede81675ad6bb8b743bef2120305c4b439c732218
DATA_FILES=4dfe9cda5afd858de4e83e6f7124ed7b689cc39d32c7ee69389d8e16be5fcb4c		# one sum over the files in its folder data
[ -z "${CC65:-}" ] || CC65=$(realpath -m "$CC65")		# before the folder changes
cd "$root"
[ -n "${CC65:-}" ] || { CC65=$(command -v ca65) && CC65=$(dirname "$CC65"); } || { echo "ca65 is missing: https://cc65.github.io, or CC65=its folder" >&2; exit 1; }
export CC65 PYTHONDONTWRITEBYTECODE=1
for tool in "$CC65/ca65" "$CC65/ld65" gcc g++ objdump objcopy make rsync python3; do command -v "$tool" > /dev/null || { echo "$tool is missing" >&2; exit 1; }; done
python3 -c 'import sys; sys.exit(sys.version_info < (3, 12))' || { echo "Python 3.12 or newer is needed, this is $(python3 -V)" >&2; exit 1; }	# quotes inside an f-string
python3 -c 'import numpy, PIL' || { echo "Python needs numpy and Pillow" >&2; exit 1; }
[ -e "$nxe/data/sprites.sif" ] && [ -d "$nxe/src/ai" ] || { echo "$nxe is not the source of nxengine-evo: data/sprites.sif or src/ai is missing" >&2; exit 1; }
NXE_COMMIT=decfe2406e5b640153d0b77d34fc2d5c486ea433		# numbers and names are read from its source by their form
if has=$(git -C "$nxe" rev-parse HEAD 2> /dev/null) && [ -e "$nxe/.git" ] && [ "$has" != $NXE_COMMIT ]; then echo "Note: $nxe is at commit $has. This was built with $NXE_COMMIT; if a step fails: git -C $nxe checkout $NXE_COMMIT" >&2; fi

# What the programs below take from here instead of from the folders of this source, if somebody has it set for something else
unset ART DATA BACK UI UI_GEN PLATFORM MAIN ENGINE POOLS_SRC ROOM PLAYER_SRC DRAWING BOSSES STEPS WEAPONS SOUND SOUND_BANKS SCRIPT COLOUR COLOURS PRICE ROOM_PRICES KINDS_BANKS \
	CSNES_FINAL CSNES_SNES CAVE_STORY NXENGINE PYTHONPATH PYTHONHOME
export CAVE_NXE=$nxe NXE=$nxe
export CAVE_GAME="$root/build/original/game" GAME="$root/build/original/game"
export ART_OUT="$root/build/room/art"
export COLOUR_ART="$root/build/room/art"
finished=$root/music/finished
if [ -e "$finished" ]; then
	[ -e music/finished.sha256 ] || { echo "music/finished.sha256 is missing, the list of what has to be in music/finished. Take both anew from where you got this source." >&2; exit 1; }
	(cd "$finished" && sha256sum -c --quiet ../finished.sha256 2> /dev/null | head -n 3 >&2) && [ "$(cd "$finished" && find . -type f | LC_ALL=C sort)" = "$(sed 's/^[0-9a-f]*  /.\//' music/finished.sha256 | LC_ALL=C sort)" ] ||
		{ echo "music/finished has other files than music/finished.sha256 lists. Take that folder anew from where you got this source, or take it away: then the Original is built alone." >&2; exit 1; }
elif [[ " $steps " == *" sound "* ]]; then
	echo "Note: music/finished is not here, so the game gets the Original soundtrack alone, without Retro and Modern." >&2
fi
log=$root/build/release/log
mkdir -p "$log"

unpack() {	# The original's files, wherever they lie in what was given. Its program is only read, never started
	local from=$original
	rm -rf build/original/game build/original/unpacked
	mkdir -p build/original/unpacked
	if [ -f "$original" ]; then
		echo "$ZIP  $original" | sha256sum -c --quiet || echo "Another archive than the one this was tried with. The program inside is compared next."
		python3 -c 'import sys, zipfile; sys.exit(zipfile.ZipFile(sys.argv[1]).testzip() is not None)' "$original" 2> /dev/null || { echo "$original is not a whole zip file. Download it anew."; return 1; }
		python3 -m zipfile -e "$original" build/original/unpacked
		from=$root/build/original/unpacked
	fi
	local program
	program=$(find "$from" -name Doukutsu.exe -print -quit)
	[ -n "$program" ] || { echo "No Doukutsu.exe in $original"; return 1; }
	echo "$EXE  $program" | sha256sum -c --quiet || { echo "This is another version of the original. It has to be the English 1.0.0.6."; return 1; }
	cp -r "$(dirname "$program")" build/original/game
	rm -rf build/original/unpacked
	local files
	files=$(cd build/original/game/data && find . -type f | LC_ALL=C sort | tr '\n' '\0' | xargs -0 sha256sum | sha256sum)
	[ "${files%% *}" = $DATA_FILES ] || echo "Note: the files in the game's folder data are not those of the original game, changed or more or fewer. The cartridge gets what they hold, or a step fails."
	python3 tools/convert/type_rows.py "$(find build/original/game/data -iname npc.tbl)" build/engine/npc.tbl
}
listing() {	# The rectangles of shots, smoke and trails come from the routines of the original, read with objdump
	CAVE_STORY="$GAME" NXENGINE="$NXE/src" python3 tools/original/listing.py shots effects 127 128 129
}
art() {	python3 tools/art/palettes_kept.py lay && python3 tools/art/build.py; }		# which palette holds which sprite is known already: palettes_kept.py
data() {	python3 tools/data/convert_data.py --game "$GAME" --nxengine "$NXE" --out build/room/data; }
interface() {
	local gen=$root/build/menus/gen part
	mkdir -p "$gen"
	for part in menus ending sky film; do PYTHONPATH=src/ui/convert python3 -W ignore src/ui/convert/$part.py "$gen"; done
	python3 tools/art/small_font.py src/ui/convert/font.txt build/assets/font.chr
}
music() {	python3 -W ignore music/faithful/build.py --jobs "$jobs"; }		# the original's songs, on eight voices
sound() {	# the sound driver, the effects, and the areas of the cartridge that hold all of it
	local sets=original
	if [ -e "$finished" ]; then
		sets=original,snes,final		# snes: Retro, final: Modern
		export CSNES_SNES=$finished/retro CSNES_FINAL=$finished/modern
	fi
	python3 sound/own/make.py --sets $sets --jobs "$jobs"
}
join() {	src/join/build.sh "$root/build/join/cart" && src/join/finish.sh; }

for step in $steps; do
	case $step in unpack|listing|art|data|interface|music|sound|join) ;; *) echo "There is no step $step" >&2; exit 2 ;; esac
	begin=$(date +%s)
	set +e					# not "if ! ...": inside a condition a failing command would not end the step
	(set -e; "$step") > "$log/$step.txt" 2>&1
	status=$?
	set -e
	if [ $status != 0 ]; then
		tail -n 15 "$log/$step.txt" >&2
		echo "FAILED: $step. The whole log: $log/$step.txt" >&2
		exit 1
	fi
	printf '%-12s %4d s\n' "$step" $(($(date +%s) - begin))
	grep '^Note: ' "$log/$step.txt" >&2 || true
done
if [ -e "build/Super Cave Story (USA).sfc" ]; then sha256sum "build/Super Cave Story (USA).sfc"; fi
