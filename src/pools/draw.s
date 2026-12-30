; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The pool's small things on the screen: a loop of its own over their 16 bytes, in the drawing's sprite table (src/sprites).
; For each thing one word says what to draw: P_PIC, the row of its picture in this room (pool.inc, ROW_*). pool_step and pool_new keep it up to date, so
; nothing is looked up here: the row has the corner and the tile. All that lies beside the screen's main zone goes a slower way, SLOW.
;	pool_draw	after draw_objects (in rooms 71 and 78 before them), before the effects: it is one of the calls between draw_begin and draw_end
;	pool_room	A = the room's number, when a room begins: which rows are its own
;	pool_smoke_up	which pictures smoke with the direction up has: src/sprites/weapon.s says it when a weapon's pictures come or go
; All are far, A16, X16; pool_draw with D = the drawing's page, any DB. This file has the drawing's names (draw.inc), so it has none of engine.inc's.
.include "draw.inc"
.include "pool.inc"
.p816
.import pool_things : far, pool_begin : far, pool_end : far, pool_noise : far, pool_rows_fly : far, pool_rows_rest : far, pool_rows_up : far, pool_rows_less : far, small_left, small_limit, smoke_first
.import sprites_ready : far, sprites_next : far
.export pool_free
.import smoke_way : far
.a16
.i16

; The multiplier: the first factor stays from one product to the next. It is ready after 5 cycles
MUL_1	= $002251
MUL_2	= $002253
MUL_OUT	= $002306
.define BANK ^pool_free << 16
.define Q .loword(pool_things)
.define BOTH_BYTES * $0101
ZONE_LINES	= SCREEN_H + POOL_UP	; the main zone here: from POOL_UP above the screen to its last line, and across as the drawing's
JUST_SEEN	= .loword(-15)
NOISE_STEP	= 3 * ROW		; from one flickering thing to the next: the eight rows in turn, not one after the other
NOISE_ROWS	= 7 * ROW

; The drawing's words for the inside of one call. None is kept
p_cam_x		= draw_scratch		; the camera as the places are: with POOL_LIFT, in half pixels
p_cam_y		= draw_gy		; 1 less: C = 0 there
p_limit		= draw_p		; the stack pointer below this: no more. Either so many are drawn as small_left allows, or the table is full
p_end		= draw_corner		; behind the highest one
p_noise		= draw_before
p_x		= draw_corner_x
p_y		= draw_corner_y
p_who		= draw_group		; which half of its class it belongs to in a line that is too full: the things of the lower places, which are behind the others, are in the half that goes first
p_table		= draw_large		; P_TABLE. pool_draw puts it back: in rooms 71 and 78 the objects come after the pool and ask it which pictures are large. Shots and effects put a number of their own there
; The camera, as draw_camera left it.
CAMERA_X	= draw_cam_x
CAMERA_Y	= draw_cam_y

; ---- The parts of the loop. It stands here twice, for a place with an even number and for the one behind it: `off` = 0 or 16 from Y. p_who = which
; half of its class it belongs to in a line that is too full. S = the sprite table, DB = the records' bank

; A = where it is across, in the zone. C = 1 before
.macro P_ACROSS off
	lda a:Q + off + P_X + 1,y
	sbc <p_cam_x
	lsr a
.endmacro
; ... and down. C = 0 before
.macro P_DOWN off
	lda a:Q + off + P_Y + 1,y
	sbc <p_cam_y
	lsr a
.endmacro
; A += how far smoke has flown. P_FLY_X before P_FLY_Y: that one uses the first factor again. C = 0 afterwards, if nothing is wrong
.macro P_FLY_X off
	ldx a:Q + off + P_MORE,y	; 2 * its age: P_PARENT is 0
	lda f:smoke_way,x
	sta f:MUL_1
	lda a:Q + off + P_XS,y
	sta f:MUL_2
.endmacro
.macro P_FLY_Y off
	lda a:Q + off + P_YS,y
	sta f:MUL_2
.endmacro
.macro P_FLOWN
	clc
	adc f:MUL_OUT + 2
.endmacro
; An entry of the size that is not usual in this room: size = its bits. A byte: 16 bits would write the next entry too, but not on the FXPak Pro
.macro P_SIZE size
	tsc
	lsr a
	lsr a				; C = 1
	adc <draw_bits
	tax
	sep #$20
	.a8
	lda #size
	sta f:BITS,x
	rep #$20
	.a16
