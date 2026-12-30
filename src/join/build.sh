#!/bin/bash
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
#
# Builds the game: src/join/build.sh [folder, default build/join/cart] [more options for ca65]. ./build.sh calls it as its last step.
# By itself it needs the steps before it done once, and the variables of ./build.sh: NXE and CAVE_NXE (the source of nxengine-evo), GAME and CAVE_GAME
# (build/original/game), ART_OUT and COLOUR_ART (build/room/art), and CC65 when ca65 is not found by itself.
# It makes FOLDER/game.sfc, which finish.sh turns into the finished cartridge: the main program (src/main) with the platform, engine, rooms, Quote, drawing, backgrounds, scripts, interface,
# weapons and sound. A name that no part has gets an empty routine (names.lib), and a variable that no part has stops the build.
#
#	build/room/art		tools/art/build.py with ART_OUT=build/room/art, or ART=folder
#	build/room/data		tools/data/convert_data.py, or DATA=folder
#	build/colours/data	src/colour/convert.py, which this calls: it ends at once when nothing has changed; or COLOURS=folder of it
#	build/engine/npc.tbl	the types of the original's objects
#	PLATFORM, MAIN, ENGINE, ROOM, PLAYER_SRC, DRAWING, BOSSES=folder	a changed copy of a part
#	STEPS=50		the comparison build: each frame is one step of the original, 50 a second, everything that moves is an object, and each keeps its place in
#				the list as in the original. So its numbers can be compared with the original's step by step. Without the word the game has 60 steps
#	ROOM_PRICES=FILE	a price for each room: about 24 KB less, and nothing for the console to do anew. Without the word it is tools/data/prices.json; ROOM_PRICES= for
#				one price for all. The file belongs to one state of the rooms, their art and the sprites' tiles. With an old one a build says so and has one price for all, but a named
#				one (ROOM_PRICES=FILE) stops
#	STAMP=4f3a2b1c:2027-03-05	the build that the cartridge names, when neither RELEASE nor Git is to be asked (stamp.py)
#	build/menus/gen		the programs of src/ui/convert: the interface's pictures and tables, or UI_GEN=folder
#	build/own/rom		python3 sound/own/make.py: the soundtracks' areas and tables, or SOUND_BANKS=folder
# The parts are copied first and changed in the copy only.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
out=${1:-$root/build/join/cart}
shift || true
cc=${CC65:-$(dirname "$(command -v ca65)")}
export CA65_INC=${CA65_INC:-$(dirname "$cc")/asminc}		# longbranch.mac, where ca65 does not find it by itself
art=${ART:-$root/build/room/art} data=${DATA:-$root/build/room/data} back=${BACK:-}
[ -n "${DATA:-}" ] || python3 -B "$root/tools/data/made.py" "$data"	# data made from other sources would go into the game, and nothing else would say so
platform=${PLATFORM:-$root/src/platform}
main=${MAIN:-$root/src/main} engine=${ENGINE:-$root/src/engine} pools=${POOLS_SRC:-$root/src/pools} room=${ROOM:-$root/src/room} player=${PLAYER_SRC:-$root/src/player}
drawing=${DRAWING:-$root/src/sprites} boss_src=${BOSSES:-$root/src/bosses} steps=${STEPS:-60}
weapons=${WEAPONS:-$root/src/weapons} sound=${SOUND:-$root/src/sound/own} banks=${SOUND_BANKS:-$root/build/own/rom} script=${SCRIPT:-$root/src/script} ui=${UI:-$root/src/ui} colour=${COLOUR:-$root/src/colour}
colours=${COLOURS:-$root/build/colours/data}	# src/colour/convert.py: the pictures behind the rooms and the tables of all colour effects
gen=${UI_GEN:-$root/build/menus/gen}	# the interface's pictures and tables (src/ui/convert)
[ -f "$banks/sound.cfg" ] || { echo "$banks: there is no sound. python3 sound/own/make.py makes it" >&2; exit 1; }
python3 -B "$here/room_items.py" "$art" "$gen"
python3 -B "$root/tools/art/same.py" "$art" > /dev/null || true		# says so when the art is older than its converter
mkdir -p "$out"/{src,o,made,pack,back,bosses}
out=$(cd "$out" && pwd)
rm -f "$out/game.sfc"			# a build that stops must not leave the last one

