; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 286
; NAME ud_spinner_trail
; BANK 6
; SMALL
; What a spinner of the Undead Core (285) leaves behind in each step (type 286): three pictures, one step each. In the game it is a small thing of the
; pool (src/pools); this file is the comparison build's. It has no states. The original's 0x460AE0.
	ROUTINE ud_spinner_trail
	unless_tick @end
	lda e_frame
	inc a
	cmp #3
	bcs @gone
	sta e_frame
	PICTURE_IS_A
@end:	NEXT_OBJECT
@gone:	OBJECT_ENDS