.endmacro
; The entry is there: whose it is, and whether one more may be drawn. C = 1 afterwards
.macro P_SEEN enough
	tsx
	lda <p_who
	sta f:INFO,x
	cpx <p_limit
	bcc enough
.endmacro

; What nearly all of them need. C = 1 before each of these, and when the next one follows
.macro P_PLAIN off, fly, special, out_x, out_y, enough
	ldx a:Q + off + P_PIC,y
	bmi fly
	lda f:BANK + 2,x
	beq special
	pha
	P_ACROSS off
	cmp #ZONE_W
	bcs out_x
	sta <p_x
	P_DOWN off
	cmp #ZONE_LINES
	bcs out_y
	xba
	ora <p_x
	adc f:BANK,x			; C = 0
	pha
	P_SEEN enough
.endmacro

; Smoke: the same, and the way that it has flown. size: P_SIZE
.macro P_SMOKE off, out_x, out_y, enough, size
	P_FLY_X off
	P_ACROSS off
	P_FLOWN
	cmp #ZONE_W
	bcs out_x
	sta <p_x
	P_FLY_Y off
	P_DOWN off
	P_FLOWN
	cmp #ZONE_LINES
	bcs out_y
	xba
	ora <p_x
	ldx a:Q + off + P_PIC,y
	.ifblank size
	adc f:BANK,x			; C = 0
	.else
	adc f:BANK + FLY_MORE,x
	.endif
	pha
	.ifnblank size
	P_SIZE size
	.endif
	P_SEEN enough
.endmacro

; A picture that is not of the usual size, or another one in every frame. C = 1 before
.macro P_OTHER off, flickers, out_x, out_y, enough, size
	.if flickers
	lda <p_noise
	adc #NOISE_STEP - 1
	and #NOISE_ROWS
	sta <p_noise
	adc a:Q + off + P_PIC,y		; C = 0
	tax
	sec
	.endif
	lda f:BANK + ROWS_MORE + 2,x
	pha
	P_ACROSS off
	cmp #ZONE_W
	bcs out_x
	sta <p_x
	P_DOWN off
	cmp #ZONE_LINES
	bcs out_y
	xba
	ora <p_x
	adc f:BANK + ROWS_MORE,x	; C = 0
	pha
	.ifnblank size
	P_SIZE size
	.endif
	P_SEEN enough
.endmacro

; It is not in the main zone. A = its place across or down there, where what is left of it or above comes as a number just below $8000 (or beyond it, for
; smoke that has crossed the edge). So far away that no picture reaches the screen, it is over; else SLOW looks again. Its tile is in the table: back
CORNER_MOST	= 24			; make_rows.py: a corner is 0 to 24 pixels right of what P_ACROSS says, and 6 to 15 above what P_DOWN says
CORNER_UP	= 9
.macro P_BESIDE out_x, out_y, next, slow
	.local near, gone
out_x:	cmp #SCREEN_W
	bcc near
	cmp #$8000 - 15 - CORNER_MOST
	bcs near
gone:	pla
	sec
	jmp next
out_y:	cmp #ZONE_LINES + CORNER_UP
	bcc near
	cmp #$8000 - 15 + POOL_UP
	bcc gone
near:	pla
	jmp slow
.endmacro

; Beside the main zone: it may reach over an edge, be above the first line, or be seen nowhere. X = its row, or P_PIC says it (smoke)
.macro P_SLOW off, flies, next, enough
	.local MORE, LAST
	.if flies
	MORE = FLY_MORE
	LAST = FLY_LAST
	.else
	MORE = ROWS_MORE
	LAST = ROWS_LAST
	.endif
	.if flies
	P_FLY_X off
	.endif
	sec
	P_ACROSS off
	SIGNED
	.if flies
	P_FLOWN
	ldx a:Q + off + P_PIC,y
	.endif
	sta <p_x
	lda f:BANK + MORE,x
	and #$00FF
	clc
	adc <p_x
	cmp #SCREEN_W
	bcc :+
	cmp #JUST_SEEN
	bcc next
:	sta <p_x
	.if flies
	P_FLY_Y off
	.endif
	clc
	P_DOWN off
	SIGNED
	.if flies
	P_FLOWN
	.endif
	sta <p_y
	lda f:BANK + MORE + 1,x
	ora #$FF00			; always below 0: a corner is not below its thing
	clc
	adc <p_y
	cmp #SCREEN_H
	bcc :+
	cmp #JUST_SEEN
	bcc next
