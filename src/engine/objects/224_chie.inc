; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 224
; NAME chie
; BANK 1
; Chie (type 224, room 59): she blinks, and looks at Quote while he is at her height, except with her eyes shut. She never moves. The original's
; 0x452700. As Momorin (223) without her third state.
; States: 0 the first step, 1 eyes open, 2 shut. e_timer = steps with her eyes shut.
.include "shared_people.inc"
CHIE_SHUT	= TIME(12)
CHIE_LOOKS	= POS($2000)

	ROUTINE chie
	lda e_state
	dec a
	beq @stands
	jmp @other
@stands:
	unless_tick @looks
	CHANCE 160, 1, @shuts
@looks:	WITHIN e_y, p_y, CHIE_LOOKS, @end
	FACE_PLAYER
@end:	NEXT_OBJECT
@shuts:	EYES_SHUT 2
	NEXT_OBJECT
@other:	bmi @first
	dec a
	bne @end
	EYES_OPEN 1, CHIE_SHUT, @closed
	jmp @looks
@closed:
	NEXT_OBJECT
@first:	inc e_state
	stz e_frame
	PICTURE_CHANGED
	jmp @stands
