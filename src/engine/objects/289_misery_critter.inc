; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 289
; NAME misery_critter
; BANK 4
; BETWEEN x=mcritter_rest_x y=mcritter_rest_y
; Misery's critter (type 289): she (283) lets them out in the fight beside the Undead Core. Seen from its 17th step on, it hops four times towards Quote
; and with the fifth hop through the floor and out of the room. The original's 0x4610D0. States: 0 new, 1 it is not there yet, 10 in the air, 11 on the
; floor, 12 its last hop.
; e_timer = steps until it is there, then those on the floor; e_timer2 = its hops.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
OWN_FIELDS
OWN "mcritter_rest_x", 2
OWN "mcritter_rest_y", 2
OWN "mcritter_leaves", 2		; not 0: no walls count for it any more, as BIT_NO_WALLS says in the original
CRITTER_COMES	= TIME(16)
CRITTER_SITS	= TIME(10)
CRITTER_HOPS	= 4
CRITTER_PULL	= POS($40)
CRITTER_FASTEST	= POS($5FF)
	.include "shared_moves.inc"

	ROUTINE misery_critter
	FLIES_BEGINS e_mcritter_rest_x, e_mcritter_rest_y
	lda e_state
	cmp #10
	jne @other
	lda e_touch
	bmi @lands
@flies:	lda e_yspeed
	clc
	adc #CRITTER_PULL
	cmp #CRITTER_FASTEST + 1
	bpl @fastest
@falls:	sta e_yspeed
	MOVE_BY_A e_y
@across:
	lda e_xspeed
	beq @end
	MOVE_BY_A e_x
@end:	jmp @finish
@fastest:
	lda #CRITTER_FASTEST
	bra @falls

; State 10, and it touches the floor: it sits, and looks at Quote
@lands:	lda #11
	sta e_state
	stz e_timer
	stz e_xspeed
	stz e_frame
	FACE_PLAYER
	PICTURE_CHANGED
	HOLD 0
@pull:	FALL_HOLDS CRITTER_PULL, CRITTER_FASTEST
	jmp @finish

; Not state 10. 11: it sits for 10 steps, then it hops towards the side it looks to
@other:	jcc @new
	cmp #11
	jne @leaves
	lda e_timer
	inc a
	sta e_timer
	cmp #CRITTER_SITS + 1
	jcc @pull
@hops:	ldx #10
	lda e_timer2
	inc a
	sta e_timer2
	cmp #CRITTER_HOPS + 1
	bcc :+
	ldx #12
:	stx e_state
	lda #2
	sta e_frame
	PICTURE_IS_A
	SOUND SOUND_ENEMY_JUMPS
	lda #.loword(-POS($600))
	sta e_yspeed
	ldx #POS($200)
	lda e_dir
	beq :+
	ldx #.loword(-POS($200))
:	stx e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	FALL_HOLDS CRITTER_PULL, CRITTER_FASTEST
	jmp @across

; State 12: no wall stops it any more, until it is below the room
@leaves:
	.if STEPS <> 50
	lda #1
	sta e_mcritter_leaves
	.endif
	lda e_bits
	bit #BIT_NO_WALLS
	bne :+
	ora #BIT_NO_WALLS
	sta e_bits
	VOID_BOX
:	lda e_y + 1
	bmi @still_in			; above the room
	cmp map_bottom
	beq @edge
	bcs @gone
@still_in:
	jmp @flies
@edge:	lda e_y
	and #$00FF
	beq @still_in
@gone:	OBJECT_VANISHES

; State 0 and 1: it is hidden, and harms nobody
@new:	dec a
	beq @waits
	lda #1
	sta e_state
	inc a
	sta e_frame
	FACE_PLAYER
	PICTURE_CHANGED
	HIDE
@waits:
	lda e_timer
	inc a
	sta e_timer
	cmp #CRITTER_COMES + 1
	bcs @comes
@stays:	jmp @finish
; It is there now: it can be hit, it hurts, and it falls
@comes:	lda #10
	sta e_state
	lda #2
	sta e_damage
	BITS_ON BIT_SHOOTABLE
	SHOW
	HOLD HOLD_DOWN
	jmp @flies
@finish:
	.if STEPS <> 50
	lda e_mcritter_leaves
	bne @shown
	.endif
	FLIES_ENDS e_mcritter_rest_x, e_mcritter_rest_y, , @shown
