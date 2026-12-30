; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 225
; NAME megane
; BANK 1
; Megane (type 225, room 59): he stands where the map puts him, and blinks. The original's 0x4528D0. As blinks (133), with other numbers.
; States: 0 the first step, 1 eyes open, 2 shut; e_timer = steps since then.
.include "shared_people.inc"
MEGANE_SHUT	= TIME(12)

	ROUTINE megane
	lda e_state
	dec a
	bne @other
@stands:
	unless_tick @end
	CHANCE 160, 1, @shuts
@end:	NEXT_OBJECT
@shuts:	EYES_SHUT 2
	NEXT_OBJECT
@other:	bmi @first
	dec a
	bne @end			; no state of its own
	EYES_OPEN 1, MEGANE_SHUT, @end
	NEXT_OBJECT
@first:	inc e_state
	stz e_frame
	PICTURE_CHANGED
	jmp @stands
