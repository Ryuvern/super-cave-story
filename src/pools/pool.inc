; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The pool of small things: smoke, drops, trails, red energy and clouds as records of 16 bytes instead of objects.
; In the game (-D POOLS=1) create_object puts these types here; in the comparison build they stay objects.
.p816
POOL_RECORD	= 16
POOL_PLACES	= 128
POOL_FEW	= 64			; ... in a room whose map leaves no place for them
POOL_SIZE	= POOL_PLACES * POOL_RECORD
POOL_OTHERS	= 40			; the lowest places: red energy that swarms leaves them to all other kinds
POOL_NEW_MOST	= 24			; so many new ones by create_object in one step
; Bursts (pool_burst): what a step does not take waits for the next one, so none is lost for want of time, only for want of a place
POOL_BURST_MOST	= 24			; so many clouds in one step,
POOL_BURST_LEAST = 4			; ... and at least so many of those that wait, however full the frames are
; A boss's great burst hides him, as in the original, whose list of sprites has no end. So while smoke_first counts down the objects leave places for its smoke (src/main/frame.s)
SMOKE_KEEPS	= 40			; so many of the table's 128 places, towards the end 2 for each step that is left
; The game knows how long its last frame was: sh_busy of the platform, in 16 cycles (FRAME_BUSY, src/join/build.sh)
GREAT_AIM	= 150000 / 16		; a boss's great burst is made as if a frame had to end here; how many small things are drawn: FRAME_AIM of src/main/main.inc

; A record. Whoever reads a byte as a word gets the field behind it as well. A free one has the kind 0 and the picture pool_free
P_KIND		= 0			; 1 byte: K_*
P_X		= 1			; 3 bytes: the middle, 1/512 pixel, and POOL_LIFT, so that it is never below 0 and no carry leaves the third byte
P_Y		= 4			; 3 bytes, the same
P_TIMER		= 7			; 1: counts up to 255; the swarm: how hard it is pulled, less 1
P_MORE		= 8			; 1: smoke: 2 * the frames since it began to fly; the swarm: its limit, half of its highest speed across
P_PARENT	= 9			; 1: the swarm: the number of its parent's record; 0 for all others, so P_MORE can be read as a word
P_PIC		= 10			; 2: the row of its picture in this room (ROW_*); from $8000 on when the drawing has to work out where it has flown
P_XS		= 12			; 2: smoke: the speed it began with
P_YS		= 14			; 2
POOL_LIFT	= 1024 / 128		; 1024 pixels, for the upper word of a place
LIFT_HALVES	= 1024 * 2		; the same in half pixels, as a place is from its second byte on

; Kinds: the place in the tables of pools.s. A "new" one has not had its first step, in which the original does not move it
K_SMOKE_NEW	= 2			; type 4
K_SMOKE		= 4
K_SMOKE_UP_NEW	= 6			; type 4 with the direction up: the original has other pictures for it (a missile's burst, Curly's end)
K_SMOKE_UP	= 8
K_UD_NEW	= 10			; 287
K_UD		= 12
K_PLAIN		= 14			; below: smoke, whose place the drawing works out
K_TRAIL		= 14			; 265
K_SPIN		= 16			; 286
K_FAN		= 18			; 199
K_CLOUD_NEW	= 20			; 295
K_CLOUD		= 22
K_FLICKER	= 24			; from here on the picture is another one at random in every frame
K_DROP		= 24			; 73
K_DROP_LAVA	= 26			; 73 with the direction right: the same in red
K_RED_FALL	= 28			; 270 down
K_RED_RISE	= 30			; 270 up
K_SMOKE_UNSEEN	= 32			; type 4 that a script made while the game stands: far above the room until the game goes on (pool_unborn)
K_FRESH		= 32			; more, for K_SMOKE_NEW (34) and K_SMOKE_UP_NEW (38): made while pool_step's walk still waits (pool_behind)
K_RED_SWARM_NEW	= 40			; 270 right, until it has been pulled across and down
K_RED_SWARM	= 42			; the highest kind: its loop asks only whether the next one's is as high

; The rows of a room (make_rows.py), 4 bytes for each picture. Two blocks: what flies (from $8000 on in its bank), the rest (below)
;	+0	where its corner is from the middle: (y - POOL_UP) * 256 + x - LEFT (draw.inc)
;	+2	tile word. 0: a picture that needs more: +0 is the address of what draws it, and the picture itself lies ROWS_MORE bytes further
ROW		= 4
ROW_SMOKE	= 0			; 8: the first one is empty, as the original's
ROW_SMOKE_UP	= 8			; 8
ROW_UD		= 16			; 7
ROWS_FLY	= 23
ROW_TRAIL	= 0			; 3
ROW_SPIN	= 3			; 3
ROW_FAN		= 6			; 5
ROW_DROP	= 11			; 8: the noise has three bits, the original five pictures: the last three are the second, third and fourth again
ROW_DROP_LAVA	= 19			; 8
ROW_RED		= 27			; 8: two pictures in turn
ROW_CLOUD	= 35			; 4: the largest first; then the two smallest once more, for those that fly (the two larger ones that do are layers). All but the largest and the smallest that rise lie behind the layers
ROWS_REST	= 41
; ROWS_MORE bytes further, for every row: the picture itself, its corner and its tile; a cloud has the address of its list there
; ROWS_LAST bytes further: +0 what draws it when its place has an odd number, +2 its size as the sprite table has it: 2 = 16 x 16, 0 = 8 x 8
ROWS_MORE	= ROWS_REST * ROW
ROWS_LAST	= 2 * ROWS_MORE
FLY_MORE	= ROWS_FLY * ROW		; the same two for what flies: its block has fewer rows
FLY_LAST	= 2 * FLY_MORE
; Three and four times as far, only for a picture whose sprite is loaded while something near the screen needs it: +0 its bit in
; sprites_ready; then what draws it when it is there, +0 at an even place, +2 at an odd one
POOL_UP		= 6			; so far above the screen the main zone of the pool's drawing begins: a corner is 0 to 9 pixels above its thing

.global seeds_on, pool_new, pool_burst, pool_settle, pool_step, pool_clear, pool_behind, pool_delete, pool_kind_of
.global pool_draw : far, pool_room : far, pool_smoke_up : far, pool_unborn : far
POOL_LEAVES	= 8			; of small_left, for the trails and effects that are drawn behind the pool
POOL_LATE	= 48 + POOL_LEAVES	; the most small things when sh_clock has counted at the pool's turn: 57 % of the frame are used,
POOL_LATEST	= 10 + POOL_LEAVES	; ... and when it has counted to 3: 65 %