# ---- what programs make
[ -n "${COLOURS:-}" ] || python3 -B "$root/src/colour/convert.py" "$colours"
back=${back:-$colours}
python3 -B "$here/make.py" "$out/made" > "$out/made.txt"
# The weapons' tables, and which picture each shot, trail and effect has
mkdir -p "$out/weapons"
[ "$out/weapons/shot_data.bin" -nt "$weapons/make_tables.py" ] || python3 -B "$weapons/make_tables.py" "$out/weapons" > /dev/null
# Everything that moves: its pictures as code, and what the loader sends. FIRST_BANK: where link.py puts PICTURES0
ART="$art" DRAWING_OUT="$out/made" WEAPONS_OUT="$out/weapons" FIRST_BANK=D4 python3 -B "$drawing/pictures.py" > "$out/made/pictures.txt"
prices=(--prices "${ROOM_PRICES-$root/tools/data/prices.json}")
[ -n "${ROOM_PRICES+x}" ] || prices+=(--prices-or-one)
[ -n "${ROOM_PRICES-x}" ] || prices=()
# The rooms' tiles, texts and pictures behind them. What the sprites' loader sends has some of the rooms' tiles in it already: they are taken from there
pack() { python3 -B "$root/tools/data/pack.py" --out "$out/pack" --art "$art" --data "$data" --back "$back" --price "${PRICE:-3}" ${prices[@]+"${prices[@]}"} --sent "$out/made:$1" > /dev/null; }		# where the tiles lie
sent=$(python3 -B "$here/link.py" --sent)
pack "$sent"

