; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 296
; NAME cloud_spawner
; BANK 3
; It makes the clouds (295) of the two last scenes (type 296), one every 1 to 17 steps. Looking left they rise from it, looking right they fly to the left.
; The original's 0x461E40. In the game (POOLS) three layers show the three larger sizes, whose picture has to be ready before
; (src/backgrounds/clouds.py), and this routine makes only the smallest ones. They come by a list: @flight for the last flight (78), where clouds.py
; reads the same list, @rise for those that rise in Fall (71), and @fall for those that fly there, which goes round. In Fall this routine also tells the
; backgrounds in every step that clouds still rise. The larger a cloud, the further to the front of the list: the room's own objects begin at place 170
; there.
; In the game e_state = where it reads in its list, counted from @flight (0: not begun), and e_timer = steps since the cloud before.
CLOUDS_EVERY	= TIME(16)
CLOUDS_RISE	= 8 * 2			; src/backgrounds/backgrounds.inc, KIND_CLOUDS_UP
SMALLEST	= 3
FLIGHT_AT	= 416 * 2		; where the spawner of the last flight stands, in half pixels

	ROUTINE cloud_spawner
	lda e_dir
	cmp #DIR_LEFT
	bne :+
	lda #CLOUDS_RISE
	sta a:back_kind
:
.ifdef POOLS
	unless_tick @end
	ldx e_state			; the next line of its list
	bne @reads
	ldx #@rise - @flight
	lda e_dir
	cmp #DIR_LEFT
	beq @reads
	ldx #0
	lda e_x + 1
	cmp #FLIGHT_AT
	beq @reads
@again:	ldx #@fall - @flight
@reads:	stx e_state
	lda f:@flight,x
	and #$00FF
	beq @ended
	inc e_timer
	cmp e_timer
	bne @end
	stz e_timer
	inx
	inx
	inx
	stx e_state
	lda f:@flight - 3 + 1,x
	pha				; its row or column in the upper byte
	and #$00FF
	cmp #SMALLEST
	beq @made
	pla				; a layer has it
@end:	NEXT_OBJECT
; One of the smallest: o_1 = 2 * its size, and its row or column is on the stack
@made:	asl a
	sta o_1
	NEW_HERE
	NEW_PLAIN
	pla
	xba
	and #$00FF
	ldx e_dir
	cpx #DIR_LEFT
	bne :+
	jmp @across
:	jmp @beside
; The end of its list: only the one of those that fly in Fall begins again
@ended:	lda e_dir
	cmp #DIR_LEFT
	beq @end
	lda e_x + 1
	cmp #FLIGHT_AT
	bne @again
	NEXT_OBJECT
.else
	unless_tick @end
	lda e_timer
	inc a
	cmp #CLOUDS_EVERY + 1
	bcs @makes
	sta e_timer
@end:	NEXT_OBJECT
@makes:	lda #CLOUDS_EVERY + 1
	jsr random_below
	sta e_timer
	lda #101
	jsr random_below
	and #3				; the size, 0 = the largest
	asl a
	sta o_1
	NEW_HERE
	NEW_PLAIN
	lda e_dir
	cmp #DIR_LEFT
	bne @flying
	lda #21				; random(-10, 10) tiles beside it
	jsr random_below
.endif
; One that rises: A = its column, 0 to 20
@across:
	sec
	sbc #10
	jsr @tiles
	clc
	adc new_x + 1
	sta new_x + 1
	jsr @high
	sta new_x + 2
	ldx o_1
	bra @known
.ifndef POOLS
@flying:
	lda #15				; random(-7, 7) tiles above or below
	jsr random_below
.endif
; One that flies: A = its row, 0 to 14
@beside:
	sec
	sbc #7
	jsr @tiles
	clc
	adc new_y + 1
	sta new_y + 1
	jsr @high
	sta new_y + 2
	lda o_1
	clc
	adc #8
	tax
