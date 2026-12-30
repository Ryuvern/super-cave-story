; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The walls for an object of 2 x 2 tiles in the room, at most 8 pixels to each side from its middle, whatever the tiles are: blocks, slopes,
; water, currents. The same tests as in cells.s, written out for each of the four tiles without those that cannot come true there: the
; middle of the object is right of and below the middle of the first tile and left of and above that of the last one. Part of cells.s.
;
; mixed_tiles. In: w_index = first tile in WALL_MAP, w_x, w_y = the object's place from the middle of the first tile on (0 to TILE), w_back,
; w_upper, w_lower, w_bits, w_yspeed. Out: C = 1: it left the 2 x 2 tiles on the way, nothing holds, walls_cells has to do it. C = 0:
; w_x, w_y = where it is now, w_yspeed, w_touch; w_masks = 0 for each tile that is nothing for this object (after.s sets w_all = $FFFF for that).
; Called with jsl, SA-1, 16 bits, DB = 0, any D. Changes A, X, Y.

MIXED_X_1	= 8 * PIXEL	; where the second column begins, from the middle of the first tile on

.macro TOUCH_BITS bits
	lda #.loword(bits)
	tsb w_touch
.endmacro
; Goes to `no` unless 0 < side - from < 8 pixels, side = w_x - w_back and so on in A
.macro IN_EDGE from, no
	sec
	sbc #(from) + 1
	cmp #8 * PIXEL - 1
	bcs no
.endmacro
; Is it nearer than this many pixels to the edge of the tile in this direction? column, row: 0 or 1
.macro NEAR_X column, pixels, no
	.if (column) = 0
	lda w_back
	clc
	adc #(pixels) * PIXEL - 1
	cmp w_x
	bcc no
	.else
	lda w_x
	clc
	adc w_back
	cmp #(16 - (pixels)) * PIXEL + 1
	bcc no
	.endif
.endmacro
.macro NEAR_Y row, pixels, no
	.if (row) = 0
	lda w_upper
	clc
	adc #(pixels) * PIXEL - 1
	cmp w_y
	bcc no
	.else
	lda w_y
	clc
	adc w_lower
	cmp #(16 - (pixels)) * PIXEL + 1
	bcc no
	.endif
.endmacro

; The tests of a block, of water and of a slope, as `block`, `water` and slope_* of cells.s have them
.macro MIXED_BLOCK column, row
	.local @no_side, @done
	NEAR_Y row, 5, @no_side
	.if (column) = 0
	lda w_x				; a wall on its left
	sec
	sbc w_back
	dec a
	cmp #8 * PIXEL - 1
	bcs @no_side
	lda w_back
	clc
	adc #8 * PIXEL
	sta w_x
	TOUCH_BITS TOUCH_LEFT
	.else
	lda w_x				; a wall on its right
	clc
	adc w_back
	IN_EDGE 8 * PIXEL, @no_side
	lda #8 * PIXEL
	sec
	sbc w_back
	sta w_x
	TOUCH_BITS TOUCH_RIGHT
	.endif
@no_side:
	NEAR_X column, 5, @done
	.if (row) = 0
	lda w_y				; a ceiling
	sec
	sbc w_upper
	dec a
	cmp #8 * PIXEL - 1
	bcs @done
	lda w_upper
	clc
	adc #8 * PIXEL
	sta w_y
	stz w_yspeed
	TOUCH_BITS TOUCH_UP
	.else
	lda w_y
	clc
	adc w_lower
	IN_EDGE 8 * PIXEL, @done
	lda #8 * PIXEL			; a floor
	sec
	sbc w_lower
	sta w_y
	stz w_yspeed
	TOUCH_BITS TOUCH_FLOOR
	.endif
@done:
.endmacro

.macro MIXED_WATER column, row
	.local @no
	NEAR_X column, 6, @no
	NEAR_Y row, 6, @no
	TOUCH_BITS TOUCH_WATER
@no:
.endmacro