:	sta <p_y
	lda f:BANK + MORE + 2,x
	beq next
	pha
	sep #$20
	.a8
	lda <p_y
	pha
	lda <p_x
	pha
	lda <p_x + 1			; 1 when x is below 0
	and #1
	ora f:BANK + LAST + 2,x
	sta <p_x
	rep #$20
	.a16
	tsc
	lsr a
	lsr a				; C = 1
	adc <draw_bits
	tax
	sep #$20
	.a8
	lda <p_x
	sta f:BITS,x
	rep #$20
	.a16
	P_SEEN enough
.endmacro
; The bit that lsr has put in front is that of the sign
.macro SIGNED
	bit #$4000
	beq :+
	ora #$8000
:
.endmacro
; P_TABLE: p_table = the stack pointer may not be below this in the table: what the pool leaves free. Shots and Quote get as many places as in the last frame, and
; MORE_SHOTS more. So do effects and numbers, but they share with the pool: 3 of 8 of what is free for both are the pool's, however many they took. Else the discs of
; many blasts at once left no smoke at all. In a boss's great burst (smoke_first) effects and numbers get only what the smoke leaves
.macro P_TABLE
	lda f:KEPT_SHOTS
	sec
	sbc f:KEPT_EFFECTS		; 4 * the entries of shots and Quote
	clc
	adc <draw_last
	adc #4 * MORE_SHOTS + 4		; C = 0
	sta <p_table
	.ifdef FRAME_CLOCK
	lda f:smoke_first
	bne :++
	.endif
	lda <draw_at
	sec
	sbc <p_table
	bcc :++				; nothing is free
	lsr a
	lsr a
	sta <p_x
	lsr a
	clc
	adc <p_x			; 3 / 8
	eor #$FFFF
	sec
	adc <draw_at
	inc a
	sta <p_x
	lda <draw_last
	clc
	adc f:KEPT_BEHIND
	adc #4 * MORE_SHOTS + 4		; C = 0
	cmp <p_x
	bcc :+
	lda <p_x
:	sta <p_table
:
.endmacro
; p_limit: small_left or the table, whichever allows less. draw_at counts the clouds as one entry each, so that a cloud is one thing for small_left
.macro P_LIMIT
	lda f:small_left
	sec
	sbc #POOL_LEAVES
	bcs :+
	lda #0
	clc
:	asl a
	asl a
	sta <p_limit
	lda <draw_at
	sec
	sbc <p_limit
	inc a
	sta <p_limit
	lda <p_table
	cmp <p_limit
	bcc :+
	sta <p_limit
:
.endmacro

; A cloud (295): the only picture with several entries. Its list: 4 * how many; then for each: across, down, tile, size, TURN; CLOUD_ENDS.
; A part is drawn when it is on the screen. X = its row. Y and the noise share a word meanwhile: the one is a multiple of 32, the other below it
CLOUD_ENDS	= $8000
CLOUD_WIDE	= 128			; no piece begins further to the left of its cloud's place, or ends further to the right (make_rows.py)
CLOUD_HIGH	= 128			; ... or above it, or ends further down
; side: "even_" or "odd_"
.macro P_CLOUD side, off, next
	.local part, on, end, unseen, seen_x, seen_y, near, beside
	P_ACROSS off
	SIGNED
	sta <p_x
	clc
	adc #CLOUD_WIDE + LEFT
	cmp #SCREEN_W + 2 * CLOUD_WIDE
	bcs beside
	P_DOWN off
	SIGNED
	sta <p_y
	clc
	adc #CLOUD_HIGH - POOL_UP
	cmp #SCREEN_H + 2 * CLOUD_HIGH
	bcc near
beside:	sec
	jmp next
near:
	tya
	ora <p_noise
	sta <p_noise
	lda f:BANK + ROWS_MORE,x
	tay
	pea .loword(^pool_free BOTH_BYTES)	; S is at a free entry: these two bytes are written over
	plb
	plb
	tsc
	sta <p_limit
	sec
	sbc a:0,y
	adc #4 - 1			; C = 1: these are places in the packet
	cmp <p_table
	bcs :+
	jmp end				; there is room, but it is theirs
:	iny
	iny
part:	lda a:0,y
	cmp #CLOUD_ENDS
	beq end
	clc
	adc <p_x
	cmp #SCREEN_W
	bcc seen_x
	cmp #JUST_SEEN
	bcc on
