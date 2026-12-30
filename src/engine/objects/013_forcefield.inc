; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 13
; NAME forcefield
; BANK 2
; Wall of light (type 13): a new picture in every step. What makes it solid stands in the table of the types. The original's 0x429940.
; It bars a way until a script takes it away: in the Egg Corridor, in Labyrinth W and in the last cave.
	ROUTINE forcefield
	unless_tick @end
	.ifdef RESTING			; its pieces rest and wake each for itself: a clock for all keeps them one picture (step.s)
	lda f:TURNS + 1
	.else
	lda e_frame
	inc a
	.endif
	and #3
	sta e_frame
	asl a				; the same picture to both sides
	asl a
	adc e_pics
	sta e_pic
@end:	NEXT_OBJECT