; A = the surface of a slope under or above its middle, less what the constant holds; `no` when its middle is not in this column.
; way = 1: its y grows with x, so on the screen it goes down to the right. wide: it begins at its left edge itself
.macro ALONG column, way, wide, constant, no
	lda w_x
	.if (column) = 0
	cmp #MIXED_X_1
	bcs no
	lsr a
	.if (way) = 0
	eor #$FFFF
	sec
	.else
	clc
	.endif
	.else
	.if wide
	cmp #MIXED_X_1
	.else
	cmp #MIXED_X_1 + 1
	.endif
	bcc no
	lda #16 * PIXEL			; the half of a distance to the left, rounded towards 0
	sec
	sbc w_x
	lsr a
	.if (way) = 0
	clc
	.else
	eor #$FFFF
	sec
	.endif
	.endif
	adc #.loword(constant)
.endmacro
; Ground: y goes up to the surface less w_lower
.macro MIXED_GROUND column, row, way, wide, offset, bits
	.local @no, @up, @there
	ALONG column, way, wide, 16 * PIXEL * (row) + (offset), @no
	sec				; A = the y that it would get
	sbc w_lower
	.if (row) = 0
	bmi @up
	cmp w_y
	bcs @no
	tay
	NEAR_Y 0, 8, @no
	bra @there
@up:	NEAR_Y 0, 8, @no
	jmp mixed_leaves
@there:	sty w_y
	.else
	cmp w_y				; never below 0 here
	bcs @no
	sta w_y
	.endif
	lda w_yspeed			; only one that falls stops
	bmi :+
	stz w_yspeed
:	TOUCH_BITS bits
@no:
.endmacro
; A ceiling: y goes down to the surface and w_upper
.macro MIXED_CEILING column, row, way, offset
	.local @no
	ALONG column, way, 0, 16 * PIXEL * (row) + (offset), @no
	clc				; A = the y that it would get
	adc w_upper
	bmi @no
	cmp w_y
	bcc @no
	beq @no
	.if (row) = 1
	tay
	NEAR_Y 1, 8, @no
	cpy #16 * PIXEL + 1
	bcc :+
	jmp mixed_leaves
:	sty w_y
	.else
	sta w_y
	.endif
	lda w_yspeed			; only one that rises stops
	bpl :+
	stz w_yspeed
:	TOUCH_BITS TOUCH_UP
@no:
.endmacro
.macro MIXED_SLOPE number, column, row
	.if (number) = 0
	MIXED_CEILING column, row, 0, 4 * PIXEL
	.elseif (number) = 1
	MIXED_CEILING column, row, 0, -4 * PIXEL
	.elseif (number) = 2
	MIXED_CEILING column, row, 1, -4 * PIXEL
	.elseif (number) = 3
	MIXED_CEILING column, row, 1, 4 * PIXEL
	.elseif (number) = 4
	MIXED_GROUND column, row, 1, 0, -4 * PIXEL, TOUCH_RISING
	.elseif (number) = 5
	MIXED_GROUND column, row, 1, 1, 4 * PIXEL, TOUCH_RISING
	.elseif (number) = 6
	MIXED_GROUND column, row, 0, 0, 4 * PIXEL, TOUCH_FALLING
	.else
	MIXED_GROUND column, row, 0, 0, -4 * PIXEL, TOUCH_FALLING
	.endif
.endmacro

; One of the four tiles: nothing or a plain block here, the rest in MIXED_REST, because branches do not reach over all of it
.macro MIXED_TILE column, row
	CELL .set (column) + 2 * (row)
	.if CELL
	ldx w_index
	.endif
	.if row
	txa
	clc
	adc map_pitch
	tax
	.endif
	lda f:WALL_MAP + (column),x	; the tile, its class, and the way to its test
	and #$00FF
	sta w_masks + 2 * CELL
	beq .ident(.sprintf("mixed_next_%d", CELL))
	tax
	lda f:class_of,x
	and #$00FF
	tax
	jmp (.loword(.ident(.sprintf("mixed_tests_%d", CELL))),x)
