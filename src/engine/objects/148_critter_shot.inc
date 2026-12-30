; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 148
; NAME critter_shot
; BANK 1
; What the purple critter (147) shoots (type 148): it flies on until it touches something, for 300 steps at most, and ends in a puff. The original's
; 0x445050. e_timer2 = steps it has lived. Its maker gives it its speed.
.include "shared_long.inc"
CRITTER_SHOT_LIVES = TIME(300)

	ROUTINE critter_shot
	lda e_touch
	bne @touches
@flies:
	unless_tick @moves
	lda e_timer2
	beq @first
@lives:	inc a
	cmp #CRITTER_SHOT_LIVES + 1
	jcs @ends
	sta e_timer2
	lda e_frame			; the other picture in each step
	eor #1
	sta e_frame
	PICTURE_IS_A
@moves:	MOVE_X
	MOVE_Y
	NEXT_OBJECT

@touches:
	and #TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP | TOUCH_FLOOR
	jeq @flies			; only water
	bra @hits
@first:	HOLD_BY_SPEED			; it has its speed for good
	lda #0
	jmp @lives
@hits:	NEW_HERE
	EFFECT EFFECT_STOP
	unless_tick @gone
	lda e_timer2
	cmp #CRITTER_SHOT_LIVES
	bcc @gone
@ends:	MOVE_X				; its time is over: it ends where it would be behind this step
	MOVE_Y
	NEW_HERE
	EFFECT EFFECT_STOP
@gone:	OBJECT_ENDS
