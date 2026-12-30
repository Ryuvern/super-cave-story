; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 206
; NAME countdown_bomb
; BANK 5
; BETWEEN x=bomb_rest_x y=bomb_rest_y
; Bomb with a countdown (type 206, room 49): it hovers, counts down from 5 when Quote comes near or shoots it, and explodes. The original's
; 0x44F6D0.
; States: 0 its first step, 1 waits up to 50 steps, 2 hovers, 3 counts. e_ymark = the height around which it hovers. The numbers are objects of type
; 207. Sound: 35.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
.include "shared_long.inc"
OWN_FIELDS
OWN "bomb_rest_x", 2
OWN "bomb_rest_y", 2
BOMB_WAITS	= TIME(50)
BOMB_FASTEST	= POS($100)
BOMB_TURNS	= POS($10)
BOMB_SEES	= POS($A000)
BOMB_PICTURE	= TIME(4)
BOMB_NUMBER	= TIME(60)
BOMB_BANGS	= TIME(300)
BOMB_CLOUDS	= 100

	ROUTINE countdown_bomb
	BETWEEN_BEGINS e_bomb_rest_x, e_bomb_rest_y
	lda e_state
	cmp #2
	beq :+
	jmp @other
:	lda e_shaking
	bne @starts
	WITHIN e_x, p_x, BOMB_SEES, @hovers
@starts:
	stz e_timer
	inc e_state
	bra @hovers
	; The second bytes decide, except within half a pixel
@same:	sep #$20
	.a8
	lda e_y
	cmp e_ymark
	rep #$20
	.a16
	beq @moves
	bcc @above
	bra @below
; It hovers: pulled towards e_ymark
@hovers:
	lda e_y + 1
	cmp e_ymark + 1
	beq @same
	bmi @above
@below:	lda e_yspeed
	sec
	sbc #BOMB_TURNS
	cmp #.loword(-BOMB_FASTEST)
	bpl @speed
	lda #.loword(-BOMB_FASTEST)
	bra @speed
@moves:	lda e_yspeed
	bra @y
@above:	lda e_yspeed
	clc
	adc #BOMB_TURNS
	cmp #BOMB_FASTEST + 1
	bmi @speed
	lda #BOMB_FASTEST
@speed:	sta e_yspeed
@y:	MOVE_BY_A e_y
@picture:
	lda e_animtimer
	inc a
	cmp #BOMB_PICTURE + 1
	jcs @next
	sta e_animtimer
@end:	BETWEEN_ENDS e_bomb_rest_x, e_bomb_rest_y
@next:	stz e_animtimer
	lda e_frame
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
	jmp @end
; State 3: a number every 60 steps, and after 300 it explodes
@other:	bcc @begins
	lda e_timer
	inc e_timer
	bit #3				; all numbers come at a multiple of 4
	bne @on
	ldx #8
@which:	cmp f:@times,x
	beq @number
	dex
	dex
	bpl @which
	cmp #BOMB_BANGS
	beq @bang
@on:	jmp @hovers
@bang:	jmp @bangs
@number:
	NEW_PLAIN
	lda f:@ways,x
	sta new_dir
	NEW_BESIDE POS($2000), POS($800)
	MAKE TYPE_COUNTDOWN_NUMBER
	jmp @hovers
@begins:
	dec a
	beq @waits
	inc e_state
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	lda #BOMB_WAITS + 1		; so that several do not swing together
	jsr random_below
	sta e_timer
@waits:
	lda e_timer
	inc a
	sta e_timer
	cmp #BOMB_WAITS
	bcc @hangs
	stz e_timer
	inc e_state
	HOLD HOLD_DOWN
	lda #BOMB_FASTEST
	jmp @speed
@hangs:	jmp @moves			; a script may stop it while it swings
@bangs:	SOUND SOUND_EXPLOSION
	NEW_HERE
	ldx #BOMB_CLOUDS
	lda #128
	CALL_NEAR smoke_right
	QUAKE 20
	BURSTS 128, 100, 30
	jmp @hovers
; When a number comes, and which: its picture, said as the direction (207)
@times:	.word 0, BOMB_NUMBER, 2 * BOMB_NUMBER, 3 * BOMB_NUMBER, 4 * BOMB_NUMBER
@ways:	.word DIR_LEFT, DIR_UP, DIR_RIGHT, DIR_DOWN, 4
