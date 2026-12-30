; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 121
; NAME mimiga_blinks
; BANK 7
; Mimiga in Curly's house (type 121): facing left it stands and blinks, else it sleeps. The original's 0x43F310.
; States of the one that stands: 0 new, 1 stands, 2 eyes shut. e_timer = steps with its eyes shut, or since the last "z".
; The sleeping one is under "left" on its sprite: it turns there in its first step, and the picture says that it sleeps.
.include "shared_people.inc"
.if .not .definedmacro(jeq)
.macpack longbranch
.endif
MIMIGA_ASLEEP	= 7
MIMIGA_SNORES	= TIME(100)
MIMIGA_SHUT	= TIME(8)

	ROUTINE mimiga_blinks
	lda e_frame
	cmp #MIMIGA_ASLEEP
	bne @awake
@asleep:
	unless_tick @end
	lda e_timer
	inc a
	cmp #MIMIGA_SNORES + 1
	bcs @snores
	sta e_timer
@end:	NEXT_OBJECT
@snores:
	stz e_timer
	NEW_HERE
	EFFECT EFFECT_SLEEPS
	NEXT_OBJECT
@awake:	lda e_dir
	dec a
	bne @lies_down
	lda e_state
	dec a
	jne	@other
@open:	unless_tick @still
	CHANCE 120, 10, @shuts
@still:	NEXT_OBJECT
@shuts:	EYES_SHUT 2
	NEXT_OBJECT
@lies_down:
	lda #DIR_LEFT
	sta e_dir
	lda #MIMIGA_ASLEEP
	sta e_frame
	PICTURE_CHANGED
	jmp	@asleep
@other:	bmi @first
	dec a
	bne @on				; no state of its own
	EYES_OPEN 1, MIMIGA_SHUT, @on
@on:	NEXT_OBJECT
@first:	inc e_state
	stz e_frame
	stz e_animtimer
	PICTURE_CHANGED
	jmp @open
