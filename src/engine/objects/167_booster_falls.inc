; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 167
; NAME booster_falls
; BANK 1
; Professor Booster in the scenes of his end (type 167): he lies on the ground, falls, or flickers and is gone. The original's 0x4487F0. Sound: 29.
; Where: Labyrinth B.
; States: 0 new, 1 lies, 10 falls, 20 begins to flicker, 21 flickers. e_timer = steps of the flickering. The pictures count down: 8 falling, 7 on
; the ground, 6 stands for none.
.include "shared_people.inc"
BOOSTER_FALL	= ACCEL($40)
BOOSTER_FASTEST	= SPEED($5FF)
BOOSTER_FLICKERS = TIME(100)
BOOSTER_AIR	= 8			; pictures
BOOSTER_GROUND	= 7
BOOSTER_NOTHING	= 6

	ROUTINE booster_falls
	lda e_state
	beq @first
	cmp #10
	beq @falls
	cmp #21
	beq @flickers
	cmp #20
	bne @end
	inc e_state
	stz e_timer
	lda #BOOSTER_AIR
	sta e_frame
	SOUND SOUND_TELEPORT
@flickers:
	unless_tick @end
	lda e_timer
	inc a
	sta e_timer
	cmp #BOOSTER_FLICKERS + 1
	jpl @gone
	lda e_frame			; seen in one step, gone in the next
	cmp #BOOSTER_NOTHING
	beq @seen
	dec a
	sta e_frame
	cmp #BOOSTER_NOTHING
	bne @other
	HIDE
@end:	NEXT_OBJECT
@seen:	inc e_frame
	SHOW
@other:	PICTURE_CHANGED
	NEXT_OBJECT
@first:	inc e_state
	lda #BOOSTER_GROUND
	sta e_frame
	PICTURE_CHANGED
	NEXT_OBJECT
@falls:	SHOWS_PICTURE BOOSTER_AIR
	FALL_AND_HOLD BOOSTER_FALL, BOOSTER_FASTEST
	NEXT_OBJECT
@gone:	NEW_HERE
	lda #12
	tay
	ldx #4
	jsr smoke_thrown
	OBJECT_ENDS
