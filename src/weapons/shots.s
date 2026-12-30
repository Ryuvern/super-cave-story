; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The list of shots: making them, taking them away, their marks. The living shots are chained in the order of their places, as the
; original walks through them. A new one takes the first free place, so the one before it is always its neighbour.
;
; SA-1, A and X 16 bits, DB = 0. All but weapons_start and shot_make want the window at SHOT_BLOCK. D is not used and stays, so an act can call them
; with its own page. A shot is its address in the window, in Y.
.include "shot.inc"
.segment "ENGINE"

; weapons_start: a room begins: no shots, effects and numbers. The counters of the guns stay, as in the original. Changes A, X; the window shows
; SHOT_BLOCK afterwards.
weapons_start:
	lda #SHOT_BLOCK
	sta BMAP
	jsr shots_clear
	jsr effects_clear
	ldx #15 * SLOT_SIZE
:	stz a:NUMBERS_AT,x		; its owner
	txa
	sec
	sbc #SLOT_SIZE
	tax
	bpl :-
	stz a:number_count
	stz a:objects_killed
	.if STEPS <> 50
	lda #SHOT_CLOCKS & -SHOT_CLOCKS
	sta a:shots_still
	sta a:shots_born
	stz a:held_weapon
	stz a:shots_ahead
	.endif
	rts

; shots_clear: 0x403D80: no shots, no marks. The window has to show SHOT_BLOCK. Changes A, X
shots_clear:
	ldx #6
:	stz a:shots_used,x
	stz a:shots_need,x
	dex
	dex
	bpl :-
	ldx #30
:	stz a:shots_of,x
	dex
	dex
	bpl :-
	ldx #15 * SLOT_SIZE
:	.repeat 4, W
	stz a:MARKS_X + 2 * W,x
	stz a:MARKS_Y + 2 * W,x
	.endrepeat
	txa
	sec
	sbc #SLOT_SIZE
	tax
	bpl :-
	stz a:shots_all
	lda #SHOT_HEAD
	sta a:SHOT_HEAD + sh_link
	sta a:SHOT_HEAD + sh_prev
	sta a:SHOT_HEAD + sh_next
	lda #8 * DO_LAST
	sta a:SHOT_HEAD + sh_go
	rts

; A = number of the lowest bit that is set in A (not 0), Y = changed
.macro LOWEST_BIT
	.local @upper, @done
	tay
	and #$00FF
	beq @upper
	tay
	lda a:low_near,y
	and #$00FF
	bra @done
@upper:	tya
	xba
	and #$00FF
	tay
	lda a:low_near,y
	and #$00FF
	ora #8
@done:
.endmacro

; shot_make: shot_new for the other parts of the game: the window may show anything, and shows SHOT_BLOCK afterwards
shot_make:
	pha
	lda #SHOT_BLOCK
	sta BMAP
	pla
; shot_new: a shot of type A in direction X at new_x, new_y. It is tested against walls and objects from the next step on.
; Out:     C = 0, Y = its address; C = 1: no place.
; Changes: A, X, w_1, w_2, new_type, new_dir, shots_few. Without a place: A, X, new_type, new_dir.
; Keeps:   D, new_x, new_y.
shot_new:
	sta new_type
	stx new_dir
	jsl sprites_weapon		; are its pictures in sprite memory? 36 cycles
	ldx #0
	.repeat 4, W
	lda a:shots_used + 2 * W
	inc a
	bne @word
	inx
	inx
	.endrepeat
	sec
	rts
