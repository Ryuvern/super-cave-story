; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 190
; NAME almond_robot
; BANK 2
; Broken robot before the Core (type 190, room 47): scripts let it flash (state 20) and blow up (10). The original's 0x44D5E0. In state 0 it
; shows its first picture, in 20 its two pictures change.
.include "shared_draw.inc"
ROBOT_PICTURE	= TIME(10)

	ROUTINE almond_robot
	lda e_state
	bne @busy
	lda e_frame
	beq @end
	stz e_frame
	PICTURE_CHANGED
@end:	NEXT_OBJECT
@busy:	cmp #20
	bne @bang
	unless_tick @end
	lda e_animtimer
	inc a
	cmp #ROBOT_PICTURE + 1
	bcc @same
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_CHANGED
	lda #0
@same:	sta e_animtimer
	NEXT_OBJECT

; It blows up: a sound, eight clouds, and it is gone
@bang:	cmp #10
	bne @end
	SOUND SOUND_BIG_CRASH
	NEW_HERE
	DUST 8
	ldx #.loword(-3)		; the clouds draw speeds of their own instead of these
	ldy #3
	jsr random_between
	xba				; * $200
	and #$FF00
	asl a
	sta new_yspeed
	ldx #.loword(-8)
	ldy #.loword(-2)
	jsr random_between
	xba
	and #$FF00
	asl a
	sta new_xspeed
	NEW_SPREAD new_y, e_y, 8
	DUST_ENDS
	OBJECT_ENDS