.ident(.sprintf("mixed_block_%d", CELL)):
	MIXED_BLOCK column, row
.ident(.sprintf("mixed_next_%d", CELL)):
.endmacro
; All else that one of the four tiles can be, with a table by class_of
.macro MIXED_REST column, row
	CELL .set (column) + 2 * (row)
.ident(.sprintf("mixed_tests_%d", CELL)):				; as `tests` in cells.s
	.addr .loword(.ident(.sprintf("mixed_nothing_%d", CELL))), .loword(.ident(.sprintf("mixed_block_%d", CELL))), .loword(.ident(.sprintf("mixed_block_44_%d", CELL))), .loword(.ident(.sprintf("mixed_water_%d", CELL))), .loword(.ident(.sprintf("mixed_block_water_%d", CELL)))
	.repeat 2, W
	.repeat 8, N
	.addr .loword(.ident(.sprintf("mixed_%d_%d_%d", W, N, CELL)))
	.endrepeat
	.endrepeat
	.repeat 2, W
	.repeat 4, N
	.addr .loword(.ident(.sprintf("mixed_current_%d_%d_%d", W, N, CELL)))
	.endrepeat
	.endrepeat
.ident(.sprintf("mixed_block_44_%d", CELL)):
	lda w_bits
	and #BIT_PASS_44
	bne .ident(.sprintf("mixed_nothing_%d", CELL))
	jmp .ident(.sprintf("mixed_block_%d", CELL))
.ident(.sprintf("mixed_nothing_%d", CELL)):
	stz w_masks + 2 * CELL
	jmp .ident(.sprintf("mixed_next_%d", CELL))
.ident(.sprintf("mixed_block_water_%d", CELL)):
	MIXED_BLOCK column, row
.ident(.sprintf("mixed_water_%d", CELL)):
	MIXED_WATER column, row
	jmp .ident(.sprintf("mixed_next_%d", CELL))
	.repeat 2, W
	.repeat 8, N
.ident(.sprintf("mixed_%d_%d_%d", W, N, CELL)):
	MIXED_SLOPE N, column, row
	.if W
	jmp .ident(.sprintf("mixed_water_%d", CELL))
	.else
	jmp .ident(.sprintf("mixed_next_%d", CELL))
	.endif
	.endrepeat
	.endrepeat
	.repeat 2, W
	.repeat 4, N
.ident(.sprintf("mixed_current_%d_%d_%d", W, N, CELL)):
	TOUCH_BITS (TOUCH_CURRENT << N) | (W * TOUCH_WATER)
	jmp .ident(.sprintf("mixed_next_%d", CELL))
	.endrepeat
	.endrepeat
.endmacro

mixed_tiles:
	stz w_touch
	ldx w_index
	MIXED_TILE 0, 0
	MIXED_TILE 1, 0
	MIXED_TILE 0, 1
	MIXED_TILE 1, 1
	clc
	rtl
; A test has moved the object out of the tiles for which all this holds
mixed_leaves:
	sec
	rtl
	MIXED_REST 0, 0
	MIXED_REST 1, 0
	MIXED_REST 0, 1
	MIXED_REST 1, 1

; ---- The same for 3 x 3 tiles ----
; The middle of the object is 8 to 24 pixels right of and below the middle of the first tile, so it is right of that column, left of the
; last one and up to 8 pixels to both sides of the one between. It has at least 4 pixels to each side: a tile of the column (row) in the
; middle always counts there. Where a push would take it out of those 8 to 24 pixels, mixed_leaves. w_x, w_y = its place from the middle of the first
; tile on (LOW to HIGH).
LOW	= 8 * PIXEL
HIGH	= 24 * PIXEL
; Nearer than this many pixels to the edge of a tile of column (row) 0 or 2? For 1 it always is
.macro BIG_NEAR which, place, before, behind, pixels, no
	.if (which) = 0
	lda before
	clc
	adc #(pixels) * PIXEL - 1
	cmp place
	bcc no
	.elseif (which) = 2
	lda place
	clc
	adc behind
	cmp #(32 - (pixels)) * PIXEL + 1
	bcc no
	.endif
