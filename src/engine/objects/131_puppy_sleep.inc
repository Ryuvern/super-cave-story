; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 131
; NAME puppy_sleep
; BANK 3
; Puppy, asleep (type 131): a letter rises from it every 101 steps. The original's 0x441360. Where: the Sand Zone, and a scene of the ending.
; e_timer = steps since the last letter.
PUPPY_BREATHES	= TIME(100)

	ROUTINE puppy_sleep
	unless_tick @end
	lda e_timer
	inc a
	cmp #PUPPY_BREATHES + 1
	bpl @letter
	sta e_timer
@end:	NEXT_OBJECT
@letter:
	stz e_timer
	NEW_HERE
	EFFECT EFFECT_SLEEPS
	NEXT_OBJECT
