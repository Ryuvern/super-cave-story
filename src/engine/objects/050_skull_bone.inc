; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 50
; NAME skull_bone
; BANK 2
; BETWEEN x=bone_rest_x y=bone_rest_y
; Bone (type 50) that a carried skull (49) throws, in the Sand Zone: it flies straight on until it hits a wall, then it falls. What it hits in
; flight counts, and each landing, and it ends on the floor as soon as that makes two. The original's 0x42FEC0.
; States: 0 (and 1) flies, 2 falls. e_timer2 = hits.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_moves.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "bone_rest_x", 2
OWN "bone_rest_y", 2
	OWN	"bone_begun", 2
BONE_FALL	= POS($40)
BONE_FASTEST	= POS($5FF)
BONE_BACK	= POS($200)		; so fast it comes back from a wall
BONE_TURNS	= TIME(1)

	ROUTINE skull_bone
	FLIES_BEGINS e_bone_rest_x, e_bone_rest_y
	lda e_bone_begun
	beq @first_far
	lda e_state
	lsr a
	bne @falls
@flies:	MOVE_X
	MOVE_Y
	lda e_touch
	bne @hits_far
@turns:
	lda e_animtimer			; it turns the way it was thrown
	inc a
	cmp #BONE_TURNS + 1
	bcc @same
	stz e_animtimer
	lda e_dir
	beq @back
	lda e_frame
	inc a
	bra :+
@back:	lda e_frame
	dec a
:	and #3
	sta e_frame
	PICTURE_IS_A
@end:	jmp @finish
@same:	sta e_animtimer
	jmp @finish

@hits_far:
	jmp @hits
@first_far:
	jmp @first
@falls:	lda e_yspeed
	clc
	adc #BONE_FALL
	sta e_yspeed
	MOVE_BY_A e_y
	MOVE_X
	bit e_touch
	bpl @limit
	lda e_timer2
	inc a
	sta e_timer2
	cmp #2
	bcs @ends
@limit:	lda e_yspeed			; behind the movement, as in the original
	bmi :+
	cmp #BONE_FASTEST + 1
	bcc :+
	lda #BONE_FASTEST
	sta e_yspeed
:	jmp @turns
@ends:	NEW_HERE
	EFFECT EFFECT_STOP
	OBJECT_ENDS

; Its first step. Its maker has given it speed and direction
@first:	inc e_bone_begun
	HOLD_BY_SPEED
	lda e_state
	bne @not_from_a_throw
	lda e_dir
	bne @on_its_way
	lda #2				; to the right it falls from the next step on
	sta e_state
	HOLD_ON HOLD_DOWN
@on_its_way:
	jmp @flies
@not_from_a_throw:
	lsr a
	beq @on_its_way
	jmp @falls

@hits:	bit e_touch			; the original asks for all four sides, one after the other
	bvc :+
	lda #BONE_BACK
	sta e_xspeed
	jsr @hit
:	lda e_touch
	lsr a				; TOUCH_RIGHT
	bcc :+
	lda #.loword(-BONE_BACK)
	sta e_xspeed
	jsr @hit
:	lda e_touch
	and #TOUCH_UP
	beq :+
	lda #POS($200)
	sta e_yspeed
	jsr @hit
:	bit e_touch
	bpl :+
	lda #.loword(-POS($200))
	sta e_yspeed
	jsr @hit
:	jmp @turns
; It hit something: it falls from now on, and one hit more counts. Changes A, X
@hit:	lda #2
	sta e_state
	inc e_timer2
	HOLD_ON HOLD_ACROSS | HOLD_DOWN
	rts
@finish:	FLIES_ENDS e_bone_rest_x, e_bone_rest_y