.endmacro
; The two sides of a block, in x or in y. fast = 1: this push ends its speed
.macro BIG_SIDES which, place, before, behind, touch_before, touch_behind, fast, no
	.local @other, @leaves
	.if (which) = 0
	lda place			; is its near side in the half of the tile that it can touch?
	sec
	sbc before
	dec a
	cmp #8 * PIXEL - 1
	bcs no
	lda before			; beside the block, if that is still in these tiles
	clc
	adc #8 * PIXEL
	cmp #HIGH + 1
	bcs @leaves
	sta place
	.if fast
	stz w_yspeed
	.endif
	TOUCH_BITS touch_before
	bra no
@leaves:
	jmp mixed_leaves
	.elseif (which) = 2
	lda place			; the same with its other side
	clc
	adc behind
	IN_EDGE 24 * PIXEL, no
	lda #24 * PIXEL
	sec
	sbc behind
	sta place
	.if fast
	stz w_yspeed
	.endif
	TOUCH_BITS touch_behind
	.else				; its middle is in the block's own column
	lda place			; a push from here would always take it out of these tiles
	sec
	sbc before
	IN_EDGE 16 * PIXEL, @other
@leaves:
	jmp mixed_leaves
@other:	lda place
	clc
	adc behind
	IN_EDGE 8 * PIXEL, no
	bra @leaves
	.endif
.endmacro
; The tests of a block, of water and of a slope for the 3 x 3 tiles
.macro BIG_BLOCK column, row
	.local @no_side, @done
	BIG_NEAR row, w_y, w_upper, w_lower, 5, @no_side
	BIG_SIDES column, w_x, w_back, w_back, TOUCH_LEFT, TOUCH_RIGHT, 0, @no_side
@no_side:
	BIG_NEAR column, w_x, w_back, w_back, 5, @done
	BIG_SIDES row, w_y, w_upper, w_lower, TOUCH_UP, TOUCH_FLOOR, 1, @done
@done:
.endmacro
.macro BIG_WATER column, row
	.local @no
	BIG_NEAR column, w_x, w_back, w_back, 6, @no
	BIG_NEAR row, w_y, w_upper, w_lower, 6, @no
	TOUCH_BITS TOUCH_WATER
@no:
.endmacro
; As ALONG, for the column in the middle
.macro BIG_ALONG way, wide, constant, no
	.local @plus
	lda w_x
	.if wide
	cmp #LOW
	.else
	cmp #LOW + 1
	.endif
	bcc no
	sec
	sbc #16 * PIXEL
	cmp #8 * PIXEL
	beq no
	cmp #$8000
	bcc @plus
	inc a				; rounded towards 0
@plus:	cmp #$8000
	ror a
	.if way
	clc
	.else
	eor #$FFFF
	sec
	.endif
	adc #.loword(constant)
.endmacro
.macro BIG_GROUND row, way, wide, offset, bits
	.local @no, @leaves
	BIG_ALONG way, wide, 16 * PIXEL * (row) + (offset), @no
	.if (row) = 0
	BIG_NEAR 0, w_y, w_upper, w_lower, 8, @no
	bra @leaves
	.else
	sec
	sbc w_lower
	.if (row) = 1
	bmi @leaves			; w_y is at least LOW
	.endif
	cmp w_y
	bcs @no
	cmp #LOW
	bcc @leaves
	sta w_y
	lda w_yspeed			; only one that falls stops
	bmi :+
	stz w_yspeed
:	TOUCH_BITS bits
	bra @no
	.endif
@leaves:
	jmp mixed_leaves
