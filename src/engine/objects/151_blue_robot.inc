; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 151
; NAME blue_robot
; BANK 1
; Blue robot (type 151): it stands where the map puts it, without gravity, and blinks now and then, by chance (1 in 101 steps) and for 16 steps. The
; original's 0x445E30. Where: the Egg Corridor, before and after its fall, and Labyrinth I.
; States: 0 new, 1 its eyes are open, 2 closed. e_timer = steps with closed eyes.
ROBOT_BLINKS	= TIME(17)
.include "shared_chance.inc"

	ROUTINE blue_robot
	unless_tick @end
	lda e_state
	dec a
	bne @other
@open:	RANDOM_IS 101, 0, @blinks
@end:	NEXT_OBJECT
@blinks:
	lda #2
	sta e_state
	stz e_timer
	lda #1
	sta e_frame
	PICTURE_CHANGED
	NEXT_OBJECT

@other:	bmi @first
	dec a
	bne @end			; no state of its own
	lda e_timer
	inc a
	sta e_timer
	cmp #ROBOT_BLINKS
	bcc @end
	lda #1
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	NEXT_OBJECT
@first:	inc e_state
	stz e_frame
	stz e_animtimer
	PICTURE_CHANGED
	jmp @open
