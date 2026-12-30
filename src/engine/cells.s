; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The walls as the original tests them (0x471160): four or nine tiles in its order, each with every test, for the objects that the quick
; ways of after.s leave out. One copy for all: after.s puts the object into w_*.
;
; Most of these tests cannot come true, and one look tells: a tile's mask (mask_of) says what it can do; w_reached_x and w_reached_y say
; for each column and row of tiles what of that the object reaches from where it is.
;   SEEN_ALWAYS	wherever the object is: currents
;   SEEN_WATER	within 6 pixels around its hit box. This is exact, so water needs no other test
;   SEEN_WALL, SEEN_44	block or slope and hit box overlap. Then `meet` makes the original's test, and when the object is moved by it,
;		its columns or rows are looked at again
; Everything is relative to the first tile or to the one under test, so 16 bits are enough: w_cx, w_cy = the middle of the object from the
; middle of the tile's place in the original, which is its number times 16 pixels. A block reaches 8 pixels from there to all sides.
; It is called with jsl and stands in ENGINE_DATA, in another bank than the objects' routines: 2 cycles more for each call, but 16 KB more room there.
;
; For all routines here: SA-1, A and X 16 bits, DB = 0, any D. They know the object by w_* alone (memory.inc). A, X, Y and the flags are lost unless a
; head says "keeps".
.include "engine.inc"
.segment "ENGINE_DATA"
bank_begins:

SEEN_WALL	= $8000
SEEN_44		= $4000
SEEN_CURRENT_WATER = $2000		; water that asks for no place
SEEN_WATER	= TOUCH_WATER
SEEN_ALWAYS	= SEEN_CURRENT_WATER | 15 * TOUCH_CURRENT

; Goes to `no` unless the object reaches the tile: |value| < side + pixels, with another side for the other direction. span = both sides
; + 2 * pixels - 1
.macro INSIDE value, side, pixels, span, no
	lda value
	clc
	adc side
	clc
	adc #(pixels) * PIXEL - 1
	cmp span
	bcs no
.endmacro

; A = number of the first tile. Goes to `no` when it is not one of the room
.macro TILE_OF value, limit, size, no
	lda value
	.if (size) = 3			; from the tile that is 8 pixels to the upper left on
	sec
	sbc #MID_TILE / 2
	.endif
	cmp limit
	bcs no
	.repeat MID_SHIFT
	lsr a
	.endrepeat
.endmacro
; value = low word of a place, as the distance from the middle of that tile's place
.macro PLACE_IN value, start, size
	lda value
	.if (size) = 3
	sec
	sbc #TILE / 2
	and #TILE - 1
	clc
	adc #TILE / 2
	.else
	and #TILE - 1
	.endif
	sta value
	sta start
.endmacro
.macro SEE cell, column			; the mask of a tile in this row
	.local @empty
	lda f:WALL_MAP + (column),x
	and #$00FF
	beq @empty
	asl a
	tay
	lda a:mask_of,y
	tsb w_seen
@empty:
	sta w_masks + 2 * (cell)
.endmacro
.macro NEXT_ROW
	txa
	clc
	adc map_pitch
	tax
.endmacro
; A = place + side + 8 pixels from a column or row on. flags = what can be reached there. One more than a block has at both ends: a slope
; begins at its edge itself
.macro REACHED flags, wall_span, water_span
	.local @wall, @none, @set
	cmp wall_span
	bcs @none
	sbc #2 * PIXEL			; C = 0: less 2 pixels and 1
	cmp water_span
	bcs @wall
	lda w_all			; near enough for everything
	bra @set
@wall:	lda w_walls			; only for walls and slopes
	bra @set
@none:	lda #SEEN_ALWAYS
@set:	sta flags
.endmacro
.macro REACH value, side, flags, wall_span, water_span, size
	lda value
	clc
	adc side
	clc
	adc #8 * PIXEL
	sta w_height
	REACHED flags, wall_span, water_span
	lda w_height
	sec
	sbc #TILE
	.if (size) = 3
	sta w_height
	.endif
	REACHED flags + 2, wall_span, water_span
	.if (size) = 3
	lda w_height
	sec
	sbc #TILE
	REACHED flags + 4, wall_span, water_span
	.endif
	rts
.endmacro
; One tile of the original's order
.macro STEP meet, cell, column, row
	.local @next, @wall
	lda w_masks + 2 * (cell)
	beq @next
	and w_reached_x + 2 * (column)
	and w_reached_y + 2 * (row)
	beq @next
	bit #SEEN_WALL | SEEN_44
	bne @wall
	tsb w_touch
	bra @next
@wall:	ldy #2 * (cell)
	jsr meet
@next:
.endmacro

