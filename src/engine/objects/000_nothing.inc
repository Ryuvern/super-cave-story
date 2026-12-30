; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 0 152
; NAME nothing
; BANK 0
; SPRITES 0
; Type 0: a place with a script and no picture. Many rooms have some.
; The original's 0x426530: with direction 2 (right) it moves down by a tile in its first step. States: 0 new, 1 nothing more to do.
; Type 152: what Quote shoots at when he shoots the stuck shutter of the Core's room. The same (0x445FA0), and the original gives it no picture either.
NOTHING_LOWER	= POS($2000)
	ROUTINE nothing
	lda e_state
	bne @done
	inc e_state
	lda e_dir
	bne @done
	lda e_y
	clc
	adc #NOTHING_LOWER
	sta e_y
	bcc @done
	inc e_y + 2
@done:	NEXT_OBJECT