@no:
.endmacro
.macro BIG_CEILING row, way, offset
	.local @no, @leaves
	BIG_ALONG way, 0, 16 * PIXEL * (row) + (offset), @no
	.if (row) = 2
	BIG_NEAR 2, w_y, w_upper, w_lower, 8, @no
	.else
	clc
	adc w_upper
	bmi @no
	cmp w_y
	bcc @no
	beq @no
	cmp #HIGH + 1
	bcs @leaves
	sta w_y
	lda w_yspeed			; only one that rises stops
	bpl :+
	stz w_yspeed
:	TOUCH_BITS TOUCH_UP
	bra @no
	.endif
@leaves:
	jmp mixed_leaves
@no:
.endmacro
.macro BIG_SLOPE number, column, row
	.local @no
	.if (column) = 0		; it ends where the object begins
	.elseif (column) = 2
	.if (number) = 5		; this one begins at its left edge itself
	lda w_x
	cmp #HIGH
	bcc @no
	jmp mixed_leaves
@no:
	.endif
	.elseif (number) = 0
	BIG_CEILING row, 0, 4 * PIXEL
	.elseif (number) = 1
	BIG_CEILING row, 0, -4 * PIXEL
	.elseif (number) = 2
	BIG_CEILING row, 1, -4 * PIXEL
	.elseif (number) = 3
	BIG_CEILING row, 1, 4 * PIXEL
	.elseif (number) = 4
	BIG_GROUND row, 1, 0, -4 * PIXEL, TOUCH_RISING
	.elseif (number) = 5
	BIG_GROUND row, 1, 1, 4 * PIXEL, TOUCH_RISING
	.elseif (number) = 6
	BIG_GROUND row, 0, 0, 4 * PIXEL, TOUCH_FALLING
	.else
	BIG_GROUND row, 0, 0, -4 * PIXEL, TOUCH_FALLING
	.endif
.endmacro
.macro BIG_TILE cell, column, row
	.if (row) = 0
	ldx w_index
	.elseif (row) = 1
	ldx w_cell			; the row in the middle
	.else
	ldx w_column			; the last one
	.endif
	lda f:WALL_MAP + (column),x
	and #$00FF
	sta w_masks + 2 * (cell)
	beq .ident(.sprintf("big_next_%d", cell))
	tax
	lda f:class_of,x
	and #$00FF
	tax
	jmp (.loword(.ident(.sprintf("big_tests_%d", cell))),x)
.ident(.sprintf("big_next_%d", cell)):
.endmacro
.macro BIG_REST cell, column, row
.ident(.sprintf("big_tests_%d", cell)):
	.addr .loword(.ident(.sprintf("big_nothing_%d", cell))), .loword(.ident(.sprintf("big_block_%d", cell))), .loword(.ident(.sprintf("big_block_44_%d", cell)))
	.addr .loword(.ident(.sprintf("big_water_%d", cell))), .loword(.ident(.sprintf("big_block_water_%d", cell)))
	.repeat 2, W
	.repeat 8, N
	.addr .loword(.ident(.sprintf("big_%d_%d_%d", W, N, cell)))
	.endrepeat
	.endrepeat
	.repeat 2, W
	.repeat 4, N
	.addr .loword(.ident(.sprintf("big_current_%d_%d_%d", W, N, cell)))
	.endrepeat
	.endrepeat
.ident(.sprintf("big_block_44_%d", cell)):
	lda w_bits
	and #BIT_PASS_44
	beq .ident(.sprintf("big_block_%d", cell))
.ident(.sprintf("big_nothing_%d", cell)):
	stz w_masks + 2 * (cell)
	jmp .ident(.sprintf("big_next_%d", cell))
.ident(.sprintf("big_block_%d", cell)):
	BIG_BLOCK column, row
	jmp .ident(.sprintf("big_next_%d", cell))
.ident(.sprintf("big_block_water_%d", cell)):
	BIG_BLOCK column, row
.ident(.sprintf("big_water_%d", cell)):
	BIG_WATER column, row
	jmp .ident(.sprintf("big_next_%d", cell))
	.repeat 2, W
	.repeat 8, N