; WALLS: all of that for 2 x 2 or 3 x 3 tiles. `slow` = where to go when the first tile is not one of the room; it comes back to `here`.
; In: w_x, w_y = low words of the place, w_column, w_row = the place from its second byte on, w_place_y + 2 = high word of y, w_bits, w_back,
; w_upper, w_lower, w_yspeed. Out: w_1, w_2 = how far x and y are moved, w_touch, w_yspeed.
.macro WALLS size, slow, here, reach_x, reach_y, meet
	.local @geometry, @end, @level_1, @on, @dry
	TILE_OF w_column, map_right, size, @outside
	sta w_index
	TILE_OF w_row, map_bottom, size, @outside
	asl a
	tax
	lda f:ROW_START + 4,x
	clc
	adc w_index
	sta w_index
	lda w_y				; under_water wants to know where it was
	sta w_place_y
	PLACE_IN w_x, w_1, size
	PLACE_IN w_y, w_2, size
	jmp here
@outside:
	jmp slow
here:
	stz w_seen
	ldx w_index
	SEE 0, 0
	SEE 1, 1
	.if (size) = 3
	SEE 4, 2
	.endif
	NEXT_ROW
	SEE 2, 0
	SEE 3, 1
	.if (size) = 3
	SEE 5, 2
	NEXT_ROW
	SEE 7, 0
	SEE 8, 1
	SEE 6, 2
	.endif
	lda w_seen			; nothing but air and currents? Then no place has to be asked
	sta w_touch
	bit #SEEN_WALL | SEEN_44 | SEEN_WATER
	bne @geometry
	lda level_near
	bne @level_1
	jmp @end
@level_1:
	jsr under_water
	jmp @end
@geometry:
	stz w_touch
	lda w_bits			; what this object can meet
	and #BIT_PASS_44
	beq :+
	lda #SEEN_ALWAYS | SEEN_WALL
	bra :++
:	lda #SEEN_ALWAYS | SEEN_WALL | SEEN_44
:	sta w_walls
	ora #SEEN_WATER
	sta w_all
	lda w_back			; how wide it is, with 5, 6 and 8 pixels more at both sides
	asl a
	clc
	adc #2 * 5 * PIXEL - 1
	sta w_span_x
	adc #2 * PIXEL
	sta w_wet_x
	adc #2 * 2 * PIXEL + 2
	sta w_wall_x
	lda w_lower
	clc
	adc w_upper
	adc #2 * 5 * PIXEL - 1
	sta w_span_y
	adc #2 * PIXEL
	sta w_wet_y
	adc #2 * 2 * PIXEL + 2
	sta w_wall_y
	jsr reach_x
	jsr reach_y
	STEP meet, 0, 0, 0
	lda level_near
	beq @on
	jsr under_water			; the original asks for the level behind each tile: new only where the object has been moved
@on:	STEP meet, 1, 1, 0
	STEP meet, 2, 0, 1
	STEP meet, 3, 1, 1
	.if (size) = 3
	STEP meet, 4, 2, 0
	STEP meet, 5, 2, 1
	STEP meet, 6, 2, 2
	STEP meet, 7, 0, 2
	STEP meet, 8, 1, 2
	.endif
@end:
	lda w_x				; how far the tests have moved it
	sec
	sbc w_1
	sta w_1
	lda w_y
	sec
	sbc w_2
	sta w_2
	lda w_touch
	bit #SEEN_CURRENT_WATER
	beq @dry
	and #.loword(~SEEN_CURRENT_WATER)
	ora #TOUCH_WATER
	sta w_touch
@dry:	rtl

; What of the masks the object reaches in each column (reach_x) and each row (reach_y) of tiles from where it is now. Keep X, Y. Change A, w_height
reach_x:
	REACH w_x, w_back, w_reached_x, w_wall_x, w_wet_x, size
reach_y:
	REACH w_y, w_lower, w_reached_y, w_wall_y, w_wet_y, size

; Tile Y / 2 of the order may touch: the original's test (`tests`), with the object seen from this tile. When it has moved the object, what is reached
; counts anew
meet:
	sty w_cell
	lda w_index
	clc
	adc cell_at,y
	tax
	lda f:WALL_MAP,x
	and #$00FF
	tax
	lda f:class_of,x
	and #$00FF
	tax
	lda w_x				; the object seen from the middle of this tile
	sec
	sbc cell_x,y
	sta w_cx
	lda w_y
	sec
	sbc cell_y,y
	sta w_cy
	jsr (.loword(tests),x)
	ldy w_cell
	lda w_cx			; moved in x? Then other columns can be in reach
	clc
	adc cell_x,y
	cmp w_x
	beq :+
	sta w_x
	jsr reach_x
	ldy w_cell
