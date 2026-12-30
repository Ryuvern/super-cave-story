; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 178
; NAME core_shot
; BANK 4
; What the small cores of the Core shoot (type 178): it flies straight on through everything, three pictures of two steps, and ends in a puff
; after 150 steps. The original's 0x44AEE0. e_timer2 = steps it has lived. No wall ever stops it: the engine tells none to an object with bit 8.
CORE_SHOT_LIFE	= TIME(150)
CORE_SHOT_WAITS	= TIME(1)

	ROUTINE core_shot
	unless_tick @moves
	lda e_timer2
	beq @new
@lives:	inc a
	cmp #CORE_SHOT_LIFE + 1
	bcs @old
	sta e_timer2
	lda e_animtimer
	inc a
	cmp #CORE_SHOT_WAITS + 1
	bcs @picture
	sta e_animtimer
@moves:	MOVE_X
	MOVE_Y
	NEXT_OBJECT
@old:	jmp @ends
@new:	jmp @first
@picture:
	stz e_animtimer
	lda e_frame
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
	bra @moves

@first:	HOLD_BY_SPEED			; it has its speed for good
	lda e_timer2
	jmp @lives
@ends:	MOVE_X				; it ends where it would be behind this step
	MOVE_Y
	NEW_HERE
	EFFECT EFFECT_STOP
	OBJECT_VANISHES