.ident(.sprintf("big_%d_%d_%d", W, N, cell)):
	BIG_SLOPE N, column, row
	.if W
	jmp .ident(.sprintf("big_water_%d", cell))
	.else
	.if (column) = 1		; for free_3_slopes
	lda #2 * N + 2
	sta w_slopes + 2 * (row)
	.else				; no place in these tiles where it counts
	stz w_masks + 2 * (cell)
	.endif
	jmp .ident(.sprintf("big_next_%d", cell))
	.endif
	.endrepeat
	.endrepeat
	.repeat 2, W
	.repeat 4, N
.ident(.sprintf("big_current_%d_%d_%d", W, N, cell)):
	TOUCH_BITS (TOUCH_CURRENT << N) | (W * TOUCH_WATER)
	jmp .ident(.sprintf("big_next_%d", cell))
	.endrepeat
	.endrepeat
.endmacro

; mixed_big: as mixed_tiles, called with jsl. In: w_index, w_x, w_y (LOW to HIGH), w_back, w_upper, w_lower, w_bits, w_yspeed. Out: as there, and
; w_slopes = the slope in each row of the middle column, for free_3_slopes; one under water is not noted there. Keeps Y. Changes A, X, w_cell, w_column
mixed_big:
	stz w_touch
	stz w_slopes
	stz w_slopes + 2
	stz w_slopes + 4
	lda w_index			; the first tiles of the two other rows
	clc
	adc map_pitch
	sta w_cell
	adc map_pitch
	sta w_column
	BIG_TILE 0, 0, 0
	BIG_TILE 1, 1, 0
	BIG_TILE 2, 0, 1
	BIG_TILE 3, 1, 1
	BIG_TILE 4, 2, 0
	BIG_TILE 5, 2, 1
	BIG_TILE 6, 2, 2
	BIG_TILE 7, 0, 2
	BIG_TILE 8, 1, 2
	clc
	rtl
	BIG_REST 0, 0, 0
	BIG_REST 1, 1, 0
	BIG_REST 2, 0, 1
	BIG_REST 3, 1, 1
	BIG_REST 4, 2, 0
	BIG_REST 5, 2, 1
	BIG_REST 6, 2, 2
	BIG_REST 7, 0, 2
	BIG_REST 8, 1, 2

; free_3_slopes: free_3 for an object that has slopes in the column in the middle (w_slopes) and touches nothing. In: as free_3 behind mixed_big, X =
; its speed to the sides. A slope asks only for the middle of the object, so for them the box gets SLOPE_AHEAD of room in that direction, and in y as
; much as the surface leaves at the worse end of it. Called with jsl. Out: as free_3. Changes A, X, Y, slope_*, w_masks of these slopes, w_dy, and
; what free_3 changes.
SLOPE_AHEAD	= 8 * PIXEL
slope_from	= w_left		; the room in x, from the middle of the first tile on, as w_x. Whole half pixels
slope_to	= w_right
slope_top	= w_top			; ... and what the slopes leave in y: from here
slope_bottom	= w_bottom		; to before here
free_3_slopes:
	lda w_x				; the room in x, not beyond LOW and HIGH
	and #$FF00
	cpx #0
	beq @one
	bmi @to_the_left
	sta slope_from
	clc
	adc #SLOPE_AHEAD + 256
	bra @end
@to_the_left:
	clc
	adc #256
	sta slope_to			; w_x is below HIGH
	sec
	sbc #SLOPE_AHEAD + 256
	bcc @most
	cmp #LOW
	bcs @from
@most:	lda #LOW
@from:	sta slope_from
	bra @look
@one:	sta slope_from
	clc
	adc #256
@end:	cmp #HIGH
	bcc :+
	lda #HIGH
:	sta slope_to
@look:	lda #LOW			; the room in y: all of it, and each slope takes its part away
	sta slope_top
	lda #HIGH
	sta slope_bottom
	ldx w_slopes
	beq :+
	stz w_masks + 2 * 1		; free_3 looks at the rest
	ldy #0
	jsr slope_leaves
	bcs @no_2