:	lda w_cy			; and in y other rows
	clc
	adc cell_y,y
	cmp w_y
	beq :+
	sta w_y
	jsr reach_y
	lda level_near
	beq :+
	jmp under_water
:	rts
.endmacro

; walls_cells: the walls for the object in w_*, tile by tile. Called with jsl.
; In:      w_cells = 8 or 18 (twice the number of tiles); w_x, w_y, w_column, w_row, w_place_y + 2, w_bits, w_back, w_upper, w_lower, w_yspeed as
;          WALLS has them; level_near
; Out:     w_1, w_2 = how far x and y are moved; w_touch = TOUCH_*; w_yspeed. For the next box: w_x, w_y = where it is from the first tile on,
;          w_index, w_masks; w_all, w_reached_x and w_reached_y only when one of the tiles is a wall, a slope or water
; Changes: A, X, Y and what WALLS works with. w_cells, w_bits, w_back, w_upper, w_lower and what after.s notes (w_from_*, w_level*, w_fall) stay
walls_cells:
	lda w_cells
	cmp #9
	bcc walls_2
	jmp walls_3
walls_2:
	WALLS 2, slow_2, here_2, reach_x_2, reach_y_2, meet_2
walls_3:
	WALLS 3, slow_3, here_3, reach_x_3, reach_y_3, meet_3

; free_3: an object of 3 x 3 tiles touched nothing. How far may it move until it reaches something? As after.s does it for 2 x 2; the column and the
; row in the middle are always reached. Called with jsl.
; In:      w_masks, w_all, w_reached_x, w_reached_y (bit 15 of each word), w_back, w_upper, w_lower
; Out:     C = 1 look again; C = 0: w_1, w_span_x = where the box begins, from the first tile on, as x and y from their second byte on; w_2, w_span_y
;          = how wide and high it is
; Changes: A, X, Y, w_cx, w_half, w_half_2
.macro ROW_OF first, second, third	; X = a bit for each tile of a row that is something for this object
	.local @1, @2, @3
	ldx #0
	lda w_masks + 2 * (first)
	and w_all
	beq @1
	inx
@1:	lda w_masks + 2 * (second)
	and w_all
	beq @2
	inx
	inx
@2:	lda w_masks + 2 * (third)
	and w_all
	beq @3
	txa
	ora #4
	tax
@3:
.endmacro
.macro FREE_ENDS first, last, before, behind, start, width	; labels of the bad ends in A: bit 0, 2
	.local @1, @2
	ldx #MID_TILE / 2
	ldy #MID_TILE
	lsr a
	bcc @1
	pha
	lda before + 1
	and #$00FF
	clc
	adc #MID_TILE / 2
	tax
	eor #$FFFF
	sec
	adc #3 * MID_TILE / 2
	tay
	pla
@1:	stx start
	sty width
	lsr a
	lsr a
	bcc @2
	lda width			; the end was at 1.5 tiles; now at 1.5 tiles - side
	sec
	sbc behind + 1
	and #$00FF
	sta width
@2:
.endmacro
free_3:
	ROW_OF 2, 3, 5			; the row in the middle
	stx w_cx
	ROW_OF 0, 1, 4			; the upper one
	stx w_half
	ROW_OF 7, 8, 6			; the lower one
	stx w_half_2
	lda w_cx			; the columns that must not be reached: those with something in a row that is
	ldy w_reached_y
	bpl :+
	ora w_half
:	ldy w_reached_y + 4
	bpl :+
	ora w_half_2
:	sta w_cx
	bit #2				; the column in the middle is always reached
	bne free_no
	bit #1				; the first may be, unless it is reached already
	beq :+
	ldy w_reached_x
	bmi free_no
:	bit #4				; and the last
	beq :+
	ldy w_reached_x + 4
	bpl :+
free_no:
	sec
	rtl
:	eor #7				; the rows: those that are not reached, with something in another column
	tax
	and w_half
	beq :+
	lda w_reached_y
	eor #$8000
	asl a
	lda #0
	rol a
:	sta w_half
	txa
	and w_half_2
	beq @last_is_free
	lda w_reached_y + 4
	bmi @last_is_free
	lda #4
	bra @last_known
@last_is_free:
	lda #0
@last_known:
	ora w_half
	pha
	lda w_cx
	FREE_ENDS 0, 2, w_back, w_back, w_1, w_2
	pla
	FREE_ENDS 0, 2, w_upper, w_lower, w_span_x, w_span_y
	clc
	rtl

