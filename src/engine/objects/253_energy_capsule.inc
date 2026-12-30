; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 253
; NAME energy_capsule
; BANK 5
; Capsule with energy (type 253; rooms 62, 67, 80 and 82): it swings its lid until it is shot open. How much lies in it stands in its flag number.
; The original's 0x4579D0. It begins with 102 life and is open at 100. Sound: 25.
CAPSULE_OPENS	= 100
CAPSULE_PICTURE	= TIME(4)

	ROUTINE energy_capsule
	lda e_hp
	cmp #CAPSULE_OPENS + 1
	bmi @opens
	unless_tick @end
	lda e_animtimer
	inc a
	cmp #CAPSULE_PICTURE + 1
	bcs @next
	sta e_animtimer
@end:	NEXT_OBJECT
@next:	stz e_animtimer
	lda #1				; the original's only state after its first step: the table of resting objects asks for it
	sta e_state
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_IS_A
	NEXT_OBJECT
@opens:	NEW_HERE
	lda e_flag
	jsr exp_drop
	ldx #8
	lda #8
	CALL_NEAR smoke_right
	SOUND SOUND_POP
	OBJECT_ENDS
