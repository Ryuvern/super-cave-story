; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 188
; NAME fuzz
; BANK 3
; BETWEEN x=fuzz_rest_x y=fuzz_rest_y states=10
; Small fuzz (type 188), in the Labyrinth: five of them circle around their core (187); when that is gone each flies after Quote. The core says the
; place on the circle as the direction. The original's 0x44D070.
; States: 0 takes its place on the circle, 1 circles, 10 flies after Quote. e_fuzz_angle = its own place on the circle, to which the core's is
; added.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_swing.inc"
.include "shared_between.inc"
.include "shared_long.inc"
.include "shared_moves.inc"
.include "shared_fuzz.inc"
OWN_FIELDS
OWN "fuzz_angle", 2			; the same place in 187 and 188
OWN "fuzz_rest_x", 2
OWN "fuzz_rest_y", 2
FUZZ_PULL	= POS($20)
FUZZ_FASTEST_X	= POS($800)
FUZZ_FASTEST_Y	= POS($200)
FUZZ_LEAVES	= $200			; by chance up to so fast, across and down

; e_x or e_y = the core's and A, a signed number. The flags are A's
.macro FUZZ_AT own, cores
	.local @back, @store
	bmi @back
	clc
	adc f:RECORDS + cores,x
	sta own
	lda f:RECORDS + cores + 2,x
	adc #0
	bra @store
@back:	clc
	adc f:RECORDS + cores,x
	sta own
	lda f:RECORDS + cores + 2,x
	adc #$FFFF
@store:	sta own + 2
.endmacro
	.if HALF = 0
	.export fuzz_across : far, fuzz_down : far
	.include "shared_fuzz_circle.inc"
	.else
	.import fuzz_across : far, fuzz_down : far
	.endif

; State 10: it swings around Quote, across and down
fuzz_flies:
	SWING e_x, e_xspeed, p_x, FUZZ_PULL, FUZZ_FASTEST_X, ON
	SWING e_y, e_yspeed, p_y, FUZZ_PULL, FUZZ_FASTEST_Y, ON
	jmp fuzz_looks
; State 0
fuzz_first:
	inc e_state
	lda e_dir			; the original's 0 and 2 are 1 and 0 here
	bne :+
	lda #2
	bra @is
:	cmp #DIR_LEFT
	bne @is
	lda #0
@is:	sta e_fuzz_angle
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp fuzz_asks
fuzz_other:				; state 0 or 10
	inc a
	beq fuzz_first
	jmp fuzz_flies
; Its core is gone: from its place it flies off to any side
fuzz_alone:
	lda #10
	sta e_state
	jsr fuzz_chance
	sta e_xspeed
	jsr fuzz_chance
	sta e_yspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp fuzz_looks

	ROUTINE fuzz
	.if STEPS <> 50
	lda step50
	bne @counts
	lda e_state			; on the circle it is where the core and its angle say, in each frame
	dec a
	bne @counts
	ldx e_parent
	lda f:RECORDS + r_type,x
	cmp #FUZZ_CORE
	jeq fuzz_circles
	NEXT_OBJECT			; it leaves in the next step
@counts:
	.endif
	BETWEEN_BEGINS e_fuzz_rest_x, e_fuzz_rest_y
	lda e_state
	dec a
	jne fuzz_other
; State 1: is the core still there?
fuzz_asks:
	ldx e_parent
	lda f:RECORDS + r_type,x
	cmp #FUZZ_CORE			; when it is gone its record is somebody else's, or nobody's
	jne fuzz_alone
fuzz_circles:
	lda f:RECORDS + r_fuzz_angle,x
	sep #$20
	.a8
	clc
	adc e_fuzz_angle
	rep #$20
	.a16
	asl a
	tax
	lda f:fuzz_down,x
	tay
	lda f:fuzz_across,x
	ldx e_parent
	cmp #0
	FUZZ_AT e_x, r_x
	tya				; and its flags
	FUZZ_AT e_y, r_y
	.if STEPS <> 50
	lda step50
	bne fuzz_looks
	NEXT_OBJECT
	.endif
fuzz_looks:
	FACE_QUOTE DIR_RIGHT
	lda e_animtimer
	inc a
	cmp #FUZZ_PICTURE
	jcs @turns
	sta e_animtimer
@end:	.if STEPS <> 50
	lda e_state
	dec a
	bne :+
	NEXT_OBJECT			; no way of its own
:	.endif
	BETWEEN_ENDS e_fuzz_rest_x, e_fuzz_rest_y
@turns:	stz e_animtimer
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_CHANGED
	jmp @end
; fuzz_chance: A = one of its two speeds as it leaves the circle, by chance from -FUZZ_LEAVES to FUZZ_LEAVES. Changes X, Y, t_1 to t_3
fuzz_chance:
	ldx #.loword(-FUZZ_LEAVES)
	ldy #FUZZ_LEAVES
	jsr random_between
	rts
