; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 294
; NAME block_spawner
; BANK 5
; What throws the blocks (279) ahead of Quote after the fight with the Undead Core (type 294): on his run over the Balcony (room 70) and in Sacred
; Ground B2 (room 81). It has no picture. The original's 0x4619E0. States: 0 waits until Quote is 96 pixels away from the right end of the room, 1 throws,
; a block every 10 to 25 steps.
; With the Booster 2.0 he is fast: then the blocks fall in a wider row, and nearer to him. The original lets it follow him in each step; nobody sees that,
; so its place is worked out only when a block falls. e_timer = steps since the last block, from a number by chance on.
SPAWNER_BEGINS	= POS($C000)
SPAWNER_FAR	= POS($14000)		; no block further to the right than this from the end of the room ...
SPAWNER_SLOW	= POS($C000)		; ahead of him without the Booster 2.0
SPAWNER_SLOW_MIN = POS($2E000)
SPAWNER_SLOW_WIDE = 11			; tiles to each side
SPAWNER_FAST	= POS($8000)
SPAWNER_FAST_MIN = POS($34000)
SPAWNER_FAST_WIDE = 14
SPAWNER_ABOVE	= POS($1C000)
SPAWNER_WAITS	= TIME(24)
BOOSTER_2	= $20			; in p_equipment

	ROUTINE block_spawner
	lda e_state
	beq @waits
	unless_tick @end
	lda e_timer
	cmp #SPAWNER_WAITS
	bcs @block
	inc a
	sta e_timer
@end:	NEXT_OBJECT
@waits:	lda p_x + 1
	clc
	adc #SPAWNER_BEGINS / 256
	cmp map_right
	bcs @end
	inc e_state
	stz e_timer
	NEXT_OBJECT
@block:	lda p_x				; its lowest byte stays his
	sta e_x
	lda p_equipment
	and #BOOSTER_2
	bne @fast
	lda p_x + 1
	clc
	adc #SPAWNER_SLOW / 256
	ldx #2 * SPAWNER_SLOW_WIDE + 1
	ldy #SPAWNER_SLOW_WIDE
	cmp #SPAWNER_SLOW_MIN / 256
	bcs @least
	stz e_x
	lda #SPAWNER_SLOW_MIN / 256
	bra @least
@fast:	lda p_x + 1
	clc
	adc #SPAWNER_FAST / 256
	ldx #2 * SPAWNER_FAST_WIDE + 1
	ldy #SPAWNER_FAST_WIDE
	cmp #SPAWNER_FAST_MIN / 256
	bcs @least
	stz e_x
	lda #SPAWNER_FAST_MIN / 256
; X, Y = how many tiles the row is wide, and how many of them are left of the middle
@least:	sta e_x + 1
	lda map_right
	sec
	sbc #SPAWNER_FAR / 256
	cmp e_x + 1
	beq :+
	bcs @there
:	stz e_x
	sta e_x + 1
@there:	sty o_1
	txa
	jsr random_below		; so many tiles beside it
	sec
	sbc o_1
	.repeat 5
	asl a
	.endrepeat
	clc
	adc e_x + 1
	stz new_x + 2
	sta new_x + 1
	lda e_x
	sep #$20
	.a8
	sta new_x
	rep #$20
	.a16
	lda p_y
	sec
	sbc #.loword(SPAWNER_ABOVE)
	sta new_y
	lda p_y + 2
	sbc #.hiword(SPAWNER_ABOVE)
	sta new_y + 2
	NEW_PLAIN
	lda #11				; small ones 6 of 11 times, to the right
	jsr random_below
	and #1
	sta new_dir
	MAKE TYPE_FALLING_BLOCK
	lda #TIME(15) + 1
	jsr random_below
	sta e_timer
	NEXT_OBJECT
