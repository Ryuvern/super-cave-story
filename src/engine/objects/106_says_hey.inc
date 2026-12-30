; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 106
; NAME says_hey
; BANK 1
; SPRITES 0
; A script makes one of it (type 106, Grasstown): it says "Hey" (105) once, half a tile higher, and stays. Nothing of it is seen. The original's
; 0x43BDB0. e_state = 1: it has said it.

	ROUTINE says_hey
	lda e_state
	beq @first
	NEXT_OBJECT
@first:	inc e_state
	NEW_PLAIN
	NEW_BESIDE 0, -POS($1000)
	MAKE TYPE_HEY, 384		; the original's place: drawn in front of all others
	NEXT_OBJECT
