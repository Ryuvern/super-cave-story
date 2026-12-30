; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 123
; NAME curly_boss_shot
; BANK 4
; SPRITES 493
; A shot of Curly in the fight (type 123, made by 118): it flies through him and ends at a wall. The original's 0x43FC70.
; Its picture is the direction in the original's order: left, up, right, down.
.include "shared_far.inc"
.include "shared_moves.inc"
CURLYS_SHOT	= SPEED($1000)
CURLYS_SPREAD	= 128

	ROUTINE curly_boss_shot
	lda e_state
	FAR_BEQ @first
	lda e_dir			; only the wall in front of it counts
	beq @right
	dec a
	bne @upright
	bit e_touch
	bvs @hits
@flies:	MOVE_X
	MOVE_Y
	NEXT_OBJECT
@right:	lda e_touch
	lsr a				; TOUCH_RIGHT
	bcc @flies
	bra @hits
@upright:
	dec a
	bne @down
	lda e_touch
	and #TOUCH_UP
	beq @flies
	bra @hits
@down:	dec a
	bne @flies			; no direction of its own
	bit e_touch
	bpl @flies
@hits:	MOVE_X				; it ends where it would be behind this step
	MOVE_Y
	NEW_HERE
	EFFECT EFFECT_STOP, 2
	SOUND SOUND_WALL
	OBJECT_ENDS

@first:	inc e_state			; it does not move in this step
	NEW_HERE
	EFFECT EFFECT_END
	SOUND SOUND_SHOT
	lda e_dir
	cmp #4
	bcs @stands			; no direction of its own: no speed
	cmp #DIR_DOWN
	beq :+				; 3 stays 3
	dec a				; right, left, up -> 2, 0, 1
	bpl :+
	lda #2
:	sta e_frame
	PICTURE_CHANGED
	lda #2 * CURLYS_SPREAD + 1	; random(-128, 128)
	jsr random_below
	sec
	sbc #CURLYS_SPREAD
	SPEED_IS_A
	tax
	ldy #CURLYS_SHOT
	lda e_dir
	beq @across
	dec a
	bne @high
	ldy #.loword(-CURLYS_SHOT)
@across:
	sty e_xspeed
	stx e_yspeed
	bra @away
@high:	dec a
	bne :+
	ldy #.loword(-CURLYS_SHOT)
:	stx e_xspeed
	sty e_yspeed
@away:	HOLD_BY_SPEED
@stands:
	NEXT_OBJECT
