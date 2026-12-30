; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 110
; NAME minifrog
; BANK 3
; BETWEEN x=frog_rest_x y=frog_rest_y
; The small frog of the fight with Balfrog (type 110): shared_frog.inc says what it does. The original's 0x43C8E0. Sound: 6.
.include "shared_frog.inc"
MINIFROG_JUMP	= POS($2FF)
MINIFROG_ACROSS	= POS($100)
	ROUTINE minifrog
	FLIES_BEGINS e_frog_rest_x, e_frog_rest_y
	FROG MINIFROG_JUMP, MINIFROG_ACROSS, SOUND_HOP, 0
