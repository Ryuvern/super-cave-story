; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 223
; NAME momorin
; BANK 1
; Momorin (type 223; rooms 56, 58, 70 and 89, and beside the helicopter, 254, which makes her): she blinks, and looks at Quote while he is at her
; height, except with her eyes shut. She never moves. The original's 0x4524E0.
; States: 0 the first step, 1 eyes open, 2 shut, 3 startled (a script). e_timer = steps with her eyes shut.
.include "shared_people.inc"
MOMORIN_SHUT	= TIME(12)
MOMORIN_LOOKS	= POS($2000)

	ROUTINE momorin
	lda e_state
	dec a
	beq @stands
	jmp @other
@stands:
	unless_tick @looks
	CHANCE 160, 1, @shuts
@looks:	WITHIN e_y, p_y, MOMORIN_LOOKS, @end
	FACE_PLAYER
@end:	NEXT_OBJECT
@shuts:	EYES_SHUT 2
	NEXT_OBJECT
@other:	bmi @first
	dec a
	bne @startled
	EYES_OPEN 1, MOMORIN_SHUT, @closed
	jmp @looks
@closed:
	NEXT_OBJECT
@first:	inc e_state
	stz e_frame
	PICTURE_CHANGED
	jmp @stands
@startled:
	dec a
	bne @closed
	SHOWS_PICTURE 2
	NEXT_OBJECT