@word:	; X = 2 * number of the word, A = the word + 1
	ora a:shots_used,x
	tay
	eor a:shots_used,x
	sta w_1				; the lowest bit that was 0
	tya
	sta a:shots_used,x
	lda a:shots_need,x
	ora w_1
	sta a:shots_need,x
	inc a:shots_all
	; The address from its place: 16 for each word and the bit's number
	lda w_1
	LOWEST_BIT
	sta w_2
	txa
	asl a
	asl a
	asl a
	ora w_2				; its place
	xba
	lsr a
	lsr a
	clc
	adc #SHOT_AT
	tay
	lda w_1
	sta a:sh_bit,y
	txa
	sta a:sh_word,y
	; Its type's numbers
	lda new_type
	sta a:sh_type,y
	xba
	lsr a
	lsr a
	lsr a
	tax
	.repeat 7, N
	lda f:shot_data + 2 * N,x
	sta a:sh_bits + 2 * N,y		; bits, damage, hits, enemy_x, enemy_y, block_x, block_y
	.endrepeat
	.if STEPS <> 50
	lda a:sh_bits,y
	ora a:shots_born
	sta a:sh_bits,y
	.endif
	lda f:shot_data + SD_WEAPON,x
	tax
	inc a:shots_of,x
	lda #0
	sta a:sh_xspeed,y
	sta a:sh_yspeed,y
	sta a:sh_touch,y
	sta a:sh_frame,y
	sta a:sh_timer,y
	sta a:sh_count,y
	sta a:sh_picture,y
	lda new_dir
	sta a:sh_dir,y
	lda new_x
	sta a:sh_x,y
	lda new_x + 2
	sta a:sh_x + 2,y
	lda new_y
	sta a:sh_y,y
	lda new_y + 2
	sta a:sh_y + 2,y
	lda a:shot_clock
	clc
	adc #$4000
	sta a:sh_end,y
	jsr marks_all
	; Into the chain, behind its neighbour
	tya
	and #SHOT_SIZE * 3
	lsr a
	lsr a
	lsr a
	lsr a
	lsr a
	.assert DO_FIRST = 0, error
	sta w_1				; its own entry for the one before
	tya
	ldx #SHOT_HEAD
	cmp #SHOT_AT
	beq @neighbour
	sbc #SHOT_SIZE			; C is set
	tax
@neighbour:
	txa
	sta a:sh_prev,y
	lda a:sh_link,x
	sta a:sh_link,y
	lda a:sh_go,x
	sta a:sh_go,y
	lda w_1
	sta a:sh_go,x
	lda a:sh_next,x
	sta a:sh_next,y
	tya
	sta a:sh_next,x
	and #$FF00
	sta a:sh_link,x
	ldx a:sh_next,y
	tya
	sta a:sh_prev,x
	clc
	rts

; shot_unlink: shot Y is gone, at once, as the original's "alive = 0". Its own link stays good for a walk that stands on it. Keeps Y and D. Changes
; A, X, w_1, w_2.
shot_unlink:
	jsr unmark
	ldx a:sh_prev,y
	lda a:sh_link,y
	sta a:sh_link,x
	lda a:sh_go,y
	sta a:sh_go,x
	lda a:sh_next,y
	sta a:sh_next,x
	tax
	lda a:sh_prev,y
	sta a:sh_prev,x
	dec a:shots_all
	ldx a:sh_word,y
	lda a:sh_bit,y
	eor #$FFFF
	sta w_1
	and a:shots_used,x
	sta a:shots_used,x
	lda a:shots_need,x
	and w_1
	sta a:shots_need,x
	lda a:sh_type,y
	xba
	lsr a
	lsr a
	lsr a
	tax
	lda f:shot_data + SD_WEAPON,x
	tax
	dec a:shots_of,x
	.if STEPS <> 50
	; When may the gun fire the next one? In the original's step after its end. Where the clock of 50 has stood still since the shot was fired and its own has not,
	; the shot is a step ahead of it: then its place is free one frame later
	lda a:sh_bits,y
	and a:shots_ahead
	beq @free
	cpx a:held_weapon
	beq @more
	stx a:held_weapon
	stz a:held_more
@free:	rts
@more:	inc a:held_more
	.endif
	rts

; shot_set_act: from the next walk on shot Y does A (8 * DO_...). Keeps Y, D. Changes A, X, w_1.
shot_set_act:
	sta w_1
	ldx a:sh_prev,y			; its entry stands there
	lda a:sh_go,x
	and #6
	ora w_1
	sta a:sh_go,x
	rts

; ---------------------------------------------------------------- marks
; For each column and each row of 32 pixels, modulo 512, a bit for each shot that could touch an object there: its cell and those
; beside it. That is right for objects of up to 24 pixels to each side and shots of up to 8; larger shots mark more (SD_REACH).

; marks_all: shot Y gets its marks and its cells. Keeps Y, D. Changes A, X, w_1, w_2.
marks_all:
	stz shots_few			; whoever is near to it: nobody knows
marks_again:				; the same, but near_list stays
	lda a:sh_x + 1,y
	and #$FFC0
	sta a:sh_cell_x,y
	lda a:sh_y + 1,y
	and #$FFC0
	sta a:sh_cell_y,y
	jsr reach_of_y
	beq @narrow
	jmp @wide
