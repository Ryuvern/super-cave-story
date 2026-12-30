; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 77
; NAME pavilion
; BANK 1
; The pavilion of Yamashita Farm (type 77): looking left Sandaime sits in it and blinks, otherwise it is empty. The original's 0x436690.
; States: 0 new, 1 eyes open, 2 shut; the empty one goes through them too, and draws its numbers. e_timer = steps with the eyes shut.
.include "shared_people.inc"
PAVILION_SHUT	= TIME(8)

	ROUTINE pavilion
	lda e_state
	dec a
	beq @stands
	jmp @other
@stands:
	unless_tick @end
	CHANCE 120, 10, @shuts
@end:	lda e_dir
	cmp #DIR_LEFT
	bne @empty
	NEXT_OBJECT
@shuts:	EYES_SHUT 2
	bra @end
@empty:	SHOWS_PICTURE 2
	NEXT_OBJECT
@other:	bmi @first
	dec a
	bne @end			; no state of its own
	EYES_OPEN 1, PAVILION_SHUT, @still
@still:	jmp @end
@first:	inc e_state
	stz e_frame
	PICTURE_CHANGED
	jmp @stands
