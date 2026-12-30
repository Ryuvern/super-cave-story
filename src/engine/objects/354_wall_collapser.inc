; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 354
; NAME wall_collapser
; BANK 7
; SPRITES 0
; Collapsing wall (type 354), unseen, two of them in the Seal Chamber (room 92): in the best ending the walls close in. A script starts it (state 10), and
; then a column of 20 blocks falls every 101 steps. Its hit box is a whole column high: the wall hurts for 127. The original's 0x46E110. States: 0 stands,
; 10 begins, 11 counts.
; e_timer = steps since the last column.
WALL_COLUMN	= POS($2000)
WALL_HIGH	= 20			; blocks
WALL_WAITS	= TIME(101)
WALL_BOX	= 280			; so many pixels below its place

	OWN_FIELDS
	OWN "collapser_boxed", 2	; its hit box is set

	ROUTINE wall_collapser
	lda e_state
	beq @stands
	cmp #11
	bne @others
@counts:
	unless_tick @end
	lda e_timer
	inc a
	sta e_timer
	cmp #WALL_WAITS
	bcs @falls
@end:	NEXT_OBJECT
@stands:
	lda e_collapser_boxed
	bne @end
	inc e_collapser_boxed
	lda #6
	sta t_1
	sta t_3
	lda #8
	sta t_2
	lda #WALL_BOX
	sta t_4
	THIS_HANDLE
	jsr object_hit_box
	NEXT_OBJECT

@others:
	cmp #10
	bne @end
	inc a
	sta e_state
	stz e_timer
	lda e_dir			; one column back, because each fall begins with one forward
	eor #DIR_LEFT
	jsr @column
	bra @counts

; A column falls: it moves on, and the tiles of its new column become block 109
@falls:	stz e_timer
	QUAKE 20
	SOUND SOUND_QUAKE
	SOUND SOUND_BREAK
	lda e_dir
	jsr @column
	lda e_x + 1
	.repeat 5
	lsr a
	.endrepeat
	tax
	lda e_y + 1
	.repeat 5
	lsr a
	.endrepeat
	tay
	lda #WALL_HIGH
	sta t_4
	lda #109
	jsr change_column		; from above, each with its clouds
	NEXT_OBJECT

; @column: its place moves one column to the side A. Changes A, e_x
@column:
	cmp #DIR_LEFT
	beq @one_left
	lda e_x
	clc
	adc #WALL_COLUMN
	sta e_x
	bcc @moved_column
	inc e_x + 2
	rts
@one_left:
	lda e_x
	sec
	sbc #WALL_COLUMN
	sta e_x
	bcs @moved_column
	dec e_x + 2
@moved_column:
	rts
