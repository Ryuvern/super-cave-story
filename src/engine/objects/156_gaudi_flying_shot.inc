; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 156
; NAME gaudi_flying_shot
; BANK 4
; What the flying gaudi (155) spits (type 156): it flies until it touches something, for 300 steps at most. The original's 0x446B60.
; e_timer2 = steps that it has lived. Its maker gives it its speed.
.include "shared_far.inc"
SPIT_LIFE	= TIME(300)

	ROUTINE gaudi_flying_shot
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP | TOUCH_FLOOR
	FAR_BNE @hits
	unless_tick @moves
	lda e_timer2
	beq @first
@lives:	inc a
	cmp #SPIT_LIFE + 1
	FAR_BPL @old
	sta e_timer2
	lda e_frame			; three pictures, another in each step
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
@moves:	MOVE_X
	MOVE_Y
	NEXT_OBJECT
@first:	HOLD_BY_SPEED			; it has its speed for good
	lda #0
	jmp @lives
@old:	MOVE_X				; it ends where it would be behind this step
	MOVE_Y
@hits:	NEW_HERE
	EFFECT EFFECT_STOP
	OBJECT_ENDS