seen_x:	tax
	lda a:2,y
	clc
	adc <p_y
	cmp #SCREEN_H
	bcc seen_y
	cmp #JUST_SEEN
	bcc on
seen_y:	lda a:4,y
	pha
	sep #$20
	.a8
	lda a:2,y
	clc
	adc <p_y
	pha
	rep #$20
	.a16
	txa
	sep #$20
	.a8
	pha
	xba
	and #1
	ora a:6,y
	pha				; in the entry that comes next
	rep #$20
	.a16
	tsc
	inc a
	lsr a
	lsr a				; C = 1
	adc <draw_bits
	tax
	sep #$20
	.a8
	pla
	sta f:BITS,x
	rep #$20
	.a16
	tsx
	lda a:8,y
	eor <p_who
	sta f:INFO,x
on:	tya
	clc
	adc #10
	tay
	bra part
end:	tsc
	cmp <p_limit
	beq unseen
	adc #4				; C = 0
	clc
	adc <draw_at
	sec
	sbc <p_limit
	sta <draw_at
unseen:	pea .loword(^pool_things BOTH_BYTES)
	plb
	plb
	P_LIMIT
	lda <p_noise
	and #$FFE0
	tay
	lda <p_noise
	and #$001F
	sta <p_noise
	tsx
	cpx <p_limit
	bcs :+
	jmp .ident(.concat(side, "ends"))
:	jmp next
.endmacro

.segment "POOLREST"
.include "pool_rows.s"

; A place that is free: its picture is a row as those of smoke, with nothing to draw
.segment "POOLFLY"
pool_free:
	.addr nothing_even, 0
	.res FLY_LAST - 4
	.addr nothing_odd, 0

.segment "POOLREST"
; pool_room: A = the room's number. Changes A, X
pool_room:
	asl a
	asl a
	tax
	lda f:BANK + .loword(pool_rooms),x
	sta f:pool_rows_fly
	clc
	adc #ROW_SMOKE_UP * ROW
	sta f:pool_rows_up
	lda #ROW_SMOKE_UP * ROW - 1
	sta f:pool_rows_less
	lda f:BANK + .loword(pool_rooms) + 2,x
	sta f:pool_rows_rest
	rtl

; The thing at X + `at`: when it is smoke with the direction up, its picture moves by the word at 6,s. DB = the records' bank
FOUR		= 4
.macro MOVES_UP at
	.local @no, @yes
	lda a:Q + at + P_KIND,x
	and #$00FF
	cmp #K_SMOKE_UP_NEW
	bcc @no
	cmp #K_SMOKE_UP + 1
	bcc @yes
	cmp #K_SMOKE_UP_NEW + K_FRESH
	bne @no
@yes:
	lda a:Q + at + P_PIC,x
	clc
	adc 6,s
	sta a:Q + at + P_PIC,x
@no:
.endmacro
.assert K_SMOKE_UP = K_SMOKE_UP_NEW + 2, error, "MOVES_UP: nothing else between the two"

; pool_smoke_up: the pictures of smoke with the direction up. A missile's burst has its own, and they lie in the cells of its weapon, which come and go.
; A = 0: they are not there, so it looks like all smoke; else the number of their rows in pool_burst_rows (make_rows.py). What lives goes on with the
; same picture of the other rows. Any D and DB; changes A, X. 60 cycles when nothing is new, else up to 2,500 with 128 things.
pool_smoke_up:
	asl a
	tax
	beq @plain
	lda f:BANK + .loword(pool_burst_rows) - 2,x
	bne :+
@plain:
	lda f:pool_rows_fly
	clc
	adc #ROW_SMOKE_UP * ROW
:	cmp f:pool_rows_up
	bne :+
	rtl
:	pha
	clc
	sbc f:pool_rows_fly
	sta f:pool_rows_less
	pla
	pha
	sec
	sbc f:pool_rows_up
	tax				; so far they move
	pla
	sta f:pool_rows_up
	phx
	phy
	lda f:pool_begin
	pha
	phb
	lda f:pool_end
	bne :+
@none:	jmp @done
:	tax
	sec
	sbc 2,s
	beq @none			; there is none
	pea .loword(^pool_things BOTH_BYTES)
	plb
	plb
	; From the last one down: first so many that whole fours are left, then these. 14 cycles for what is no such smoke
	.repeat 4
	lsr a
	.endrepeat
	.assert POOL_RECORD = 16, error, "pool_smoke_up counts them"
	and #FOUR - 1
	bne :+
	jmp @fours