@known:	lda f:@directions,x
	sta new_dir
	lda f:@places,x
	tay
	lda #TYPE_LARGE_CLOUD
	jsr make_object
	NEXT_OBJECT

	; @tiles: A tiles in half pixels. Changes: nothing else
@tiles:	.repeat 5
	asl a
	.endrepeat
	rts
	; @high: A = the second and third byte of a place; out: A = its upper word, with its sign. Changes: nothing else
@high:	xba
	and #$00FF
	bit #$0080
	beq :+
	ora #$FF00
:	rts
@directions:				; the original's 0 to 3 rise, 4 to 7 fly
	.word DIR_LEFT, DIR_UP, DIR_RIGHT, DIR_DOWN, 4, 5, 6, 7
; Where in the list a place is looked for from, by the size
@places:
	.word 384, 128, 64, 0, 128, 85, 64, 0
.ifdef POOLS
; Steps since the cloud before, size (0 = the largest), row (0 to 14: -7 to 7 tiles beside the spawner); 0 ends the list. One play of the original, with its own
; random numbers: what it made in the last flight of the best ending. The flight takes 430 steps, always
@flight:
	.byte 17,3, 2,  10,3, 6,   5,2,10,   6,1, 2,  16,3, 6,   6,1, 1
	.byte  9,1, 5,  15,2, 9,  14,1,11,  14,1,12,   4,2,12,   6,2, 8
	.byte 14,3, 9,  16,1, 6,   2,3,13,  11,2,11,   5,1, 4,  14,1, 5
	.byte 12,1, 3,   3,3, 0,   3,1,11,   5,0, 7,   1,1, 2,  14,2, 6
	.byte 12,2,13,   1,0, 9,   7,3,14,   3,2, 1,  16,2, 6,   6,2, 4
	.byte 12,2, 1,   8,1,12,   9,3,12,  15,1, 0,   7,1,10,  14,0,14
	.byte 16,3,11,  15,0, 5,  16,3, 0,  10,3,10,  13,1,13,  10,3, 0
	.byte  9,0,13
	.byte 0
; The same for the smallest clouds that fly in Fall, from one play of the original: those of the rows that can be seen. One of the 41 flies two rows lower than there (the 14th, in row 2
; there): with it some lines of the screen would have more than 34 pieces of sprites beside Balrog, and the console leaves out what is too many. When it goes round there are no more, either.
; A line with size 0 makes nothing: it is there because one byte does not hold more than 255 steps
@fall:
	.byte 27,3, 6,  46,3, 5,  176,3, 3,  43,3, 1,  37,3, 6,  34,3, 1,  170,3, 0,  164,3, 1
	.byte 12,3, 2,  11,3, 3,  17,3, 5,  146,3, 2,  128,3, 3,  59,3, 4,  48,3, 2,  3,3, 3
	.byte 38,3, 2,  22,3, 1,  18,3, 6,  47,3, 6,  68,3, 6,  39,3, 0,  43,3, 5,  15,3, 5
	.byte 25,3, 3,  18,3, 6,  56,3, 4,  45,3, 2,  104,3, 6,  149,3, 6,  86,3, 3,  15,3, 3
	.byte 2,3, 2,  255,0,0,  27,3, 5,  143,3, 0,  98,3, 6,  25,3, 1,  40,3, 0,  9,3, 4,  255,0,0,  86,3, 4
	.byte 22,3, 3
	.byte 0
; The same for the smallest clouds that rise in Fall, from one play of the original. Here the last number is a column, 0 to 20: -10 to 10 tiles beside the spawner.
; The script takes the spawner away after 720 steps, always
@rise:
	.byte 132,3, 5,  5,3,15,  16,3, 0,  29,3, 2,  2,3,16,  30,3, 7,  66,3,15,  1,3, 5
	.byte 55,3,14,  86,3, 5,  6,3,10,  34,3, 9,  51,3, 6,  44,3,14,  50,3,13,  25,3, 9
	.byte 43,3, 0,  22,3, 4,  25,3,15,  28,3,20
	.byte 0
.endif
