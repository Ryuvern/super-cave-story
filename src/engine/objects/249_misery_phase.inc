; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 249
; NAME misery_phase
; BANK 5
; One half of Misery's picture, every other row of it (type 249): it slides 2 pixels a step to its side while she leaves or appears (247), and is
; gone in its ninth step. e_timer = steps. The original's 0x4570B0.
; It has no states: e_timer = 0 says that it is new.
PHASE_LIFE	= TIME(8)
PHASE_SPEED	= SPEED($400)

	ROUTINE misery_phase
	unless_tick @slides
	lda e_timer
	beq @first
	inc a
	cmp #PHASE_LIFE + 1
	bcs @gone
	sta e_timer
@slides:
	lda e_dir
	cmp #DIR_LEFT
	beq @left
	lda e_x
	clc
	adc #PHASE_SPEED
	sta e_x
	bcc @end
	inc e_x + 2
@end:	NEXT_OBJECT
@left:	lda e_x
	sec
	sbc #PHASE_SPEED
	sta e_x
	bcs @end
	dec e_x + 2
	NEXT_OBJECT
@first:	inc e_timer
	HOLD HOLD_ACROSS
	bra @slides
@gone:	OBJECT_ENDS