:	tay
@one:	txa
	sec
	sbc #POOL_RECORD
	tax
	MOVES_UP 0
	dey
	bne @one
	jmp @fours
@four:	txa
	sec
	sbc #FOUR * POOL_RECORD
	tax
	.repeat FOUR, k
	MOVES_UP k * POOL_RECORD
	.endrepeat
@fours:	txa
	cmp 2,s				; the first one
	beq @done
	jmp @four
@done:	plb
	pla
	ply
	pla
	rtl

; pool_draw: one sprite for each thing on the screen, from the lowest place on, as long as small_left and the table allow. It counts small_left down.
; In:      D = the drawing's page, any DB; draw_at = the end of the table so far.
; Out:     draw_at, small_left, and small_limit when much of the frame is used.
; Changes: A, X, Y, draw_stack and the drawing's words that have names of their own here (p_*). draw_large is put back.
pool_draw:
	lda f:pool_end
	beq @none
	lda f:small_left
	bne :+
@none:	rtl
:	.ifdef FRAME_CLOCK		; much of the frame is used: fewer of them, whatever the last frame said
	lda f:FRAME_CLOCK
	beq @enough
	cmp #3
	lda #POOL_LATE
	bcc :+
	lda #POOL_LATEST
:	pha
	lda f:small_left
	sec
	sbc 1,s
	bcc @as_it_is
	eor #$FFFF
	sec
	adc f:small_limit		; the same less in both: the next frame's limit begins with what this one shows
	sta f:small_limit
	lda 1,s
	sta f:small_left
@as_it_is:
	pla
@enough:
	.endif
	lda <draw_large
	pha
	phb
	tsc
	sta <draw_stack
	pea .loword(^pool_things BOTH_BYTES)
	plb
	plb
	P_TABLE
	P_LIMIT
	lda <CAMERA_X
	clc
	adc #LIFT_HALVES
	sta <p_cam_x
	lda <CAMERA_Y
	clc
	adc #LIFT_HALVES + 2 * (UP - POOL_UP)
	sta <p_cam_y
	lda <draw_half			; the half that goes first in this frame, for the lower half of the places in use: what lies behind the others
	and #TURN
	sta <p_who
	lda f:pool_end
	clc
	adc f:pool_begin
	ror a				; with the carry
	and #.loword(-2 * POOL_RECORD)	; the first place is a multiple of that
	sta <p_end
	lda a:.loword(pool_noise)
	asl a
	asl a
	clc
	adc a:.loword(pool_noise)
	adc #$3619
	sta a:.loword(pool_noise)
	xba
	and #NOISE_ROWS
	sta <p_noise
	lda f:pool_begin
	tay
	lda <draw_at
	tcs
	cmp <p_limit
	bcc :+
	jmp even
:	jmp full

	P_BESIDE even_smoke_x, even_smoke_y, odd, even_smoke_slow
even_smoke_full:
	jmp even_ends
even_not_plain:
	jmp (0,x)
; even_fly, odd_fly: smoke at an even or an odd place, whose way is worked out from its age (P_SMOKE). In: X = its row
even_fly:
	lda f:BANK + 2,x
	beq even_not_plain
	pha
	P_SMOKE 0, even_smoke_x, even_smoke_y, even_smoke_full
	jmp odd
	P_BESIDE even_x, even_y, odd, even_slow
; Two places in a row
even:	sec
	P_PLAIN 0, even_fly, even_special, even_x, even_y, even_full
odd:	P_PLAIN POOL_RECORD, odd_fly, odd_special, odd_x, odd_y, odd_full
pair:	tya
	adc #2 * POOL_RECORD - 1
	tay
	cpy <p_end
	bcc even
	jmp half_done
nothing_even	= odd
nothing_odd	= pair
even_special:
	jmp (0,x)
odd_special:
	jmp (ROWS_LAST,x)
	P_BESIDE odd_x, odd_y, pair, odd_slow
even_full:
	jmp even_ends
odd_full:
	jmp odd_ends
odd_not_plain:
	jmp (FLY_LAST,x)
odd_fly:
	lda f:BANK + 2,x
	beq odd_not_plain
	pha
	P_SMOKE POOL_RECORD, odd_smoke_x, odd_smoke_y, odd_smoke_full
	jmp pair
	P_BESIDE odd_smoke_x, odd_smoke_y, pair, odd_smoke_slow