:	ldx w_slopes + 2
	beq :+
	stz w_masks + 2 * 3
	ldy #16 * PIXEL
	jsr slope_leaves
	bcs @no_2
:	ldx w_slopes + 4
	beq :+
	stz w_masks + 2 * 8
	ldy #32 * PIXEL
	jsr slope_leaves
	bcs @no_2
:	jsl free_3
	bcc @both
@no_2:	sec
	rtl
@both:
	lda w_1				; what both leave, in half pixels
	adc w_2
	sta w_2
	lda slope_from + 1		; x: from the later of both begins to the earlier of both ends
	and #$00FF
	cmp w_1
	bcc :+
	sta w_1
:	lda slope_to + 1
	and #$00FF
	cmp w_2
	bcc :+
	lda w_2
:	sec
	sbc w_1
	bcc @no
	beq @no
	sta w_2
	lda w_span_x			; y the same way
	clc
	adc w_span_y
	sta w_span_y
	lda slope_top
	clc
	adc #255
	xba
	and #$00FF
	cmp w_span_x
	bcc :+
	sta w_span_x
:	lda slope_bottom + 1
	and #$00FF
	cmp w_span_y
	bcc :+
	lda w_span_y
:	sec
	sbc w_span_x
	bcc @no
	beq @no
	sta w_span_y
	clc
	rtl
@no:	sec
	rtl

; slope_leaves: what the slope X = 2 * number + 2 leaves between slope_from and slope_to: slope_top and slope_bottom come closer. Y = the middle of
; its tile. C = 1: nothing where the object is. Keeps X, Y. Changes A, w_dy
slope_leaves:
	sty w_dy
	jmp (.loword(@kinds - 2),x)
@kinds:	.addr .loword(@down_from), .loword(@down_from), .loword(@up_to), .loword(@up_to), .loword(@up_from), .loword(@up_from), .loword(@down_to), .loword(@down_to)
@heights:				; the surface over the middle of the tile
	.word 4 * PIXEL, .loword(-4 * PIXEL), .loword(-4 * PIXEL), 4 * PIXEL, .loword(-4 * PIXEL), 4 * PIXEL, 4 * PIXEL, .loword(-4 * PIXEL)
.macro HALF_WAY from, way		; A = the height there, from the middle of the first tile on
	lda from
	sec
	sbc #16 * PIXEL
	cmp #$8000
	ror a				; whole: both ends are half pixels
	.if way
	clc
	.else
	eor #$FFFF
	sec
	.endif
	adc f:@heights - 2,x
	clc
	adc w_dy
	clc
.endmacro
@down_from:				; 50, 51: the lowest point of the ceiling
	HALF_WAY slope_from, 0
	bra @ceiling
@up_to:					; 52, 53
	HALF_WAY slope_to, 1
@ceiling:
	adc w_upper
	bmi @all
	cmp w_y
	bcc @from_here
	beq @from_here
	lda w_dy			; or it is above the whole tile
	sec
	sbc w_lower
	sec
	sbc #8 * PIXEL
	bmi @no
	inc a
@to_here:				; A = the first y that is not good
	cmp w_y
	bcc @no
	beq @no
	cmp slope_bottom
	bcs @all
	sta slope_bottom
@all:	clc
	rts
@up_from:				; 54, 55: the highest point of the ground
	HALF_WAY slope_from, 1
	bra @ground
@down_to:				; 56, 57
	HALF_WAY slope_to, 0
@ground:
	clc
	sbc w_lower			; one less
	bmi @below
	inc a
	inc a
	cmp w_y
	bcc @below
	beq @below
	bra @to_here
@below:	lda w_dy			; or it is below the whole tile
	clc
	adc w_upper
	clc
	adc #8 * PIXEL
	cmp w_y
	bcc @from_here
	bne @no
@from_here:				; A = the first y that is good
	cmp slope_top
	bcc @all
	sta slope_top
	bra @all
@no:	sec
	rts
