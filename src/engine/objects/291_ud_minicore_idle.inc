; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 291
; NAME ud_minicore_idle
; BANK 6
; SPRITES 390 378
; The small cores at the entrance to the fight with the Undead Core (type 291, four in the Black Space, room 68). They hang still; those that look right
; are dark, and Quote passes through them. The pictures are those of the flying ones (282). The dark one has a sprite of its own: the colours of 390's dark
; picture are those of its lit one, because it is seen so seldom in the fight. The original's 0x461800. States: 0 new, 20 it hangs there.
	ROUTINE ud_minicore_idle
	lda e_state
	beq @first
	NEXT_OBJECT
@first:	lda #20
	sta e_state
	lda e_dir
	bne @end			; DIR_RIGHT
	BITS_OFF BIT_HARD
	SPRITE 378			; its picture 0; the original's number is 1
@end:	NEXT_OBJECT
