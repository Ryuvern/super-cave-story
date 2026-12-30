; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 69 81
; NAME pignon
; BANK 2
; BETWEEN x=pignon_rest_x y=pignon_rest_y
; Pignon and Giant Pignon of the Graveyard (types 69, 81): they stand and blink, walk a little, and hop when they are hit; the giant one hops at
; Quote. The original's two routines (0x4355F0 and 0x4370F0) differ in that alone, so the type is asked there and nowhere else.
; States: 0 new, 1 stands, 2 its eyes are shut, 3 begins to walk, 4 walks, 5 hops.
; e_timer = steps with the eyes shut, or steps left to walk. Standing they draw three random numbers in each step: that is the usual way.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_moves.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "pignon_rest_x", 2
OWN "pignon_rest_y", 2

PIGNON_FALL	= POS($40)
PIGNON_FASTEST	= POS($5FF)
PIGNON_WALKS	= POS($100)
PIGNON_HOPS	= POS($200)
PIGNON_SHUT	= TIME(8)
PIGNON_WAY	= TIME(50)
PIGNON_PICTURE	= TIME(2)

; The generator's next number, as random.s has it, written out for three in a row. In: A = `low`, the lower word of the last number, `high` = its upper
; one, FACTOR_1 = $43FD. Out: A = the lower word, `next` = the upper one, of which the original takes 15 bits. Changes X, Y, w_1
.macro PIGNON_DRAWS low, high, next
	sta FACTOR_2			; 214013 = 3 * 65536 + $43FD
	asl a
	sta w_1
	lda high
	adc #0				; the multiplier takes the lower half as signed
	tay
	lda PRODUCT
	ldx PRODUCT + 2
	sty FACTOR_2
	clc
	adc #.loword(2531011)
	tay
	txa
	adc #.hiword(2531011)
	clc
	adc PRODUCT
	clc
	adc w_1
	clc
	adc low
	sta next
	tya
.endmacro
; The carry is clear when random(0, number - 1) = 1. A = such an upper word, FACTOR_1 = the number's inverse in 16 bits. A - 1 is a multiple of an odd
; number when it, times that inverse, is small: that needs no division
.macro PIGNON_IS_1 number
	dec a
	sta FACTOR_2
	nop
	lda PRODUCT
	asl a				; away with the word's highest bit
	cmp #2 * (32766 / number + 1)
.endmacro
PIGNON_SHUTS	= 101			; each happens when a random number below this is 1
PIGNON_MOVES	= 151
PIGNON_INVERSE_S = 45421
PIGNON_INVERSE_M = 32551
.assert (PIGNON_SHUTS * PIGNON_INVERSE_S) & $FFFF = 1 .and (PIGNON_MOVES * PIGNON_INVERSE_M) & $FFFF = 1, error, "the inverses"

	ROUTINE pignon
	FLIES_BEGINS e_pignon_rest_x, e_pignon_rest_y
	lda e_state
	dec a
	beq @stands
	jmp @busy
@stands:
	lda #$43FD
	sta FACTOR_1
	lda seed
	PIGNON_DRAWS seed, seed + 2, o_1
	sta o_2
	PIGNON_DRAWS o_2, o_1, o_3
	sta o_4
	PIGNON_DRAWS o_4, o_3, seed + 2
	sta seed
	lda #PIGNON_INVERSE_S
	sta FACTOR_1
	lda o_1
	PIGNON_IS_1 PIGNON_SHUTS
	bcs :+
	lda o_2				; then the original draws no more
	sta seed
	lda o_1
	sta seed + 2
	jmp @shuts
:	lda #PIGNON_INVERSE_M
	sta FACTOR_1
	lda o_3
	PIGNON_IS_1 PIGNON_MOVES
	bcs @turned
	ldy #DIR_LEFT			; it turns round
	lda e_dir
	cmp #DIR_LEFT
	bne :+
	ldy #DIR_RIGHT
:	sty e_dir
	PICTURE_CHANGED
@turned:
	lda seed + 2
	PIGNON_IS_1 PIGNON_MOVES
	bcc @to_sets_out
