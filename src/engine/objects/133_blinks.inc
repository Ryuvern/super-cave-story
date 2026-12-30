; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 133 163 164 166 220
; NAME blinks
; BANK 1
; Five who only stand where the map puts them, and blink: Jenka (133, in her house), Dr. Gero (163) and Nurse Hasumi (164, both in the Camp of the
; Labyrinth), the Gaudi at the counter (166, the Labyrinth Shop), a Mimiga of the Plantation (220). 133, 163 and 164 are in scenes of the ending,
; too. The original has the same routine for each: 0x4419B0, 0x4482A0, 0x448410, 0x4486E0, 0x451E90.
; States: 0 new, 1 eyes open, 2 shut; e_timer = steps since then. Each step with open eyes draws a random number.
.include "shared_people.inc"
BLINKS_SHUT	= TIME(8)

	ROUTINE blinks
	lda e_state
	dec a
	bne @other
@stands:
	unless_tick @end
	CHANCE 120, 10, @shuts
@end:	NEXT_OBJECT
@shuts:	EYES_SHUT 2
	NEXT_OBJECT
@other:	bmi @first
	dec a
	bne @end			; no state of its own
	EYES_OPEN 1, BLINKS_SHUT, @end
	NEXT_OBJECT
@first:	inc e_state
	stz e_frame
	PICTURE_CHANGED
	jmp @stands
