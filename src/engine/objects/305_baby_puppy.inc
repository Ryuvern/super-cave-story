; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 305
; NAME baby_puppy
; BANK 3
; A puppy in Jenka's house in the ending (type 305; three in room 75): its two pictures take turns, each puppy at another moment. The original's 0x462E00.
; States: 0 new, 1 it plays.
BABY_PUPPY_TURN	= TIME(6)

	ROUTINE baby_puppy
	lda e_state
	beq @first
@waits:	unless_tick @end
	lda e_animtimer
	inc a
	cmp #BABY_PUPPY_TURN + 1
	bcs @next
	sta e_animtimer
@end:	NEXT_OBJECT
@next:	stz e_animtimer
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_CHANGED
	NEXT_OBJECT
; State 0: 16 pixels higher, and its count begins at a number by chance
@first:	inc e_state
	lda e_y
	sec
	sbc #POS($2000)
	sta e_y
	bcs :+
	dec e_y + 2
:	lda #BABY_PUPPY_TURN + 1
	jsr random_below
	sta e_animtimer
	bra @waits
