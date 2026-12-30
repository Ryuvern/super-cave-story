; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 3
; NAME dead
; BANK 0
; SPRITES 0
; What an object that dies becomes (type 3): nothing to be seen, it carries the number of the damage for 100 steps (e_timer2). The original's 0x426FD0.
DEAD_STAYS	= TIME(100)

	ROUTINE dead
	unless_tick @end
	lda e_timer2
	cmp #DEAD_STAYS
	bcs @gone
	inc a
	sta e_timer2
@end:	NEXT_OBJECT
@gone:	OBJECT_ENDS
