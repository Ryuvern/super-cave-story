; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 246
; NAME press_falls
; BANK 5
; Press on the ceiling (type 246; rooms 63, 67 and 82): it opens its eye and falls when Quote walks under it, and stays where it lands. The
; original's 0x455E00. It is deadly for whoever is below its middle, a wall for everybody else. Sound: 26.
; States: 0 its first step, 1 waits, 5 has seen him, 10 falls, 20 has landed.
PRESS_FALL	= ACCEL($80)
PRESS_FASTEST	= SPEED($5FF)
PRESS_HANGS	= POS($800)
PRESS_SEES	= POS($1000)
PRESS_SEES_FROM	= POS($1000) / 256
PRESS_SEES_TO	= POS($10000) / 256
PRESS_PICTURE	= TIME(2)
PRESS_PUFF_UP	= SPEED($600)
PRESS_PUFF_ASIDE = SPEED($155)

	ROUTINE press_falls
	lda e_state
	dec a
	bne @other
@waits:	WITHIN e_x, p_x, PRESS_SEES, @end
	lda p_y + 1			; how far he is below it: more than 8 pixels, less than 128
	sec
	sbc e_y + 1
	cmp #PRESS_SEES_FROM
	bcc @end
	beq @at_edge
	cmp #PRESS_SEES_TO
	bcc @sees
	bne @end
	sep #$20
	.a8
	lda p_y
	cmp e_y
	rep #$20
	.a16
	bcc @sees
@end:	NEXT_OBJECT
@at_edge:
	sep #$20
	.a8
	lda e_y
	cmp p_y
	rep #$20
	.a16
	bcs @end
@sees:	lda #5
	sta e_state
	bra @moves
@other:	cmp #20 - 1
	bne @falls
@moves:	FALL PRESS_FALL, PRESS_FASTEST
	NEXT_OBJECT
; State 10
@falls:	cmp #10 - 1
	bne @rare
	unless_tick @bites
	lda e_animtimer
	inc a
	sta e_animtimer
	cmp #PRESS_PICTURE + 1
	bcc @bites
	stz e_animtimer
	lda e_frame
	cmp #2
	bcs @bites
	inc e_frame			; its eye is open
	PICTURE_CHANGED
; Is he below its middle?
@bites:	lda e_touch
	bmi @lands
	lda e_y
	cmp p_y
	lda e_y + 2
	sbc p_y + 2
	bpl @wall
	lda #BIT_HARD
	trb e_bits
	lda #127
	sta e_damage
	jmp @moves
@wall:	lda #BIT_HARD
	tsb e_bits
	stz e_damage
	jmp @moves
@rare:	inc a
	beq @first
	cmp #5
	bne @no_state
	bit e_touch			; one step to see whether there is room below it
	bmi @still
	lda #10
	sta e_state
	stz e_animtimer
	lda #1
	sta e_frame
	PICTURE_CHANGED
	HOLD HOLD_DOWN
@still:	jmp @moves
@no_state:
	cmp #5
	bcs @still
	NEXT_OBJECT
@first:	inc e_state
	lda e_y
	sec
	sbc #PRESS_HANGS
	sta e_y
	bcs :+
	dec e_y + 2
:	jmp @waits
; It has landed: smoke, a sound, and the room shakes, unless its eye was not open yet
@lands:	lda e_frame
	cmp #2
	bcc @quiet
	NEW_HERE
	NEW_PLAIN
	lda #4
	sta o_1
@puff:	ldx #.loword(-PRESS_PUFF_UP)
	ldy #0
	jsr random_between
	sta new_yspeed
	ldx #.loword(-PRESS_PUFF_ASIDE)
	ldy #PRESS_PUFF_ASIDE
	jsr random_between
	sta new_xspeed
	MAKE TYPE_CLOUD
	dec o_1
	bne @puff
	SOUND SOUND_QUAKE
	QUAKE 10
@quiet:	lda #20
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	stz e_animtimer
	stz e_damage
	BITS_ON BIT_HARD
	HOLD 0
	jmp @moves
