; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 179
; NAME core_ghost
; BANK 4
; What the Core sends out while it is open (type 179): it flies left, faster and faster, through everything, three pictures of two steps, and
; ends in a puff after 300 steps. The original's 0x44B080. e_timer2 = steps it has lived. Its yspeed is always 0.
CORE_GHOST_PULL	= ACCEL($20)
CORE_GHOST_FASTEST = SPEED($400)
CORE_GHOST_LIFE	= TIME(300)
CORE_GHOST_WAITS = TIME(1)

	ROUTINE core_ghost
	lda e_xspeed
	cmp #.loword(-CORE_GHOST_FASTEST)
	bne @faster
@moves:	clc				; always to the left
	adc e_x
	sta e_x
	bcs :+
	dec e_x + 2
:	unless_tick @end
	lda e_timer2
	beq @first
@lives:	inc a
	cmp #CORE_GHOST_LIFE + 1
	bcs @ends
	sta e_timer2
	lda e_animtimer
	inc a
	cmp #CORE_GHOST_WAITS + 1
	bcs @picture
	sta e_animtimer
@end:	NEXT_OBJECT
@picture:
	stz e_animtimer
	lda e_frame
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
	NEXT_OBJECT

@faster:
	sec
	sbc #CORE_GHOST_PULL
	cmp #.loword(-CORE_GHOST_FASTEST)
	bpl :+
	lda #.loword(-CORE_GHOST_FASTEST)
:	sta e_xspeed
	bra @moves
@first:	HOLD HOLD_ACROSS
	lda #0
	bra @lives
@ends:	NEW_HERE			; where it is behind this step
	EFFECT EFFECT_STOP
	OBJECT_VANISHES
