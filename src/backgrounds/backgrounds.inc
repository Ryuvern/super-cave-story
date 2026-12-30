; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; Moving backgrounds and room effects: everything another part needs. Include platform.inc and
; fx.inc first.
; All routines: SA-1, A and X 16 bits, D = $3000, data bank 0, end in RTL. They change A, X, Y unless something else is said.
.ifndef BACKGROUNDS_INC
BACKGROUNDS_INC = 1

.ifndef STEPS
STEPS		= 60			; steps of the game in a second: 60, or 50 to compare with the original (src/engine/time.inc)
.endif

; ---------------------------------------------------------------- record of a room, in bank 0, written by convert.py
BACK_KIND	= 0			; KIND_... * 2
BACK_SCREEN	= 2			; BGMODE, BG1SC, BG2SC, BG12NBA
LARGE_TILES_1	= $10			; BGMODE: layer 1 has tiles of 16 x 16 and shows the room; neither has: clouds are on both
LARGE_TILES_2	= $20			; layer 2 has: the room is there, and a boss has layer 1 (UNDER_ROOMS in convert.py)
BACK_ZERO	= 6			; colour 0: what shows where no layer has a pixel
BACK_X		= 8			; layer 2's place where the camera does not move it, and a sky's still part
BACK_Y		= 10
BACK_SINK	= 12			; skies: 65536 * pixels that the sky sinks for each pixel that the camera rises; 0 = none
BACK_JOBS	= 14			; address of the uploads: their number, then jobs as `upload` takes them
BACK_CURRENTS	= 16			; address of the room's moving water (a job for its first row of tiles), 0 = none
BACK_BYTES	= 18

; The stage table's kinds 0 to 7, then ours
KIND_FIXED	= 0			; the picture stands still
KIND_HALF	= 1			; it moves half as far as the room
KIND_FULL	= 2			; ... as far as the room
KIND_WATER	= 3			; no picture; the Core's water in front of everything
KIND_NONE	= 4			; no picture, colour 0 only
KIND_LEFT	= 5			; it runs to the left (Ironhead)
KIND_SKY	= 6			; sky with four layers of clouds; things fall to the left
KIND_SKY_STILL	= 7			; the same; things fall straight down
KIND_CLOUDS_UP	= 8			; the ending: large clouds rise past (Fall)
KIND_CLOUDS_LEFT = 9			; ... or come from the right (e_Sky)
KIND_CLOUDS_ASK	= 10			; Fall between two steps: its spawner says KIND_CLOUDS_UP again in the next one ...
KIND_CLOUDS_END	= 11			; ... or is no longer there: no cloud comes from below any more

; ---------------------------------------------------------------- video memory of the special pictures
WIDE_CHR	= $7000			; skies, the ending's clouds, the graveyard's light: up to 256 tiles
WIDE_MAP	= $1C00			; ... and their map of 64 x 64 entries, up to $2BFF. These rooms have at most 80 blocks ($0000-$13FF)
LONG_MAP	= $2400			; map of 64 x 32 entries for a picture that is 48 pixels wide, behind its tiles

; The Core's water lies on the text layer
WATER_ROW	= 45			; first of the rows of its map that the interface leaves free: 11 of the 19 for the water
WATER_ROWS	= 11			; ... and the last eight of them are the pause's window's (src/ui/pause.s): so the water goes on beside it
WATER_TILE	= 219			; first of 24 tiles
WATER_PALETTE	= 4
BEHIND_ROWS	= 8			; the room's picture behind a boss who has layer 2: from WATER_ROW on, above the pause's window (src/bosses/behind.py)

; ---------------------------------------------------------------- HDMA
CH_SKY		= CH_BANDS		; channel 5: layer 2's scroll, both directions
CH_FRONT	= CH_WINDOW		; channel 7: layer 1's scroll, only in the two rooms with nothing but clouds
SKY_BANDS	= 5
SKY_WIDTH	= 320
SKY_BYTES	= SKY_BANDS * 5 + 1
; Its places in the packet, FX_..., are those of colour.inc, through the platform's fx.inc
FX_SKY		= PKT_FX + FX_TABLES + WINDOW_BYTES
.assert FX_SKY + SKY_BYTES <= PKT_FX + PKT_FX_SIZE, error, "the sky's table does not fit"

MATH_1		= $2251			; the SA-1's multiplier. Whoever divides puts $2250 back to 0
MATH_2		= $2253
MATH_RESULT	= $2306			; five cycles later

; ---------------------------------------------------------------- what others call
.global back_boot			; once, in game_init
.global back_room			; X = record. In the dark packet of a room change, after the room's own tiles
.global back_kind			; KIND_... * 2 of the room: 10 and 12: what lies about is blown to the left (types 1, 86, 87)
.global back_step			; every step of the game that is not frozen (the original's bit 1 of the game's flags)
.global back_frame			; every frame, after camera_show
.global back_boss, back_boss_gone	; A = BG2SC: layer 2 shows a boss's map from this packet on; and the room's own again
; behind_lines: the same for the picture of a room behind a boss who has layer 2. behind_colours is the interface's (ui.s): not 0 = there is such a boss
.global behind_lines
.global behind_colours : far
.global water_lines			; the interface calls it for lines of the text layer that it does not use: see there
.global back_water_again		; the water's pictures once more, after a screen of the interface. C = 1: no room in this packet
.global currents_frame			; every frame, also in a frozen game
.global back_at				; the record of the room
.global back_water			; the water's surface in the room, whole pixels
.endif