; free_upright: an object of 2 x 2 tiles touched nothing and has no speed to the sides. How far up and down may it go? Each tile that it
; could touch from its x leaves room above or below. Slopes ask only for the middle of the object; for them the numbers hold for the whole
; half pixel around its x (that makes them 128 higher or lower). Out: C = 1: no room; C = 0: w_1 = where the box begins, from the first tile
; on, as y from its second byte on; w_2 = how high it is; w_half = 0, or else it stands just beside a wall on its right, as after a push:
; then the box holds for this very x only. Called with jsl. In: w_x, w_y, w_index, w_masks, w_all, w_back, w_upper, w_lower. Changes A, X, Y, w_cx,
; w_cy, w_span_x, w_span_y.
free_upright:
	stz w_half
	stz w_span_x			; from here
	lda #TILE - 1
	sta w_span_y			; to here
	ldy #6
@tile:
	lda w_masks,y
	and w_all
	beq @next
	lda #.loword(-8 * PIXEL)	; the tile's upper and lower end
	sta w_cx
	lda #8 * PIXEL
	sta w_cy
	lda w_index
	clc
	adc cell_at,y
	tax
	lda f:WALL_MAP,x
	and #$00FF
	cmp #$0050
	bcc @block
	cmp #$0058
	bcs @water
	jmp @slope
@water:	tya				; water, and what has it: when the object reaches the column
	and #2
	bne :+
	lda w_x				; the first column
	sec
	sbc w_back
	sec
	sbc #8 * PIXEL
	bmi @ends
	bra @next
:	lda w_x				; the second
	clc
	adc w_back
	cmp #8 * PIXEL
	bcc @next
@ends:
	lda w_cx			; is it above?
	clc
	adc cell_y,y
	sec
	sbc w_lower
	tax
	cmp w_y
	bmi @under
	cpx w_span_y
	bcs @next
	stx w_span_y
@next:
	dey
	dey
	bpl @tile
	jmp room_in_y
@under:					; or is it under it?
	lda w_cy
	clc
	adc cell_y,y
	clc
	adc w_upper
	dec a
	bmi @next			; a slope that ends higher than that
	cmp w_y
	bcs @no				; neither above nor below
	inc a
	cmp w_span_x
	bcc @next
	sta w_span_x
	bra @next
@no:	sec
	rtl
@block:
	cmp #$0002
	beq @water
	tya
	and #2
	bne @on_the_right
	lda w_x				; a block in the first column counts only for one that reaches it
	sec
	sbc w_back
	sec
	sbc #8 * PIXEL
	bmi @ends
	bra @next
@on_the_right:
	lda w_x				; and one in the second
	clc
	adc w_back
	cmp #8 * PIXEL
	bcc @next
	bne @ends
	inc w_half			; just beside it: good for this very x only
	bra @next
@slope:					; C = 0
	and #7
	asl a
	tax
	lda w_x				; its middle, to the half pixel, from the tile's left end on
	and #$FF00
	sec
	sbc cell_x,y
	clc
	adc #8 * PIXEL
	cmp #16 * PIXEL
	bcs @next			; not above this tile
	lsr a				; slopes rise or fall by half a pixel for each pixel
	cpx #2 * 2
	bcc @falls			; 50, 51
	cpx #2 * 6
	bcs @falls			; 56, 57
	adc f:slope_ends,x		; C = 0
	bra @surface
@falls:
	eor #$FFFF
	sec
	adc f:slope_ends,x
@surface:
	cpx #2 * 4
	bcs @ground
	sta w_cy
	jmp @ends
@ground:
	sta w_cx
	jmp @ends

; free_moving: the same for one that moves to the sides, too: X = its speed. From where it is it gets SEES_AHEAD of room in that direction, less
; when it would come beside a wall; for a slope the highest (lowest) point in that room counts. Out: as before, and w_half, w_half_2 = where the
; room begins and ends in x, in 1/512 pixel from the first tile on. Changes w_dx, w_dy and w_height as well.
SEES_AHEAD	= 6 * PIXEL
free_moving:
	stz w_span_x
	lda #TILE - 1
	sta w_span_y
	lda w_x				; whole half pixels, as the box has them
	and #$FF00
	cpx #$8000
	bcs @to_the_left
	sta w_half
	adc #SEES_AHEAD
	cmp #TILE
	bcc :+
	lda #TILE
:	sta w_half_2
	bra @look
@to_the_left:				; the room ends behind the half pixel where it is now
	adc #255			; + 1
	sta w_half_2
	sec
	sbc #SEES_AHEAD
	bcs :+
	lda #0
:	sta w_half
@look:
	ldy #6
@tile:
	lda w_masks,y
	and w_all
	beq @next
	lda #.loword(-8 * PIXEL)	; the tile's upper and lower end
	sta w_cx
	lda #8 * PIXEL
	sta w_cy
	lda w_index
	clc
	adc cell_at,y
	tax
	lda f:WALL_MAP,x
	and #$00FF
	cmp #$0050
	bcc @block
	cmp #$0058
	bcs @block
	jmp @slope
