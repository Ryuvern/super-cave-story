; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 322
; NAME deleet
; BANK 5
; Deleet (type 322): a block in the way in Sacred Ground B3 (room 82). After 32 damage it counts down from 5, explodes and takes two tiles of the wall with
; it. The original's 0x4676D0. States: 0 new, 1 stands, 2 counts. e_timer = steps that it has counted, e_timer2 = steps that it shakes. The numbers are
; objects of type 207. Sounds: 22, 26.
.if .not .definedmacro(jeq)
.macpack longbranch
.endif
DELEET_LIFE	= 968			; of its 1000: with this or less it counts
DELEET_HALF_TILE = POS($1000)
DELEET_NUMBER	= TIME(50)
DELEET_BANGS	= TIME(250)
DELEET_CLOUDS	= 40

	ROUTINE deleet
	lda e_state
	dec a
	bne @other
	lda e_hp
	cmp #DELEET_LIFE + 1
	bmi @beaten
@stands:
	lda e_shaking
	ora e_timer2
	bne @shook
@end:	NEXT_OBJECT
@other:	dec a
	jeq	@counts
	bpl @end
	lda e_hp
	cmp #DELEET_LIFE + 1
	bpl @first
	bra @beaten
; It shakes from a hit: its two pictures in turn, until that is over
@shook:	lda e_shaking
	bne @shakes
@still:	stz e_timer2
	lda e_frame
	beq @end
	stz e_frame
	PICTURE_CHANGED
	NEXT_OBJECT
@shakes:
	unless_tick @end
	inc e_timer2
	lda e_timer2
	lsr a
	and #1
	cmp e_frame
	beq @end
	sta e_frame
	PICTURE_CHANGED
	NEXT_OBJECT
; State 0: it stands between two tiles, beside each other or, when it looks left, above each other
@first:	inc e_state
	lda e_dir
	dec a
	beq @down
	lda e_x
	clc
	adc #DELEET_HALF_TILE
	sta e_x
	bcc @stands
	inc e_x + 2
	bra @stands
@down:	lda e_y				; left: between two tiles above each other
	clc
	adc #DELEET_HALF_TILE
	sta e_y
	bcc @stands
	inc e_y + 2
	bra @stands
; It has lost 32: it counts from now on, and nothing hurts it any more
@beaten:
	lda #2
	sta e_state
	sta e_frame
	PICTURE_CHANGED
	stz e_timer
	BITS_OFF BIT_SHOOTABLE
	BITS_ON BIT_STOPS_SHOTS
	SOUND SOUND_CHEST
@counts:
	unless_tick @end_2
	lda e_timer
	inc e_timer
	lsr a
	bcs @end_2			; all numbers come in even steps
	ldx #8
@which:	cmp f:@times,x
	beq @number
	dex
	dex
	bpl @which
	cmp #DELEET_BANGS / 2
	beq @bang
@end_2:	NEXT_OBJECT
; A number, X / 2 = which one: it stands beside the block
@number:
	NEW_PLAIN
	lda f:@ways,x
	sta new_dir
	NEW_BESIDE POS($800), 0
	MAKE TYPE_COUNTDOWN_NUMBER, 384
	NEXT_OBJECT
; It explodes: clouds, a quake, its two tiles are open, and it hurts with 12 as far as 48 pixels
@bang:	SOUND SOUND_QUAKE
	NEW_HERE
	ldx #DELEET_CLOUDS
	lda #48
	CALL_NEAR smoke_right
	QUAKE 10
	lda e_dir
	dec a
	beq @above
	lda e_x + 1
	sec
	sbc #DELEET_HALF_TILE / 256
	ldy e_y + 1
	jsr @tile
	lda e_x + 1
	clc
	adc #DELEET_HALF_TILE / 256
	ldy e_y + 1
	bra @second
@above:	lda e_y + 1
	sec
	sbc #DELEET_HALF_TILE / 256
	tay
	lda e_x + 1
	jsr @tile
	lda e_y + 1
	clc
	adc #DELEET_HALF_TILE / 256
	tay
	lda e_x + 1
@second:
	jsr @tile
	BURSTS 48, 48, 12
	NEXT_OBJECT
; @tile: the tile at x = A, y = Y, both from the second byte on, disappears. Changes everything but D
@tile:	.repeat MID_SHIFT
	lsr a
	.endrepeat
	tax
	tya
	.repeat MID_SHIFT
	lsr a
	.endrepeat
	tay
	lda #0
	jmp set_tile
; When each number comes, in steps / 2, and the direction that says to 207 which number it is
@times:	.word 0, DELEET_NUMBER / 2, DELEET_NUMBER, 3 * DELEET_NUMBER / 2, 2 * DELEET_NUMBER
@ways:	.word DIR_LEFT, DIR_UP, DIR_RIGHT, DIR_DOWN, 4
