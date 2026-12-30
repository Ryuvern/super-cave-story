; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 295
; NAME cloud
; BANK 3
; SMALL
; SPRITES 0 397
; A cloud of the two last scenes, Fall (room 71) and the last flight (room 78): it rises or flies to the left until it is out of the room. The original's
; 0x461B90. Its maker (296) says with the direction which one it is: 0 to 3 rise, 4 to 7 fly, the larger the faster. In the game it lives in the pool
; (src/pools), which draws its pieces; this file is the comparison build's. The three larger sizes are layers of the screen,
; so only the smallest one has a sprite, behind these layers.
; States: 0 new, 1 it goes.
CLOUD_LAST	= $0040		; beside CHAIN_CLOSER: priority 0 in place of 2 (src/sprites/draw.inc, PRIORITY_FLAGS)
CLOUD_1000	= SPEED($1000)
CLOUD_800	= SPEED($800)
CLOUD_400	= SPEED($400)
CLOUD_200	= SPEED($200)
CLOUD_100	= SPEED($100)
CLOUD_80	= SPEED($80)
CLOUD_LEFT	= .loword(-($8000 / 256))	; 64 pixels beside the room
CLOUD_ABOVE	= .loword(-($4000 / 256))	; 32 above it

	ROUTINE cloud
	lda e_state
	beq @first
	lda e_xspeed
	beq @rises
	MOVE_BY_A e_x
	lda e_x + 1
	cmp #CLOUD_LEFT
	bmi @gone
@rises:	lda e_yspeed
	beq @end
	MOVE_BY_A e_y
	lda e_y + 1
	cmp #CLOUD_ABOVE
	bmi @gone
@end:	NEXT_OBJECT
@gone:	OBJECT_ENDS

; State 0: speeds and sprite by its direction, for good
@first:	inc e_state
	lda e_dir
	cmp #8
	bcs @end			; there is no such cloud: it stays, unseen
	asl a
	asl a
	asl a
	tax
	lda f:@clouds,x
	sta e_xspeed
	lda f:@clouds + 2,x
	sta e_yspeed
	lda f:@clouds + 4,x
	pha
	THIS_HANDLE
	pla
	jsr object_sprite
	HOLD_BY_SPEED
	ldx e_behind
	lda f:RECORDS + r_draw,x
	ora #CHAIN_CLOSER | CLOUD_LAST	; the layers with the larger ones are in front of it, and everybody else in front of these
	sta f:RECORDS + r_draw,x
	lda e_dir
	cmp #4
	bcc :+
	lda #DIR_LEFT			; nobody reads it again, and a sprite has no pictures for more than four
	sta e_dir
:	PICTURE_CHANGED
	NEXT_OBJECT
; Speeds and sprite for each direction: the original's 0, 1, 2 are 1, 2, 0 here
@clouds:
	.word 0, .loword(-CLOUD_400), 0, 0
	.word 0, .loword(-CLOUD_1000), 0, 0
	.word 0, .loword(-CLOUD_800), 0, 0
	.word 0, .loword(-CLOUD_200), 397, 0
	.word .loword(-CLOUD_400), 0, 0, 0
	.word .loword(-CLOUD_200), 0, 0, 0
	.word .loword(-CLOUD_100), 0, 0, 0
	.word .loword(-CLOUD_80), 0, 397, 0
