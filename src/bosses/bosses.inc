; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The frame for the bosses: what a boss's routine and the parts around it need.
; A file of src/bosses says HALF = 0 and includes this: then e_x ... are the fields of part 0 through D, and the macros of
; engine.inc (MOVE_Y ...) work on it.
; The rule for every boss's routine and for the macros here: SA-1, A16, X16, DB = 0, BMAP = BOSS_BLOCK, D = PARTS. A macro that wants another D says so.
.ifndef BOSSES_FRAME_INC
BOSSES_FRAME_INC = 1
.ifndef HALF
HALF	= 0
.endif
.include "engine.inc"

; ---- Where the parts are
; 20 records like those of the objects (record.inc), behind the blocks of the room ($41:3000). The weapons read them as
; f:RECORDS + field,x with the handle BOSS_HANDLE + 128 * part. A boss's routine reads them through the window: BMAP = BOSS_BLOCK,
; D = PARTS. So part 0 is e_x ..., and every part is a:PART3 + r_x with DB = 0.
.ifndef BOSS_PARTS
BOSS_PARTS	= 20
.endif
BOSS_RECORDS	= $413000
BOSS_BLOCK	= (BOSS_RECORDS - $400000) / $2000		; 9
PARTS		= WINDOW + ((BOSS_RECORDS - $400000) .mod $2000)	; $7000
BOSS_HANDLE	= .loword(BOSS_RECORDS - RECORDS)		; $F000
.repeat BOSS_PARTS, N			; PART0 to PART19. (No macro PART(n): ca65 takes the rest of the line for n.)
	.ident(.sprintf("PART%d", N)) = PARTS + N * RECORD_SIZE