# ---- copies of the parts
rsync -a --delete "$platform/" "$out/src/platform/"
rsync -a --delete "$engine/" "$out/src/engine/"
rsync -a --delete --exclude __pycache__ "$pools/" "$out/src/pools/"
rsync -a --delete "$main/" "$out/src/main/"
rsync -a --delete --exclude __pycache__ "$room/" "$out/src/room/"
rsync -a --delete --include='*.s' --include='*.inc' --exclude='*' "$drawing/" "$out/src/drawing/"
rsync -a --delete --exclude __pycache__ --exclude convert "$ui/" "$out/src/ui/"
python3 -B "$here/stamp.py" --version "$out/src/ui/version.inc"		# the number that the options show, from src/VERSION
rsync -a --delete "$script/" "$out/src/script/"
rsync -a --delete --include='*.s' --include='*.inc' --exclude='*' "$colour/" "$out/src/colour/"
rsync -a --delete "$player/" "$out/src/player/"
rsync -a --delete --include='*.s' --include='*.inc' --exclude='*' "$sound/" "$out/src/sound/"
python3 -B "$root/tools/data/savegame.py" layout > "$out/src/platform/save_layout.inc"
change() {	# change <file> <sed expression> <word that must be there afterwards>
	sed -i "$2" "$1"
	grep -q "$3" "$1" || { echo "$1: the change '$2' found nothing" >&2; exit 1; }
}
# src/join/draw.s has the drawing's own names for the main program: it calls these
change "$out/src/drawing/draw.s" 's/\bdraw_camera\b/draw_camera_exact/g' '^draw_camera_exact:'
change "$out/src/drawing/draw.s" 's/\bdraw_begin\b/draw_begin_table/g' '^draw_begin_table:'
change "$out/src/drawing/lines.s" 's|^\.include "../../src/platform/|.include "|' '^\.include "lines.inc"'
change "$out/src/drawing/draw.s" 's/\bdraw_end\b/draw_end_table/g' '^draw_end_table:'
for part in backgrounds currents; do sed 's/^\.segment "DATA"/.segment "CODE6"/' "$root/src/backgrounds/$part.s" > "$out/back/$part.s"; done
cp "$out/src/colour/colour.inc" "$out/src/platform/"		# the platform's fx.inc includes it
change "$out/src/script/script.s" 's/^script_strings:/.export script_strings : far\n&/' 'export script_strings'
# Quote's code in a bank of its own (src/join/banks.s): the engine's bank does not hold him and the weapons too
gates="create_object death_early event_new object_of_event player_hurt random_between script_start set_tile sound_new stars_place"
for file in "$out"/src/player/*.s; do
	change "$file" 's/^\.segment "ENGINE"$/.segment "QUOTE"\n.import '"$(for name in $gates; do printf 'far_%s : far, ' "$name"; done | sed 's/, $//')"'/' '^\.segment "QUOTE"$'
	for name in $gates; do sed -i "s/\\bjsr $name\\b/jsl far_$name/; s/^\\tjmp $name\$/\\tjsl far_$name\\n\\trts/" "$file"; done
	if grep -nE "\b(jsr|jmp|jml|beq|bne|bcc|bcs|bra|brl)[[:space:]]+($(echo $gates | tr ' ' '|'))\b" "$file"; then echo "$file: a call of the engine is left" >&2; exit 1; fi
done
change "$out/src/engine/step.s" 's/^\tjsr step_player$/\tjsl qfar_step_player/; s/^\tjsr step_player_walls$/\tjsl qfar_step_player_walls/; s/^\.include "engine.inc"$/&\n.import qfar_step_player : far, qfar_step_player_walls : far/' 'jsl qfar_step_player_walls'
change "$out/src/main/frame.s" 's/^\tjsr step_view$/\tjsl qfar_step_view/' 'jsl qfar_step_view'
grep -q 'import qfar_step_player ' "$out/src/engine/step.s" || { echo "step.s: no place for the import" >&2; exit 1; }
sed -i '0,/^\.segment/s//.import qfar_step_view : far\n&/' "$out/src/main/frame.s"
KINDS_BANKS="${KINDS_BANKS:-42300 58000 58000 58000 58000 57000 58000 58000 27000}" python3 "$out/src/engine/make_kinds.py" "$root/build/engine/npc.tbl" "$out/src/engine/kinds.bin" 512	# Quote is in the first, the credits' last pictures in the ninth
python3 "$out/src/engine/make_rest.py" "$root/tools/resting/resting.json" "$out/src/engine/rest_made.inc"
ART="$art" python3 -B "$root/src/pools/make_rows.py" "$out/made/pool_rows.s" --drawing "$drawing" >> "$out/made.txt"
# The banks that the types' routines use, and how often objects.s is assembled: "bank group" (make_objects.py)
units=()
while IFS= read -r line; do units+=("$line"); done < <(python3 -c "import json, sys; about = json.load(open(sys.argv[1])); print(about['banks'], *about['units'], sep='\n')" "$out/src/engine/objects.json")	# no mapfile: an old bash does not have it
type_banks=${units[0]}

# ---- names, empty routines, the linker's file
python3 -B "$root/tools/names/empty.py" "$out/names" --names "$root/src/names.inc" --part engine="$out/src/engine" --part platform="$out/src/platform" \
	--part main="$out/src/main" --part ui="$out/src/ui" --part script="$out/src/script" --part weapons="$weapons" --part sound="$out/src/sound" --segment CHIP=EMPTYCHIP --segment CART=EMPTYCART > "$out/names.log" || { cat "$out/names.log"; exit 1; }
python3 -B "$root/tools/data/pack.py" --config "$out/src/platform/platform.cfg" "$out/link.cfg"
python3 -B "$here/link.py" "$out/link.cfg" "$type_banks"
awk -v sound="$banks/sound.cfg" '/^SEGMENTS/ { inside = 1 } inside && /^}/ { while ((getline line < sound) > 0) print line; inside = 0 } { print }' "$out/link.cfg" > "$out/link.new"
mv "$out/link.new" "$out/link.cfg"		# the areas of the sound, as the last segments: some may be the end of a bank whose beginning is the game's (sound/own/convert/places.txt). If anything else lies in one, the linker stops

# ---- every file by itself, some at a time
: > "$out/orders"
objects=()
order() { printf '%q ' "$@" >> "$out/orders"; echo >> "$out/orders"; }		# a line that the shell reads again: a folder's name may have spaces
as() {	# as <object> <source> [options]
	local object=$1 source=$2; shift 2
	order "$cc/ca65" -g -W 0 -DSTEPS="$steps" "$@" -l "$out/o/$object.lst" -o "$out/o/$object.o" "$source"
	objects+=("$out/o/$object.o")
}
plain() {	# the same for a part that does not know STEPS (interface, scripts)
	local object=$1 source=$2; shift 2
	order "$cc/ca65" -g -W 0 "$@" -l "$out/o/$object.lst" -o "$out/o/$object.o" "$source"
	objects+=("$out/o/$object.o")
}
p=(-I "$out/src/platform" -I "$out/src/sound" -I "$banks")
game=(-DPOOLS=1 -DRESTING=1 -DSWEEPS_LATER=1)		# the engine's switches
[ "$steps" != 50 ] || game=(-DPLACES_STAY=1)		# the comparison build has the original's objects, their places in the list and no rest
e=("${game[@]}" -I "$out/src/pools" -I "$out/src/engine" -I "$out/src/player" --bin-include-dir "$out/src/engine" --bin-include-dir "$root/build/engine")
m=(-I "$root/src" -I "$out/src/main")
[ "$steps" = 50 ] || p+=(-DSPARE_WORK=1)		# what a shot killed ends behind the frame (src/weapons/drops.s, ends_due); the comparison build does it at once
u=(-I "$out/src/platform" -I "$out/src/ui" -I "$out/src/colour" -I "$root/src/backgrounds" -I "$gen" --bin-include-dir "$gen")
[ "$steps" != 50 ] || u+=(-DCLOCK_STANDS=1)
stamp=$(python3 -B "$here/stamp.py")		# which build this is: src/join/stamp.py
as header "$out/src/platform/header.s" "${p[@]}" $stamp "$@"
for part in boot ramcheck vblank sa1 upload sprites map save text; do as "$part" "$out/src/platform/$part.s" "${p[@]}" -I "$out/src/colour" "$@"; done
as j_sprites "$here/sprites.s" "${p[@]}" "$@"
# The sound: its two sides, and the areas of the soundtracks from build/own/rom (sound/own/make.py)
for part in main logic; do as "a_$part" "$out/src/sound/$part.s" "${p[@]}" -I "$out/src/engine" "$@"; done
as a_banks "$banks/sound.s" --bin-include-dir "$banks"
late=()
if [ "$steps" != 50 ]; then		# a room that is full makes no more smoke and fewer sparks when the frame's clock says so (pools.s, pool_burst; hits.s), and shows nobody between two steps (step.s)
	clock=$(sed -n 's/^sh_clock[[:space:]]*= \$\([0-9A-Fa-f]*\).*/\1/p' "$out/src/platform/platform.inc")
	[ -n "$clock" ] || { echo "platform.inc: no sh_clock" >&2; exit 1; }
	busy=$(sed -n 's/^sh_busy[[:space:]]*= \$\([0-9A-Fa-f]*\).*/\1/p' "$out/src/platform/platform.inc")		# ... and how long the last one was
	[ -n "$busy" ] || { echo "platform.inc: no sh_busy" >&2; exit 1; }
	late=(-DFRAME_CLOCK=$((16#$clock)) -DFRAME_BUSY=$((16#$busy)))
fi
# The engine, with banks for the routines of types besides its own (bank.s): the table `acts` stands first in each of them
as e_step "$out/src/engine/step.s" -DACTS_APART=1 ${late[@]+"${late[@]}"} "${e[@]}" "$@"
for part in list random pass cells contact map kinds script gates helpers rest; do as "e_$part" "$out/src/engine/$part.s" -DACTS_APART=1 "${e[@]}" "$@"; done
for half in 0 128; do as "e_after$half" "$out/src/engine/after.s" -DHALF=$half "${e[@]}" "$@"; done
as e_pools "$out/src/pools/pools.s" ${late[@]+"${late[@]}"} "${e[@]}" "$@"
as e_pool_draw "$out/src/pools/draw.s" ${late[@]+"${late[@]}"} -I "$out/src/pools" -I "$out/src/drawing" -I "$out/made" --bin-include-dir "$out/src/engine" "$@"
for ((bank = 1; bank <= type_banks; bank++)); do as "e_bank$bank" "$out/src/engine/bank.s" -DTYPE_BANK=$bank "${e[@]}" "$@"; done
for unit in "${units[@]:1}"; do
	read -r bank group <<< "$unit"
	for half in 0 128; do as "e_types${bank}_${group}_$half" "$out/src/engine/objects.s" -DTYPE_BANK=$bank -DGROUP=$group -DHALF=$half ${late[@]+"${late[@]}"} "${e[@]}" "$@"; done
done
# The bosses: the frame, and one file for each. Their code gets a bank of its own; boss_gates.s has the engine's side of it
python3 -B "$here/boss_bank.py" "$boss_src" "$out/src/bosses" "$out/src/engine"
bosses=$(python3 -B "$boss_src/make_list.py" "$out/bosses")
python3 -B "$boss_src/make_looks.py" "$out/bosses" --art "$art" --back "$back" > "$out/bosses/looks.log"
b=(-I "$out/src/bosses" -I "$out/bosses" -I "$root/src" "${e[@]}")
as x_gates "$here/boss_gates.s" -I "$root/src" "${e[@]}" "$@"
for part in frame contact walls draw; do as "x_$part" "$out/src/bosses/$part.s" "${b[@]}" "$@"; done
for part in body picture; do plain "x_$part" "$out/src/bosses/$part.s" -I "$out/src/bosses" "${u[@]}"; done
plain x_looks "$out/bosses/boss_looks.s" "${u[@]}"
as x_art "$out/bosses/boss_art.s" --bin-include-dir "$out/bosses"
for boss in $bosses; do as "x_$boss" "$out/bosses/$boss.s" "${b[@]}" "$@"; done
for part in step walls view lean entries; do as "q_$part" "$out/src/player/$part.s" "${e[@]}" "$@"; done
for wet in 0 1; do as "q_act$wet" "$out/src/player/act.s" -DWET=$wet "${e[@]}" "$@"; done
as j_banks "$here/banks.s"
# The weapons: in the engine's bank, their drawing in another
if [ "$steps" = 50 ]; then
	places=(-DPLACES_STAY=1)
else					# their smoke comes from the pool (drops.s), a full frame gets fewer sparks (hits.s), and half of an end waits (ENDS_LATER: SPARE_WORK, above)
	most=$(sed -n 's/^POOL_NEW_MOST[[:space:]]*=[[:space:]]*\([0-9][0-9]*\).*/\1/p' "$out/src/pools/pool.inc")
	[ -n "$most" ] || { echo "pool.inc: POOL_NEW_MOST is not there" >&2; exit 1; }
	places=(-DCLOUDS_MOST="$most" -DENDS_LATER=1 "${late[@]}")
fi
w=("${places[@]}" -I "$weapons" -I "$out/src/engine" -I "$out/weapons" --bin-include-dir "$out/weapons")
for part in shots walls other hits fire effects numbers drops weapons; do as "w_$part" "$weapons/$part.s" "${w[@]}" "$@"; done
for quarter in 0 64 128 192; do as "w_act$quarter" "$weapons/act.s" -DQUARTER=$quarter "${w[@]}" "$@"; done
for part in frame modes host save entries; do as "m_$part" "$out/src/main/$part.s" "${m[@]}" "$@"; done
ends=(); [ "$steps" = 50 ] || ends=(-DENDS_LATER=1)
as r_room "$out/src/room/room.s" ${ends[@]+"${ends[@]}"} -I "$out/src/room" -I "$out/src/engine" -I "$data" -I "$root/src" "$@"
as r_load "$room/load.s" -I "$room" -I "$out/src/platform" -I "$out/pack" -I "$root/src" "$@"
as r_data "$out/pack/room_data.s" --bin-include-dir "$out/pack"
for part in backgrounds currents; do as "b_$part" "$out/back/$part.s" -I "$root/src/backgrounds" -I "$out/src/platform" -I "$out/src/colour" "$@"; done
as b_data "$out/pack/back_data.s" -I "$out/src/platform" -I "$out/src/colour"
# The sprites: the drawing, the fixed cells, Quote, the small things and the loader; then what pictures.py has made of the art
d=(-I "$out/src/drawing")
spare=()
[ "$steps" = 50 ] || spare=(-DSPARE_WORK=1)		# the search for near sprites runs behind the frame, too (sprites_scan)
for part in draw cells weapon quote shots slots turns cuts; do as "d_$part" "$out/src/drawing/$part.s" "${d[@]}" ${spare[@]+"${spare[@]}"} "$@"; done
as d_lines "$out/src/drawing/lines.s" -I "$out/src/platform" "$@"
as d_small_names "$out/src/drawing/small_names.s" "${w[@]}" -I "$out/src/platform" -I "$out/src/player" -I "$out/src/script" "${d[@]}"
for part in small_effects small_rooms loads cut_tables sprite_tables rooms; do as "d_$part" "$out/made/$part.s" "${d[@]}" --bin-include-dir "$out/made"; done
for bank in $(seq 0 $(($(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["banks"])' "$out/made/pictures.json") - 1))); do as "d_pictures_$bank" "$out/made/pictures_$bank.s" "${d[@]}"; done
as d_small_shots "$out/made/small_shots.s" "${d[@]}" --bin-include-dir "$out/made"		# behind the loop of bank 0: each bank of pictures begins with its own
as j_doors "$out/made/doors.s"
as j_draw "$here/draw.s" "${e[@]}" "$@"
as j_ride "$here/ride.s" "${e[@]}" "$@"
as j_engine_names "$here/engine_names.s" "${e[@]}" "$@"
as j_draw_names "$here/draw_names.s" -I "$out/src/drawing"
as j_agree "$here/agree.s" -I "$root/src" "${e[@]}" "$@"
plain j_agree_platform "$here/agree_platform.s" "${u[@]}"
# The interface, the colours, the scripts
for part in ui box box_cuts fade fade_water status menu lend items minimap title sky super saving files options controls soundtest pause over behind warp credits points unpack film settings; do plain "u_$part" "$out/src/ui/$part.s" "${u[@]}"; done
for part in ui_data menu_data credits_data sky_colours film_data; do plain "g_$part" "$gen/$part.s" "${u[@]}"; done
for part in colour colour_main; do as "c_$part" "$out/src/colour/$part.s" "${u[@]}"; done
as c_world "$out/src/colour/world.s" "${u[@]}" -I "$out/src/engine"
as c_data "$colours/colour_data.s" "${u[@]}"
as c_banks "$colours/colour_banks.s" --bin-include-dir "$colours"
for part in script items world never; do plain "s_$part" "$out/src/script/$part.s" -I "$out/src/script" -I "$out/src/ui" -I "$out/src/platform" -I "$gen" -I "$data"; done
python3 -B "$root/tools/art/small_font.py" "$root/src/ui/convert/font.txt" "$out/made/font.chr"
python3 -B "$root/src/ui/convert/start.py" "$out/made"		# the screen at power-on, with the name in src/PORTER
as start "$out/src/platform/start.s" "${p[@]}" -I "$out/made" --bin-include-dir "$out/made" "$@"
as j_font "$here/font.s" --bin-include-dir "$out/made"
# The orders in so many lots at once (not every xargs -I takes lines as long as these)
jobs=${JOBS:-5}
pids=()
for ((lot = 0; lot < jobs; lot++)); do
	awk -v n="$jobs" -v lot="$lot" 'NR % n == lot' "$out/orders" > "$out/orders.$lot"
	bash -e "$out/orders.$lot" &
	pids+=($!)
done
for pid in "${pids[@]}"; do wait "$pid"; done
"$cc/ld65" -C "$out/link.cfg" -o "$out/game.sfc" -m "$out/game.map" -Ln "$out/game.lbl" --dbgfile "$out/game.dbg" "${objects[@]}" "$out/names/names.lib"
python3 "$root/tools/convert/fix_checksum.py" "$out/game.sfc"
python3 -B "$here/stamp.py" --agree "$out/game.sfc" || { mv "$out/game.sfc" "$out/game.bad.sfc"; exit 1; }		# the shown number and the header
python3 -B "$here/rom.py" "$out" > "$out/parts.txt" || { cat "$out/parts.txt"; mv "$out/game.sfc" "$out/game.bad.sfc"; exit 1; }		# size, registers and places agree
python3 -B "$here/tiles.py" "$out" > "$out/tiles.txt" || { cat "$out/tiles.txt"; mv "$out/game.sfc" "$out/game.bad.sfc"; exit 1; }		# the engine's four lists of what a tile is agree
python3 -B "$here/budget.py" "$out" "$banks" > "$out/budget.txt" || { cat "$out/budget.txt"; mv "$out/game.sfc" "$out/game.bad.sfc"; exit 1; }		# no more than 8 MB less 64 KB, and what takes how much
python3 -B "$here/fxpak_places.py" "$out/game.dbg" > "$out/fxpak.txt" || { cat "$out/fxpak.txt"; mv "$out/game.sfc" "$out/game.bad.sfc"; exit 1; }		# what stops the game on the FXPak Pro
[ -n "${KEEP_DBG:-}" ] || rm -f "$out/game.dbg"			# 75 MB; KEEP_DBG=1 keeps it
python3 -B "$here/header.py" "$out/game.sfc" > "$out/header.txt" || { cat "$out/header.txt"; exit 1; }		# no second place looks like a header
python3 -B "$here/near_calls.py" "$out/game.map" > "$out/near.txt" 2>&1 || { cat "$out/near.txt"; exit 1; }
NAMES_CART="$(cd "$out" && pwd)" python3 -B "$root/tools/names/check.py" --map "$out/game.map" > "$out/empty.txt" 2>&1 || true		# its answer is shown when the next line stops the build
# A variable that nobody has, or that its owner does not show the others: the game would read an empty one in its place
! grep "^EMPTYC" "$out/game.map" || { cat "$out/empty.txt"; exit 1; }
cat "$out/parts.txt" "$out/budget.txt"