; Behind the lower half of the places comes the upper one, whose things are in front: they are in the other half of their class
half_done:
	lda f:pool_end
	cmp <p_end
	beq @last
	sta <p_end
	lda <p_who
	eor #TURN
	sta <p_who
	cpy <p_end
	bcs @last
	jmp even
@last:	jmp finish
odd_smoke_full:

; No more, behind the thing at an even place or behind the one after it. A thing that finds no place in the table is not missed (draw_lost): sharing out the
; places in the next frame would give it none
odd_ends:
even_ends:
full:
finish:	tsc
	tax
	eor #$FFFF
	sec
	adc <draw_at			; 4 bytes for each that was drawn
	lsr a
	lsr a
	eor #$FFFF
	sec
	adc f:small_left
	sta f:small_left
	stx <draw_at
	lda <draw_stack
	tcs
	plb
	pla
	sta <draw_large
	rtl

; What a row without a tile names (make_rows.py): each once for the even places and once for the others
.macro HANDLER side, off, next, name, how, size
	.local out_x, out_y, enough
.ident(.concat(side, name)):
	.if how = SMOKES
	lda f:BANK + FLY_MORE + 2,x
	pha
	P_SMOKE off, out_x, out_y, enough, size
	.else
	P_OTHER off, (how = FLICKERS), out_x, out_y, enough, size
	.endif
	jmp next
enough:	jmp .ident(.concat(side, "ends"))
	.if how = SMOKES
	P_BESIDE out_x, out_y, next, .ident(.concat(side, "smoke_slow"))
	.else
	P_BESIDE out_x, out_y, next, .ident(.concat(side, "slow"))
	.endif
.endmacro
.macro BOTH name, how, size
	HANDLER "even_", 0, odd, name, how, size
	HANDLER "odd_", POOL_RECORD, pair, name, how, size
.endmacro
STEADY		= 0
FLICKERS	= 1
SMOKES		= 2
	BOTH "other_8", STEADY, 0
	BOTH "other_16", STEADY, 2
	BOTH "flicker", FLICKERS
	BOTH "flicker_8", FLICKERS, 0
	BOTH "flicker_16", FLICKERS, 2
	BOTH "smoke_8", SMOKES, 0
	BOTH "smoke_16", SMOKES, 2
	BOTH "other", STEADY		; only behind P_NEAR, as smoke_same: without it the row has its corner and its tile
even_smoke_same	= even_smoke_16		; no room with small sprites has smoke that comes and goes (make_rows.py)
odd_smoke_same	= odd_smoke_16

; A picture with the tiles of a sprite that is only loaded while something near the screen needs it. The pool's things are no objects that `needs`
; (src/sprites/slots.s) could find, so each asks for its sprite here, and nothing is drawn while other tiles lie in that place. Keeps C
.macro P_NEAR side, name, more, behind, next
	.local there
.ident(.concat(side, name)):
	lda f:BANK + 3 * more,x
	tsb a:.loword(sprites_next)
	and a:.loword(sprites_ready)
	bne there
	jmp next
there:	jmp (4 * more + behind,x)
.endmacro
	P_NEAR "even_", "near", ROWS_MORE, 0, odd
	P_NEAR "odd_", "near", ROWS_MORE, 2, pair
	P_NEAR "even_", "near_smoke", FLY_MORE, 0, odd
	P_NEAR "odd_", "near_smoke", FLY_MORE, 2, pair

.macro SLOW side, off, next
	.local beside, enough, there
.ident(.concat(side, "slow")):
	P_SLOW off, 0, beside, enough
there:	jmp next
beside:	sec
	jmp next
enough:	jmp .ident(.concat(side, "ends"))
.endmacro
.macro SMOKE_SLOW side, off, next
	.local beside, enough, there
.ident(.concat(side, "smoke_slow")):
	P_SLOW off, 1, beside, enough
there:	jmp next
beside:	sec
	jmp next
enough:	jmp .ident(.concat(side, "ends"))
.endmacro
	SLOW "even_", 0, odd
	SLOW "odd_", POOL_RECORD, pair
	SMOKE_SLOW "even_", 0, odd
	SMOKE_SLOW "odd_", POOL_RECORD, pair
even_cloud:
	P_CLOUD "even_", 0, odd
odd_cloud:
	P_CLOUD "odd_", POOL_RECORD, pair
.assert UNIT_SHIFT = 9, error, "The pool's places are in 1/512 pixel"
.assert ^sprites_next = ^pool_things && ^sprites_ready = ^pool_things, lderror, "P_NEAR reads and writes both with the pool's data bank"