@drawn:	lda e_shaking
	bne @hop
	IF_RESTS @moves
	jmp @finish
@hop:	jmp @hops
@to_sets_out:
	jmp @sets_out
@moves:	lda e_xspeed
	beq @falls
	MOVE_BY_N e_x
@falls:	FALL_HOLDS PIGNON_FALL, PIGNON_FASTEST
	jmp @finish
@shuts:	lda #2
	sta e_state
	stz e_timer
	lda #1
	bra @blinks
@sets_out:
	lda #3
	sta e_state
	lda #PIGNON_WAY
	sta e_timer
	stz e_frame
	PICTURE_CHANGED
	jmp @moves
@shut:
	inc e_timer
	lda e_timer
	cmp #PIGNON_SHUT + 1
	bcc @blinked
	lda #1
	sta e_state
	lda #0
@blinks:
	sta e_frame
	PICTURE_CHANGED
@blinked:
	lda e_shaking
	bne @to_hops
	jmp @moves
@to_hops:
	jmp @hops

; Every state but 1. A = e_state - 1, and 1 less from the first question on: 0 = eyes shut, 1 sets out, 2 walks, 3 hops
@busy:	bmi @first
	dec a
	beq @shut
	cmp #2
	beq @walks
	bcc @begins
	cmp #3
	bne @on				; no state of its own
	bit e_touch			; thrown up by a hit
	bpl @on
	stz e_state
@on:	jmp @moves
@first:	lda #1
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	stz e_animtimer
	stz e_xspeed
	ldx #HOLD_DOWN | CHAIN_CLOSER
	bit e_touch
	bpl :+
	ldx #0
:	txa
	ldx e_behind
	sta w_1
	lda f:RECORDS + r_draw,x
	and #CHAIN_HANDLE
	ora w_1
	sta f:RECORDS + r_draw,x
	jmp @stands

@begins:
	lda #4
	sta e_state
	lda #2
	sta e_frame
	PICTURE_CHANGED
	stz e_animtimer
	HOLD_ON HOLD_ACROSS
@walks:
	dec e_timer
	bne :+
	stz e_state
:	lda e_animtimer
	inc a
	cmp #PIGNON_PICTURE + 1
	bcc @same
	lda e_frame			; 2, 4, 3
	dec a
	cmp #2
	bcs :+
	lda #4
:	sta e_frame
	PICTURE_IS_A
	lda #0
@same:	sta e_animtimer
@looks:	lda e_touch
	bit #TOUCH_LEFT | TOUCH_RIGHT
	bne @wall
@goes:	lda e_dir
	dec a
	bne :+
	lda #.loword(-PIGNON_WALKS)
	bra @pace_known
:	lda #PIGNON_WALKS
@pace_known:
	sta e_xspeed
	ldx e_shaking
	bne @hit
	MOVE_BY_A e_x
	jmp @falls
; It turns round at a wall
@wall:	bit #TOUCH_RIGHT		; both: the right one counts
	beq :+
	lda #DIR_LEFT
	bra @way_back_known
:	lda #DIR_RIGHT
@way_back_known:
	cmp e_dir
	beq @goes
	sta e_dir
	PICTURE_CHANGED
	bra @goes
@hit:	lda e_state			; not in the step that ends its walk
	bne @hops
	jmp @moves

; It was hit: it hops, and the giant one towards Quote
@hops:	lda #5
	sta e_state
	inc a
	sta e_frame
	PICTURE_CHANGED
	lda #.loword(-PIGNON_HOPS)
	sta e_yspeed
	HOLD_ON HOLD_DOWN
	lda e_type
	cmp #TYPE_PIGNON_GIANT
	beq :+
	jmp @moves
:	HOLD_ON HOLD_ACROSS
	lda e_x
	cmp p_x
	lda e_x + 2
	sbc p_x + 2
	bmi :+
	lda #.loword(-PIGNON_WALKS)
	bra @hop_speed_known
:	lda #PIGNON_WALKS
@hop_speed_known:
	sta e_xspeed
	jmp @moves
@finish:	FLIES_ENDS e_pignon_rest_x, e_pignon_rest_y
