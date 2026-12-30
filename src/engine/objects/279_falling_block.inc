; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 279
; NAME falling_block
; BANK 5
; SPRITES 0 362 363 434 435
; Block of the last fights (type 279), made by Misery in her fight (247, room 64), by the spawners 294 (the Balcony, room 70, and Sacred Ground B2,
; room 81) and by the script of the Balcony: it falls through the ceiling, hurts who is below it, bounces off the floor and falls out of the room.
; Direction left: a large one, right: a small one, up: a large one of Misery's, whose picture opens first. The original's 0x45DCF0. States: 0 new, 10 and
; 11 opens, 100 falls, 110 has bounced. Its picture is a piece of the room's blocks: a room has either the Balcony's or those of Hell.
; e_own_10 = how much of the picture is cut off, for the drawing ($200 + rows above and below), then BLOCK_LOWER. Sound: 26.
.if .not .definedmacro(jeq)
.macpack longbranch
.endif
BLOCK_LARGE	= 362			; sprites
BLOCK_SMALL	= 363
BLOCK_LARGE_HELL = 434
BLOCK_SMALL_HELL = 435
BLOCK_FALL	= ACCEL($40)
BLOCK_FASTEST	= SPEED($700)
BLOCK_BOUNCE	= LAUNCH_200_40
BLOCK_NO_CEILING = POS($10000)		; the upper 8 tiles of the room do not hold it
BLOCK_BELOW	= POS($4000)
BLOCK_FEET	= POS($2000)
BLOCK_OPENS	= TIME(16)
BLOCK_ACROSS	= 12
BLOCK_LOWER	= $2000			; CUT_LOWER: its picture stands 2 pixels lower than that of the others

	ROUTINE falling_block
	lda e_state
	cmp #100
	jne	@other
	lda e_yspeed
	clc
	adc #BLOCK_FALL
	cmp #BLOCK_FASTEST + 1
	bmi :+
	lda #BLOCK_FASTEST
:	sta e_yspeed
	lda e_bits
	bit #BIT_NO_WALLS
	bne @high
@walls:	lda e_touch
	jmi	@lands
@moves:	lda e_y + 1			; it hurts who is below it
	cmp p_y + 1
	beq @level
	bmi @below
; Quote is above it, or just as high: it does not hurt him
@above:	stz e_damage
	MOVE_Y
	NEXT_OBJECT
@below:	lda #10
	sta e_damage
	MOVE_Y
@end:	NEXT_OBJECT
; Within half a pixel: the lowest bytes decide
@level:	sep #$20
	.a8
	lda e_y
	cmp p_y
	rep #$20
	.a16
	bcc @below
	bra @above
; No wall counts for it yet
@high:	lda e_y + 1			; is it past the ceiling?
	bmi @walls
	cmp #BLOCK_NO_CEILING / 256
	bcc @walls
	bne @past_ceiling
	sep #$20
	.a8
	lda e_y
	rep #$20
	.a16
	beq @walls
@past_ceiling:
	BITS_OFF BIT_NO_WALLS
	bra @walls
; Not state 100. 110: it falls on until it is 32 pixels below the room
@other:	cmp #110
	jne	@begins
	lda e_yspeed
	clc
	adc #BLOCK_FALL
	sta e_yspeed
	lda map_bottom
	clc
	adc #BLOCK_BELOW / 256
	sec
	sbc e_y + 1
	beq @at_edge
	jpl	@moves
@gone:	OBJECT_ENDS
@at_edge:
	sep #$20
	.a8
	lda e_y
	rep #$20
	.a16
	bne @gone
	jmp @moves
; State 100, and it is on a floor: it bounces, with a quake and four clouds at its lower edge, and no wall holds it any more
@lands:	lda #.loword(-BLOCK_BOUNCE)
	sta e_yspeed
	lda #110
	sta e_state
	BITS_ON BIT_NO_WALLS
	SOUND SOUND_QUAKE
	QUAKE 10
	NEW_BESIDE 0, BLOCK_FEET
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
	lda #4
	sta o_1
@cloud:	ldx #.loword(-$600)		; the cloud draws its speed anew
	ldy #0
	jsr random_between
	sta new_yspeed
	ldx #.loword(-$155)
	ldy #$155
	jsr random_between
	sta new_xspeed
	lda #2 * BLOCK_ACROSS + 1
	jsr random_below
	sec
	sbc #BLOCK_ACROSS
	xba				; * 512: a whole number of pixels
	and #$FF00
	asl a
	ldx #0
	bcc :+
	dex
:	clc
	adc e_x
	sta new_x
	txa
	adc e_x + 2
	sta new_x + 2
	MAKE TYPE_CLOUD
	dec o_1
	bne @cloud
	jmp @moves
; Any other state: its first step by its direction, or its picture opens
@begins:
	cmp #11
	jeq	@opens
	cmp #10
	jeq @misery
	cmp #0
	bne @hangs
	lda e_dir
	cmp #DIR_UP
	beq @misery
	bcs @shown
	cmp #DIR_LEFT
	beq @large
	lda #BLOCK_SMALL
	ldy #BLOCK_SMALL_HELL
	jsr @sprite
	lda #8
	sta t_1
	sta t_2
	sta t_3
	sta t_4
	THIS_HANDLE
	jsr object_hit_box
	bra @falls
@large:	lda #BLOCK_LARGE
	ldy #BLOCK_LARGE_HELL
	jsr @sprite
@falls:	lda #100
	sta e_state
	BITS_ON BIT_STOPS_SHOTS
	HOLD HOLD_DOWN
@hangs:	jmp @moves
@shown:	lda e_pics			; any other direction: a large one that stays there
	bne @hangs
	lda #BLOCK_LARGE
	ldy #BLOCK_LARGE_HELL
	jsr @sprite
	jmp @moves
; State 10, or a new one with the direction up: its picture begins to open
@misery:
	lda #BLOCK_LARGE
	ldy #BLOCK_LARGE_HELL
	jsr @sprite
	lda #11
	sta e_state
	lda #BLOCK_OPENS
	sta e_timer
; State 11: two rows more above and below are seen in each step
@opens:	unless_tick @hangs
	lda e_timer
	dec a
	dec a
	sta e_timer
	beq @open
	bmi @open
	ora #$0200
	sta e_own_10
	THIS_HANDLE
	jsr object_cut
	jmp @moves
@open:	lda #BLOCK_LOWER		; the original keeps the upper edge of the last step in which it opened
	sta e_own_10
	THIS_HANDLE
	jsr object_cut
	bra @falls
; @sprite: it shows sprite A, or sprite Y when the room does not have that one. Changes: A, X, Y, e_pics, e_pic, t_*
@sprite:
	phy
	pha
	THIS_HANDLE
	pla
	jsr object_sprite
	pla
	ldx e_pics
	bne :+
	pha
	THIS_HANDLE
	pla
	jsr object_sprite
:	rts