@block:					; or water, which reaches less far
	sta w_height			; not 0: this is no slope
	tya
	and #2
	bne @on_the_right
	lda w_half			; does it reach the first column from the left end of the room?
	sec
	sbc w_back
	sec
	sbc #8 * PIXEL
	bmi @ends
	bra @next
@on_the_right:
	lda w_half_2			; or the second from its right end?
	clc
	adc w_back
	cmp #8 * PIXEL + 1
	bcc @next
@ends:
	lda w_cx			; is it above?
	clc
	adc cell_y,y
	sec
	sbc w_lower
	tax
	cmp w_y
	bmi @under
	cpx w_span_y
	bcs @next
	stx w_span_y
@next:
	dey
	dey
	bpl @tile
	jmp room_in_y
@under:					; or is it under it?
	lda w_cy
	clc
	adc cell_y,y
	clc
	adc w_upper
	dec a
	bmi @next
	cmp w_y
	bcs @beside
	inc a
	cmp w_span_x
	bcc @next
	sta w_span_x
	bra @next
@beside:				; neither above nor below. Then as far as to this block, or this water
	lda w_height
	beq @no
	tya
	and #2
	bne @before_it
	lda w_back			; a block on its left: the room begins beside it
	clc
	adc #8 * PIXEL
	cmp w_x
	beq :+
	bcs @no
:	sta w_half
	bra @next
@before_it:
	lda #8 * PIXEL			; on its right: the room ends before it
	sec
	sbc w_back
	bcc @no
	cmp w_x
	bcc @no
	beq @no
	sta w_half_2
	bra @next
@no:	sec
	rtl
@slope:					; C = 0. w_dx, w_dy = the part of the room that is above this tile, from its left end on
	and #7
	asl a
	tax
	stz w_height
	tya
	and #2
	bne @second
	lda w_half			; the first tile is there up to 8 pixels, the second from there on
	cmp #8 * PIXEL
	bcs @next
	adc #8 * PIXEL
	sta w_dx
	lda w_half_2
	cmp #8 * PIXEL
	bcc :+
	lda #8 * PIXEL
:	clc
	adc #8 * PIXEL
	sta w_dy
	bra @there
@second:
	lda w_half_2
	sec
	sbc #8 * PIXEL
	bcc @skip
	beq @skip
	sta w_dy
	lda w_half
	sec
	sbc #8 * PIXEL
	bcs :+
	lda #0
:	sta w_dx
@there:
	jmp (.loword(@kinds),x)
@skip:	jmp @next
@kinds:	.addr .loword(@down_from), .loword(@down_from), .loword(@up_to), .loword(@up_to)
	.addr .loword(@up_from), .loword(@up_from), .loword(@down_to), .loword(@down_to)
@down_from:				; 50, 51: the lowest point of the ceiling
	lda w_dx
	lsr a
	eor #$FFFF
	sec
	adc f:slope_base,x
	sta w_cy
	jmp @ends
@up_to:					; 52, 53
	lda w_dy
	lsr a
	clc
	adc f:slope_base,x
	sta w_cy
	jmp @ends
@up_from:				; 54, 55: the highest point of the ground
	lda w_dx
	lsr a
	clc
	adc f:slope_base,x
	sta w_cx
	jmp @ends
@down_to:				; 56, 57
	lda w_dy
	lsr a
	eor #$FFFF
	sec
	adc f:slope_base,x
	sta w_cx
	jmp @ends

; room_in_y: the end of both. w_span_x, w_span_y = from, to. Out: C = 0: y is in between; w_1 = the first good y and w_2 = how many, from their second
; byte on; C = 1: it is not, or there is no room
room_in_y:
	lda w_span_x			; only whole half pixels are good: up here ...
	clc
	adc #255
	xba
	and #$00FF
	sta w_1
	lda w_span_y			; ... and down here
	inc a
	xba
	and #$00FF
	sec
	sbc w_1
	beq @none
	bmi @none
	sta w_2
	lda w_y + 1			; the place of now has to be in it
	and #$00FF
	sec
	sbc w_1
	cmp w_2
	rtl				; C = 1: it is not
@none:	sec
	rtl

; The first tile is not one of the room: all as in the original, whose division rounds towards 0
slow_2:
	stz w_half
	stz w_half_2
	jsr edge
	bcs far
	jmp here_2
slow_3:
	lda #TILE / 2
	sta w_half
	lda #MID_TILE / 2
	sta w_half_2
	jsr edge
	bcs far
	jmp here_3
far:					; far away from the room: all its tiles are empty. Only the level of the water can count
	stz w_touch
	stz w_1
	stz w_2
	stz w_y
	lda level_near
	beq :+
	jsr under_water
