; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 198
; NAME ironhead_shot
; BANK 5
; BETWEEN x=shot_rest_x y=shot_rest_y
; The Ironhead's shot (type 198, room 31): it drifts for 20 steps, stands, and flies off to the right, faster and faster, for 100 steps. The
; original's 0x44E260. States: 0 it drifts, 1 it flies. e_timer = steps that it has drifted, e_timer2 = steps in this state.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
OWN_FIELDS
OWN "shot_rest_x", 2
OWN "shot_rest_y", 2
SHOT_DRIFTS	= TIME(20)
SHOT_FLIES	= TIME(100)
SHOT_PULL	= POS($20)

	ROUTINE ironhead_shot
	FLIES_BEGINS e_shot_rest_x, e_shot_rest_y
	lda e_state
	dec a
	bne @other
	lda e_xspeed
	clc
	adc #SHOT_PULL
	sta e_xspeed
@counts:
	lda e_frame			; three pictures, another in each step
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
	inc e_timer2
	lda e_timer2
	and #3
	dec a
	beq @sounds
@moves:	MOVE_X
	lda e_yspeed
	bne @down
	jmp @end
@other:	jmp @drifts
@down:	MOVE_BY_A e_y
	jmp @end
; A sound with every fourth step
@sounds:
	SOUND SOUND_FLYING_SHOT
	lda e_timer2			; its last step has this sound, too
	cmp #SHOT_FLIES + 1
	bcs :+
	jmp @moves
:	OBJECT_ENDS			; its last way is never seen

@drifts:
	inc a
	bne @on				; no state of its own
	lda e_timer
	beq @first
@waits:	inc a
	sta e_timer
	cmp #SHOT_DRIFTS + 1
	bcc @on
	inc e_state
	stz e_xspeed
	stz e_yspeed
	stz e_timer2
	HOLD HOLD_ACROSS
@on:	jmp @counts
@first:	HOLD_BY_SPEED
	lda #0
	bra @waits
@end:	FLIES_ENDS e_shot_rest_x, e_shot_rest_y, FREE