@narrow:
	lda a:sh_cell_x,y
	sec
	sbc #SLOT_SIZE
	.repeat 3
	and #MARK_CELLS
	ora a:sh_word,y
	tax
	lda a:MARKS_X,x
	ora a:sh_bit,y
	sta a:MARKS_X,x
	txa
	clc
	adc #SLOT_SIZE
	.endrepeat
	lda a:sh_cell_y,y
	sec
	sbc #SLOT_SIZE
	.repeat 3
	and #MARK_CELLS
	ora a:sh_word,y
	tax
	lda a:MARKS_Y,x
	ora a:sh_bit,y
	sta a:MARKS_Y,x
	txa
	clc
	adc #SLOT_SIZE
	.endrepeat
	rts
@wide:	; A = how many cells to each side
	asl a
	sta w_1
	lda a:sh_cell_x,y
	jsr first_wide
	ldx w_1
@x:	phx
	and #MARK_CELLS
	ora a:sh_word,y
	tax
	lda a:MARKS_X,x
	ora a:sh_bit,y
	sta a:MARKS_X,x
	txa
	clc
	adc #SLOT_SIZE
	plx
	dex
	bpl @x
	lda a:sh_cell_y,y
	jsr first_wide
	ldx w_1
@y:	phx
	and #MARK_CELLS
	ora a:sh_word,y
	tax
	lda a:MARKS_Y,x
	ora a:sh_bit,y
	sta a:MARKS_Y,x
	txa
	clc
	adc #SLOT_SIZE
	plx
	dex
	bpl @y
	rts

; unmark: all of that taken back, from the cells that marks_all has noted in the shot. Keeps Y, D, w_1. Changes A, X, w_2.
unmark:
	lda a:sh_bit,y
	eor #$FFFF
	sta w_2
	jsr reach_of_y
	beq @narrow
	jmp @wide
@narrow:
	lda a:sh_cell_x,y
	sec
	sbc #SLOT_SIZE
	.repeat 3
	and #MARK_CELLS
	ora a:sh_word,y
	tax
	lda a:MARKS_X,x
	and w_2
	sta a:MARKS_X,x
	txa
	clc
	adc #SLOT_SIZE
	.endrepeat
	lda a:sh_cell_y,y
	sec
	sbc #SLOT_SIZE
	.repeat 3
	and #MARK_CELLS
	ora a:sh_word,y
	tax
	lda a:MARKS_Y,x
	and w_2
	sta a:MARKS_Y,x
	txa
	clc
	adc #SLOT_SIZE
	.endrepeat
	rts
@wide:	; Simply everywhere, 560 cycles: a missile that hit something ends three of its blast in one step
	ldx a:sh_word,y
	.repeat 16, N
	lda a:MARKS_X + N * SLOT_SIZE,x
	and w_2
	sta a:MARKS_X + N * SLOT_SIZE,x
	lda a:MARKS_Y + N * SLOT_SIZE,x
	and w_2
	sta a:MARKS_Y + N * SLOT_SIZE,x
	.endrepeat
	rts

; reach_of_y: A = how many cells to each side the marks of shot Y go (SD_REACH), or A = 0 and Z = 1: the usual one. Changes X = 32 * its type, its
; row in shot_data
reach_of_y:
	lda a:sh_type,y
	xba
	lsr a
	lsr a
	lsr a
	tax
	lda f:shot_data + SD_REACH,x
	rts
; first_wide: A = cell of the shot -> the first cell of its marks, for a reach of w_1 / 2 cells. Changes w_2. Keeps X, Y
first_wide:
	pha
	lda w_1
	xba
	lsr a
	lsr a
	lsr a				; 64 for each 2 / 2
	sta w_2
	pla
	sec
	sbc w_2
	rts

.segment "NEAR_DATA"
; 1 << n
bit_near:
.repeat 16, N
	.word 1 << N
.endrepeat
; Number of the lowest bit of a byte
low_near:
.repeat 256, N
	.if N & 1
	.byte 0
	.elseif N & 2
	.byte 1
	.elseif N & 4
	.byte 2
	.elseif N & 8
	.byte 3
	.elseif N & 16
	.byte 4
	.elseif N & 32
	.byte 5
	.elseif N & 64
	.byte 6
	.else
	.byte 7
	.endif
.endrepeat