:	rtl
; edge: the first tile, for an object that is not over the room with all its tiles. In: as WALLS; w_half, w_half_2 = 0, or half a tile (whole, and
; from the second byte on) for 3 x 3 tiles. Out: C = 1: far away from the room; C = 0: w_index, w_x, w_y, w_1, w_2, w_place_y as WALLS wants them at
; `here`. Changes A, X, Y, w_column, w_height
edge:
	lda w_y
	sta w_place_y
	lda w_column
	ldx w_x
	jsr base
	bcs @far
	sta w_column
	stx w_x
	stx w_1
	cmp map_width			; signed: the tiles before the room are negative
	bpl @far
	lda w_row
	ldx w_y
	jsr base
	bcs @far
	stx w_y
	stx w_2
	cmp map_height
	bpl @far
	inc a				; the table begins with row -2
	inc a
	asl a
	tax
	lda f:ROW_START,x
	clc
	adc w_column
	sta w_index
	clc
	rts
@far:	sec
	rts

.macro FLOOR_OF value			; A = A / 2^MID_SHIFT, rounded down, for signed numbers
	.repeat MID_SHIFT
	cmp #$8000
	ror a
	.endrepeat
.endmacro

; base: A = place from its second byte on, X = its low word. Returns A = number of the first tile, X = the place from there on (from the
; middle of that tile's place), C = 1: more than two tiles before the room. The original divides, so it rounds towards 0.
; In: w_half, w_half_2 as edge has them. Changes Y, w_height
base:
	stx w_height
	sec				; the place from the first tile's own on, in half pixels
	sbc w_half_2
	pha
	FLOOR_OF
	tay
	lda w_height
	sec
	sbc w_half
	and #TILE - 1
	tax
	pla
	bpl @done			; below 0 and not at a tile's begin: the division gives one tile more, so the place in it is below 0
	cpx #0
	beq @done
	iny
	txa
	sec
	sbc #TILE
	tax
@done:
	txa				; back to the middle of the object
	clc
	adc w_half
	tax
	tya
	cmp #.loword(-2)
	bpl @near
	sec
	rts
@near:	clc
	rts

; under_water: is the object more than 4 pixels below the level of the water? Then w_touch gets TOUCH_WATER. In: w_y, w_2 = where it is and was,
; w_place_y = its y in the room, before it was moved
under_water:
	lda w_y				; how far it has been moved
	sec
	sbc w_2
	ldy #0
	cmp #$8000
	bcc :+
	dey
:	clc
	adc w_place_y
	tax
	tya
	adc w_place_y + 2
	tay
	txa
	clc
	sbc water_y			; > water_y + 4 pixels
	tax
	tya
	sbc water_y + 2
	bmi @no
	bne @yes
	cpx #4 * PIXEL
	bcc @no
@yes:	lda #TOUCH_WATER
	tsb w_touch
@no:	rts

.include "mixed.inc"

; The tests by class of tile (class_of), each as the original has it.
; In:      w_cx, w_cy = the middle of the object from the middle of the tile's place; w_back, w_upper, w_lower and the sums of WALLS; w_yspeed
; Out:     w_cx, w_cy = where the test has put it; w_touch gets the sides that touch; w_yspeed = 0 when a floor or a ceiling has ended it
; Changes: A; a slope also w_height
; Keeps:   X, Y
tests:
	.addr 0, .loword(block), .loword(block_44), .loword(water), .loword(block_water)
	.addr .loword(slope_50), .loword(slope_51), .loword(slope_52), .loword(slope_53)
	.addr .loword(slope_54), .loword(slope_55), .loword(slope_56), .loword(slope_57)
	.addr .loword(slope_70), .loword(slope_71), .loword(slope_72), .loword(slope_73)
	.addr .loword(slope_74), .loword(slope_75), .loword(slope_76), .loword(slope_77)
	.addr .loword(current_80), .loword(current_81), .loword(current_82), .loword(current_83)
	.addr .loword(current_a0), .loword(current_a1), .loword(current_a2), .loword(current_a3)
CLASS_BLOCK	= 2
CLASS_BLOCK_44	= 4
CLASS_WATER	= 6
CLASS_BLOCK_WATER = 8
CLASS_SLOPE	= 10
CLASS_SLOPE_WATER = 26
CLASS_CURRENT_WATER = 50

block_44:
	lda w_bits
	and #BIT_PASS_44
	beq block
	rts
; 0x4705C0, a block: four tests, each with what the ones before have changed
block:
	INSIDE w_cy, w_lower, 5, w_span_y, @no_sides
	lda w_cx			; 0 < its left side < 8 pixels: it is in the tile's right half
	sec
	sbc w_back
	dec a
	cmp #8 * PIXEL - 1
	bcs :+
	lda w_back			; a wall on its left
	clc
	adc #8 * PIXEL
	sta w_cx
	lda #TOUCH_LEFT
	tsb w_touch
:	lda w_cx			; -8 < its right side < 0: in its left half
	clc
	adc w_back
	clc
	adc #8 * PIXEL - 1
	cmp #8 * PIXEL - 1
	bcs @no_sides
	lda #.loword(-8 * PIXEL)
	sec
	sbc w_back
	sta w_cx
	lda #TOUCH_RIGHT
	tsb w_touch
@no_sides:
	INSIDE w_cx, w_back, 5, w_span_x, @done
	lda w_cy			; the same for its upper side
	sec
	sbc w_upper
	dec a
	cmp #8 * PIXEL - 1
	bcs :+
	lda w_upper			; a ceiling
	clc
	adc #8 * PIXEL
	sta w_cy
	stz w_yspeed
	lda #TOUCH_UP
	tsb w_touch
:	lda w_cy			; and for its lower one
	clc
	adc w_lower
	clc
	adc #8 * PIXEL - 1
	cmp #8 * PIXEL - 1
	bcs @done
	lda #.loword(-8 * PIXEL)		; a floor
	sec
	sbc w_lower
	sta w_cy
	stz w_yspeed
	lda #TOUCH_FLOOR
	tsb w_touch
@done:
	rts

block_water:
	jsr block
; 0x4710B0, water: within 6 pixels around the hit box
water:
	INSIDE w_cx, w_back, 6, w_wet_x, @done
	INSIDE w_cy, w_lower, 6, w_wet_y, @done
	lda #TOUCH_WATER
	tsb w_touch
@done:
	rts

; Slopes. d = half of w_cx, rounded towards 0; the surface is at sign * d + offset. w_height = that.
.macro SURFACE falls, offset, lowest, no
	.local @plus
	lda w_cx			; a slope counts only in its own column
	clc
	adc #8 * PIXEL - (lowest)
	cmp #2 * 8 * PIXEL - (lowest)
	bcs no
	lda w_cx
	bpl @plus
	inc a				; rounded towards 0
@plus:	cmp #$8000
	ror a
	.if falls
	eor #$FFFF
	sec
	adc #.loword(offset)
	.else
	clc
	adc #.loword(offset)
	.endif
	sta w_height
.endmacro
; A ceiling that slopes. 0x470870 and the three behind it
.macro CEILING falls, offset
	.local @no
	SURFACE falls, offset, 1, @no
	lda w_cy			; is its upper side above the surface ...
	sec
	sbc w_upper
	sec
	sbc w_height
	bpl @no
	lda w_cy			; ... and its lower side below the tile's upper edge?
	clc
	adc w_lower
	clc
	adc #8 * PIXEL
	beq @no
	bmi @no
	lda w_height			; under the surface with it
	clc
	adc w_upper
	sta w_cy
	lda w_yspeed			; only one that rises stops
	bpl :+
	stz w_yspeed
:	lda #TOUCH_UP
	tsb w_touch
@no:	rts
.endmacro
; Ground that slopes: the object stands on the surface where its middle is
.macro GROUND falls, offset, lowest, bits_of_it
	.local @no
	SURFACE falls, offset, lowest, @no
	lda w_cy			; is its lower side below the surface ...
	clc
	adc w_lower
	sec
	sbc w_height
	beq @no
	bmi @no
	lda w_cy			; ... and its upper side above the tile's lower edge?
	sec
	sbc w_upper
	sec
	sbc #8 * PIXEL
	bpl @no
	lda w_height			; up to the surface with it
	sec
	sbc w_lower
	sta w_cy
	lda w_yspeed			; only one that falls stops
	bmi :+
	stz w_yspeed
:	lda #bits_of_it
	tsb w_touch
@no:	rts
.endmacro
; $70 to $77: slopes 50 to 57 under water
slope_70:
	jsr slope_50
	jmp water
slope_71:
	jsr slope_51
	jmp water
slope_72:
	jsr slope_52
	jmp water
slope_73:
	jsr slope_53
	jmp water
slope_74:
	jsr slope_54
	jmp water
slope_75:
	jsr slope_55
	jmp water
slope_76:
	jsr slope_56
	jmp water
slope_77:
	jsr slope_57
	jmp water
slope_50:
	CEILING 1, 4 * PIXEL
slope_51:
	CEILING 1, -4 * PIXEL
slope_52:
	CEILING 0, -4 * PIXEL
slope_53:
	CEILING 0, 4 * PIXEL
slope_54:
	GROUND 0, -4 * PIXEL, 1, TOUCH_RISING
slope_55:				; this one alone begins at its left edge itself
	GROUND 0, 4 * PIXEL, 0, TOUCH_RISING
slope_56:
	GROUND 1, 4 * PIXEL, 1, TOUCH_FALLING
slope_57:
	GROUND 1, -4 * PIXEL, 1, TOUCH_FALLING

; The currents, left, up, right, down: with water ($A0 to $A3), or without
current_a0:
	lda #TOUCH_CURRENT | TOUCH_WATER
	bra touch
current_a1:
	lda #TOUCH_CURRENT * 2 | TOUCH_WATER
	bra touch
current_a2:
	lda #TOUCH_CURRENT * 4 | TOUCH_WATER
	bra touch
current_a3:
	lda #TOUCH_CURRENT * 8 | TOUCH_WATER
	bra touch
current_80:
	lda #TOUCH_CURRENT
	bra touch
current_81:
	lda #TOUCH_CURRENT * 2
	bra touch
current_82:
	lda #TOUCH_CURRENT * 4
	bra touch
current_83:
	lda #TOUCH_CURRENT * 8
touch:	tsb w_touch
	rts

.assert ^bank_begins = ^*, lderror, "The walls tile by tile call each other with jsr: they have to lie in one bank"

; These tables are read with DB = 0: they have to be in the first 64 K of the cartridge, seen at $00:8000
.segment "NEAR_DATA"
; What the currents of NEAR_CURRENT leave in e_touch
current_touch:
.repeat 2, W
.repeat 4, N
	.word (TOUCH_CURRENT << N) | (W * TOUCH_WATER)
.endrepeat
.endrepeat
; What a tile can do to an object
mask_of:
.repeat 256, N
	.if N = 5 || N = 3 || N = $41 || N = $43 || (N >= $50 && N <= $57)
	.word SEEN_WALL
	.elseif N = $44
	.word SEEN_44
	.elseif N = 2 || N = $60 || N = $62
	.word SEEN_WATER
	.elseif N = 4 || N = $61 || N = $64 || (N >= $70 && N <= $77)
	.word SEEN_WALL | SEEN_WATER
	.elseif N >= $80 && N <= $83
	.word TOUCH_CURRENT << (N - $80)
	.elseif N >= $A0 && N <= $A3
	.word TOUCH_CURRENT << (N - $A0) | SEEN_CURRENT_WATER
	.else
	.word 0
	.endif
.endrepeat
; The original's order of the tiles
cell_x:	.word 0, TILE, 0, TILE, 2 * TILE, 2 * TILE, 2 * TILE, 0, TILE
cell_y:	.word 0, 0, TILE, TILE, 0, TILE, 2 * TILE, 2 * TILE, 2 * TILE

.segment "ENGINE_DATA"
; For free_upright: the surface of slopes 50 to 57 above (50 to 53: under) the left end of the tile
slope_ends:
	.word .loword(8 * PIXEL), 0, .loword(-8 * PIXEL + 128), 128	; ceilings
	.word .loword(-8 * PIXEL), 0, .loword(8 * PIXEL - 128), .loword(-128)	; ground
slope_base:				; for free_moving: the surface at the left end of the tile
	.word .loword(8 * PIXEL), 0, .loword(-8 * PIXEL), 0, .loword(-8 * PIXEL), 0, .loword(8 * PIXEL), 0
; Attribute of a tile -> 1 a current with water, 2 water, 4 what needs a test, 0 any other
stream_of:
.repeat 256, N
	.if N >= $A0 && N <= $A3
	.byte 1
	.elseif N = 2 || N = $60 || N = $62
	.byte 2
	.elseif N = 3 || N = 4 || N = 5 || N = $41 || N = $43 || N = $44 || N = $61 || N = $64 || (N >= $50 && N <= $57) || (N >= $70 && N <= $77)
	.byte 4
	.else
	.byte 0
	.endif
.endrepeat
; Attribute of a tile -> what an object finds there, 2 * number in `tests`
class_of:
.repeat 256, N
	.if N = 5 || N = 3 || N = $41 || N = $43
	.byte CLASS_BLOCK
	.elseif N = $44
	.byte CLASS_BLOCK_44
	.elseif N = 2 || N = $60 || N = $62
	.byte CLASS_WATER
	.elseif N = 4 || N = $61 || N = $64
	.byte CLASS_BLOCK_WATER
	.elseif N >= $50 && N <= $57
	.byte CLASS_SLOPE + 2 * (N - $50)
	.elseif N >= $70 && N <= $77
	.byte CLASS_SLOPE_WATER + 2 * (N - $70)
	.elseif N >= $80 && N <= $83
	.byte CLASS_CURRENT + 2 * (N - $80)
	.elseif N >= $A0 && N <= $A3
	.byte CLASS_CURRENT_WATER + 2 * (N - $A0)
	.else
	.byte 0
	.endif
.endrepeat
	.byte 0
