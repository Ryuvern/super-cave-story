; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 114
; NAME press
; BANK 2
; Press (type 114): it falls when the floor below it is taken away, and is deadly for who is lower than its middle. The original's 0x43D860. Where:
; the Sand Zone, the Execution Chamber, the ruined house of Cthulhu, two in each.
; States: 0 new, 1 rests, 10 falls. While it falls it is no hard block for him who is below it, and hurts for 127.
.include "shared_moves.inc"
.include "shared_draw.inc"
PRESS_PULL	= ACCEL($20)
PRESS_FASTEST	= SPEED($5FF)
PRESS_PICTURE	= TIME(2)
PRESS_KILLS	= 127

	ROUTINE press
	lda e_state
	cmp #10
	bne @rests
	jmp @falls
@first:	inc e_state
	lda e_y				; the map holds it a quarter of a tile too low
	sec
	sbc #POS(4 * PIXEL)
	sta e_y
	bcs @stands
	dec e_y + 2
	bra @stands
@rests:	dec a
	bmi @first
@stands:
	lda e_touch
	bmi @pulls			; TOUCH_FLOOR
	lda #10
	sta e_state
	stz e_animtimer
	lda #1
	sta e_frame
	PICTURE_CHANGED
	HOLD HOLD_DOWN
@pulls:	FALL PRESS_PULL, PRESS_FASTEST
	NEXT_OBJECT

@falls:	unless_tick @kept
	lda e_animtimer
	inc a
	cmp #PRESS_PICTURE + 1
	bcc @same
	lda e_frame
	cmp #2
	bcs @last
	inc e_frame
	PICTURE_CHANGED
@last:	lda #0
@same:	sta e_animtimer
@kept:	lda p_y + 1
	cmp e_y + 1
	beq @close
	bmi @harmless
@deadly:
	lda #PRESS_KILLS
	sta e_damage
	lda #BIT_HARD
	trb e_bits
	bra @known
@close:	sep #$20
	.a8
	lda e_y
	cmp p_y
	rep #$20
	.a16
	bcc @deadly
@harmless:
	stz e_damage
	lda #BIT_HARD
	tsb e_bits
@known:	lda e_touch
	jpl @falling			; TOUCH_FLOOR
	lda e_frame
	cmp #2
	bcc @landed			; no dust after a fall of a few steps
	QUAKE 10
	SOUND SOUND_QUAKE
	NEW_HERE
	DUST 4
	DUST_SPEEDS
	DUST_ENDS
@landed:
	lda #1
	sta e_state
	stz e_frame
	stz e_damage
	PICTURE_CHANGED
	HOLD 0
	lda #BIT_HARD
	tsb e_bits
@falling:
	FALL PRESS_PULL, PRESS_FASTEST
	NEXT_OBJECT