.endrepeat
; What a boss keeps beside its parts: 948 bytes behind them, in the same window
BOSS_VARS	= PARTS + BOSS_PARTS * RECORD_SIZE		; $7A00 = $41:3A00
boss_blink	= BOSS_VARS		; the original's count for the white flicker after a hit, one byte (0x4BC7C8)
boss_shown	= BOSS_VARS + 2		; parts whose number rises in the next step: a count, then their offsets
boss_shown_list	= BOSS_VARS + 4		;	(2 * BOSS_PARTS bytes)
boss_top	= BOSS_VARS + 44	; 2 * the highest part this boss uses: where the scan of each step begins
boss_eye	= BOSS_VARS + 46	; offset of the part that the camera follows + 1, 0 = none
boss_span	= BOSS_VARS + 48	; the offset behind the highest part this boss uses
boss_harmless	= BOSS_VARS + 50	; not 0 = no part of this boss can hurt, push or tell anything to who touches it: nobody asks (the Core says so)
BOSS_LAYER_VARS	= BOSS_VARS + 64	; the drawing's: drawing.inc
BOSS_OWN	= BOSS_VARS + 384	; from here on each boss has names of its own: OWN_VARS, then BOSS_VAR "name", size
BOSS_OWN_END	= BOSS_VARS + 948
; The camera reads the place it follows in bank $40 (camera_on_point). The parts are in bank $41, so the followed part's x and y are
; copied to BOSS_EYE_PLACE (engine's memory.inc) in each step while it follows one

; ---- A part's record
; These fields mean what they mean for an object: x, y, xspeed, yspeed, dir, state, timer, timer2, animtimer, damage, hp, frame, hit_*,
; bits, touch, shaking, damage_shown, flag, event, sounds (low byte hurt, high byte death), size.
; r_type is not a type: PART_GONE, PART_ALIVE, or PART_OF_0 for a part whose hits take the life of part 0 (the original's $10 in `alive`).
PART_GONE	= 0
PART_ALIVE	= 1
PART_OF_0	= 2		; = BOSS_PART_OF_0 of the weapons
; Fields that only the lists of objects use have another meaning in a part:
r_view_front	= r_next	; the original's view box in pixels: where the picture is from the middle
r_view_top	= r_prev
r_view_back	= r_exp		; the weapons read it: how wide the smoke of its death spreads
r_view_bottom	= r_place
r_look		= r_pics	; what the drawing shows for it: LOOK_* of drawing.inc and looks.inc, 0 = nothing
r_count1	= r_own		; the original's four counts and second speeds, for the routines that use them
r_count2	= r_own_2
r_count3	= r_own_4
r_count4	= r_own_6
r_xspeed2	= r_own_8
r_yspeed2	= r_own_10
r_mark_x	= r_xmark	; free for the routine, 4 bytes each
r_mark_y	= r_ymark
.ifdef HALF
e_view_front	= r_view_front + HALF
e_view_top	= r_view_top + HALF
e_view_back	= r_view_back + HALF
e_view_bottom	= r_view_bottom + HALF
e_look		= r_look + HALF
e_count1	= r_count1 + HALF
e_count2	= r_count2 + HALF
e_count3	= r_count3 + HALF
e_count4	= r_count4 + HALF
e_xspeed2	= r_xspeed2 + HALF
e_yspeed2	= r_yspeed2 + HALF
.endif

.include "drawing.inc"		; LOOK_*, and boss_lines: how many lines of the body are shown. LOOK_<BOSS>_<NAME>: looks.inc, which every boss file has

BIT_KILL_EVENT	= $0200		; the original's bits that the objects' engine.inc does not name
BIT_SHOWS_DAMAGE = $8000

; ---- A boss's routine
; BOSS n, name: the entry of boss n. It is called once a step with D = PARTS, DB = 0, A16, X16 and BMAP = BOSS_BLOCK, while part 0 is
; alive, and ends with rts. It may change A, X, Y. Helpers that want D = 0 (smoke_right, number_new) stand between D_ZERO and D_PARTS.
.macro BOSS number, name
	.export .ident(.sprintf("boss_%d", number))
	.a16
	.i16
.ident(.sprintf("boss_%d", number)):
.endmacro
; D_ZERO, D_PARTS: D = 0 for the engine's helpers, and D = the parts again. They change A, N and Z; the carry stays
.macro D_ZERO
	lda #0
	tcd
.endmacro
.macro D_PARTS
	lda #PARTS
	tcd
.endmacro
; OWN_VARS, then a line BOSS_VAR for each: a boss's own variables, from BOSS_OWN on. Only one boss is there at a time, so all of them use the same bytes;
; boss_start has cleared them
.macro OWN_VARS
BOSS_VAR_AT .set BOSS_OWN
.endmacro
.macro BOSS_VAR name, size
	.ident(name) = BOSS_VAR_AT
	BOSS_VAR_AT .set BOSS_VAR_AT + (size)
	.assert BOSS_VAR_AT <= BOSS_OWN_END, error, "This boss has too many variables of its own"
.endmacro
; A new object at new_x, new_y: A = type. Its speeds and parent are 0 unless the caller has set them before; from place 256, as every
; object that a boss makes. Changes A, X, Y. Carry set = no place
.macro BOSS_MAKES
	ldy #LATE_PLACES
	jsr create_object
.endmacro
; new_x, new_y = the place of the part in D with dy added to y (a constant). Changes A
.macro NEW_AT_BODY dy
	lda e_x
	sta new_x
	lda e_x + 2
	sta new_x + 2
	.if (dy) = 0
	lda e_y
	sta new_y
	lda e_y + 2
	sta new_y + 2
	.else
	lda e_y
	clc
	adc #.loword(dy)
	sta new_y
	lda e_y + 2
	adc #.hiword(dy)
	sta new_y + 2
	.endif
.endmacro
; The same field of another part = this one's + a constant: x and y of the parts that hang on the body. 32 bits, 34 cycles.
; Changes A. shared_words.inc has the same for a part that is given by its name (HANG_AT)
.macro HANG part, field, offset
	lda field
	clc
	adc #.loword(offset)
	sta a:.ident(.sprintf("PART%d", part)) + field
	lda field + 2
	adc #.hiword(offset)
	sta a:.ident(.sprintf("PART%d", part)) + field + 2
.endmacro

.global boss_sleeps, step_boss, boss_after, boss_start, boss_shakes, boss_numbers, boss_contact, boss_walls, boss_tiles, boss_hard
.global boss_acts, boss_tops, boss_looks, boss_none, boss_place_near, boss_smokes, boss_pixels
.global obj_boss_state, obj_boss_bar, boss_life, camera_on_boss, draw_boss
.global boss_there		; 2 * the number of the room's boss, 0 = none
.global boss_bar		; handle whose life the bar shows: an object, BOSS_HANDLE, or 0
.global boss_records : far
.endif
