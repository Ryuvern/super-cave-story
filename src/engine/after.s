; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The second walk, for the objects that pass.s could not deal with: assembled twice, for the lower and the upper record of a page.
;
;   outside_H   the object left its box: test its walls and give it a new box
;   near_H      it is near the player: contact (then its walls)
;
; The room is asked through NEAR_MAP, a byte for each tile that says what the 2 x 2 tiles from there on look like. In open space and on
; flat floors that byte alone gives the answer and the next box. Where only plain blocks are around, the tests that the original makes
; for each tile are written out without those that cannot come true. Everything else (slopes, currents, tiles that some objects pass,
; size 3 near walls, the edge of the room) goes to cells.s, which does what the original does, tile by tile.
;
; For all code here: SA-1, A and X 16 bits, DB = 0, D = the page of the object, which HALF tells from its neighbour. Most of it is not called but
; jumped to: a piece ends with NEXT_AFTER, the way to the next object, or jumps to another piece. A, X, Y are lost everywhere, and w_* are the pieces'
; own.
.include "engine.inc"
.include "walk.inc"
.export .ident(.sprintf("outside_%d", HALF / RECORD_SIZE)) := outside
.export .ident(.sprintf("near_%d", HALF / RECORD_SIZE)) := near
.export .ident(.sprintf("near_wide_%d", HALF / RECORD_SIZE)) := near_wide
link	= .ident(.sprintf("link_%d", HALF / RECORD_SIZE))
THIS	= 2 * HALF / RECORD_SIZE	; index of this half in ret_walls and ret_object
THAT	= 2 - THIS

.segment "WALK"

; On to the next object
.macro NEXT_AFTER
	.local @far
	lda e_link
	tcd
	bmi @far
	clc
	jmp (ret_object + THAT)
@far:	jmp link
.endmacro

; A = A / 2^n
.macro SHIFT_RIGHT n
	.repeat n
	lsr a
	.endrepeat
.endmacro
.macro SHIFT_LEFT n
	.repeat n
	asl a
	.endrepeat
.endmacro

; Most objects near walls stand still: they come to the same place in each step. For them the answer is kept, and pass.s gives it as
; long as they do. NOTE_PLACE notes the place that the answer is for; remember, behind the tests, makes the box.
.macro NOTE_PLACE
	lda e_x
	sta w_from_x
	lda e_x + 1
	sta w_from_x + 1
	lda e_y
	sta w_from_y
	lda e_y + 1
	sta w_from_y + 1
	lda e_yspeed
	sta w_from_yspeed
.endmacro

IN_TILE	= .loword(-MID_TILE)		; AND this: a place from its second byte on becomes the one where its tile begins; what it is inside the tile goes

; ---- Objects that stand still on a floor: MODE_RESTS ----
; rest_begins (called with jsl): the object stands since the last step; mode MODE_SAME_STANDS. In: A = its gravity. When that mode's one place is the
; one that it would fall to now, it rests from now on. Out: C = 1 it does. Changes A, w_fall
.export .ident(.sprintf("far_rest_begins_%d", HALF / RECORD_SIZE)) : far := rest_begins
rest_begins:
	sta w_fall
	lda e_x + 1			; x: still that one place, and no speed to the sides
	eor e_box_x
	ora e_xspeed
	bne @no
	lda e_y				; y: the walls have put it to the same floor
	cmp e_floor
	bne @no
	and #$00FF			; the second byte of the y that it would fall to now
	adc w_fall			; C = 1 from the compare
	dec a
	xba
	and #$00FF
	clc
	adc e_y + 1
	dec a
	cmp e_box_y
	bne @no
	sep #$21			; C = 1
	; the first bytes of both have to be the noted ones, too
	.a8
	lda e_low + 1
	sbc w_fall
	cmp e_y
	bne @no
	lda e_x
	cmp e_low
	bne @no
	rep #$20
	.a16
	lda e_y + 1			; from now on the box is the place where it stands
	dec a
	sta e_box_y
	lda #1
	sta e_box_h
	stz e_mode
	lda #0				; below 0: rest_ends knows by this that it was MODE_SAME_STANDS
	sec
	sbc w_fall
	sta e_floor
	sec
	rtl
@no:	rep #$21
	rtl
; rest_ends: back to the mode that it had. y stays. Changes A
.export .ident(.sprintf("far_rest_ends_%d", HALF / RECORD_SIZE)) : far := far_rest_ends
far_rest_ends:
	jsr rest_ends
	rtl
rest_ends:
	lda e_floor
	bmi @one_place
	lda #MODE_ON_FLOOR
	bra @mode
@one_place:
	lda e_y				; the one place is the one that it falls to: y + its gravity
	and #$00FF
	sec
	sbc e_floor
	xba
	and #$00FF
	clc
	adc e_y + 1
	dec a
	sta e_box_y
	lda #MODE_SAME_STANDS
@mode:	sta e_mode
	stz e_box_h
	lda e_y
	sta e_floor
	rts
; Is it MODE_RESTS? Goes to `no` with C as it is. A = e_floor
.macro RESTS no
	lda e_touch
	bpl no
	lda e_mode
	bne no
	lda e_floor
	beq no				; no walls count for it
.endmacro
; stood: an object that rested has left its box, or its walls are asked again: now it falls into the floor after all, as the original's does in each
; step
stood:					; from outside
	jsr how_far
	jsr rest_ends			; this needs the y from before
	lda e_y
	clc
	adc w_fall
	sta e_y
	bcc :+
	inc e_y + 2
:	jmp stood_up
; how_far: A = e_floor and its flags, of an object that rests. Out: A = w_fall = how far it would have fallen by now; that is its speed, too. Changes
; e_yspeed
how_far:				; A = e_floor and its flags
	bpl :+
	eor #$FFFF
	inc a
:	sta w_fall
	sta e_yspeed
	rts
; stood_near: from near: he may touch it, for in x he does. For the contact it stands where it would have fallen to, and behind that
; (@back, by ret_walls) it is where it was, and rests on
stood_near:				; from near: he may touch it, in x he does. As if it had fallen, for that moment
	jsr how_far
	clc
	adc e_y
	sta e_y
	bcc :+
	inc e_y + 2
:
	lda ret_walls + THIS
	sta w_way_on
	lda #.loword(@back)
	sta ret_walls + THIS
	clc
	lda e_bits
	bit #BIT_SOFT | BIT_HARD
	bne :+
	jmp near_point
:	jmp solid
@back:	lda w_way_on
	sta ret_walls + THIS
	stz e_yspeed
	lda e_y
	sec
	sbc w_fall
	sta e_y
	bcs :+
	dec e_y + 2
	sec
:	jmp (ret_walls + THIS)

; A room with a level of water. The original asks behind each tile whether the object is more than 4 pixels below the level. No test moves it further
; than 16 pixels: far from the level the answer is the same for all of them, so it goes the usual ways and gets that touch at the end (level_done).
; (Only a slope with nothing behind it pushes further, the whole object through the tile. None of the rooms with water has one: there the touch could
; be missing for a step.)
level:
	lda e_y + 1
	sec
	sbc water_y + 1
	clc
	adc #LEVEL_FAR
	cmp #2 * LEVEL_FAR
	bcc @near
	tay
	bmi @above_level
	lda #TOUCH_WATER
	bra @level_side
@above_level:
	lda #0
@level_side:
	sta w_level
	stz level_near
	tdc
	sta w_level_this
	lda e_link
	sta w_level_link
	lda #LINK_LEVEL
	sta e_link
	jmp on_land
@near:	lda #1
	sta level_near
	jmp cells

to_cells:
	jmp cells
to_mixed:
	jmp mixed
ignoring:					; BIT_NO_WALLS: no walls for this one, wherever it goes. e_touch stays as it is
	stz e_mode
	stz e_floor			; so this is not MODE_RESTS
	lda #$8000			; all places but one, far outside every room
	sta e_box_x
	sta e_box_y
	lda #$FFFF
	sta e_box_w
	sta e_box_h
	NEXT_AFTER

; outside: the object has left its box, or has none. From here it goes by what it is: without walls, at rest, in a room with a level of water, small
; or large
outside:
	lda e_bits
	and #BIT_NO_WALLS
	bne ignoring
	RESTS stood_up
	jmp stood
stood_up:
	lda water_moves
	bne level
on_land:
	lda e_shape
	and #SHAPE_BIG
	beq small
	jmp big

; ---- Two by two tiles ----
; small: the entry of NEAR_MAP for the four tiles around its middle says which way it goes: open space, floor, water, plain blocks, a current, or
; mixed
small:
	lda e_y + 1
	cmp map_bottom
	bcs to_cells			; above or below the room
	SHIFT_RIGHT MID_SHIFT - 1	; 2 * its row
	and #$FFFE
	tax
	lda e_x + 1
	cmp map_right
	bcs to_cells
	SHIFT_RIGHT MID_SHIFT		; and its column
	clc
	adc f:ROW_START + 4,x
	tax
	lda f:NEAR_MAP,x
	and #$00FF
	beq to_mixed
	cmp #NEAR_FLOOR
	bcs not_free
; Open space: A = how many tiles far, counted from 1. The box is that large to all sides
	dec a
	SHIFT_LEFT MID_SHIFT
	stz e_touch
; free: nothing, or the same everywhere. A = how far the box goes beyond the tile of its middle, to all sides, from the second byte on; e_touch is set
free:
	sta w_1
	lda e_x + 1			; x: from w_1 before the tile that its middle is in
	and #IN_TILE
	sec
	sbc w_1
	sta e_box_x
	lda e_y + 1			; y the same
	and #IN_TILE
	clc
	sbc w_1				; one less, for pass.s
	sta e_box_y
	lda w_1				; as wide and as high: that tile, and w_1 on both sides of it
	asl a
	adc #MID_TILE
	sta e_box_w
	sta e_box_h
	stz e_mode
	NEXT_AFTER

not_free:
	cmp #NEAR_BLOCKS		; the most frequent first
	bcs blocks
	cmp #NEAR_WATER
	bcc floor
; Water everywhere: the same with another touch
	tay
	lda e_shape
	and #SHAPE_NO_WATER
	beq :+
	jmp cells
:	tya
	and #63				; how many tiles far, as for open space
	dec a
	SHIFT_LEFT MID_SHIFT
	tay
	lda #TOUCH_WATER
	sta e_touch
	tya
	bra free

; blocks: plain blocks, or the same current everywhere. A = the entry of NEAR_MAP: from NEAR_BLOCKS on a bit for each block, from NEAR_CURRENT on a
; current
blocks:
	and #63
	asl a
	tax
.macro TOUCH_OF_CURRENT shift		; A = the entry of NEAR_MAP * 2 ^ (1 - shift)
	.if shift
	lsr a
	.else
	lsr a
	lsr a
	.endif
	and #7 << 1
	tax
	lda a:current_touch,x
	sta e_touch
.endmacro
.macro CURRENTS				; the same current everywhere. X = the entry of NEAR_MAP * 2, without its upper bits
	txa
	and #2 * (NEAR_MOST - 1)
	SHIFT_LEFT MID_SHIFT - 1
	tay
	txa
	TOUCH_OF_CURRENT 0
	tya
	jmp free
.endmacro
; in_blocks: X = 2 * the bits of the blocks (patterns). e_box_w tells the pattern whether the object stands still in x: 1, then its place may be kept;
; 0 it moves
in_blocks:
	lda e_xspeed
	bne :+
	NOTE_PLACE
	lda #1				; it is worth to be remembered
	sta e_box_w
	jmp (.loword(patterns),x)
:	stz e_box_w
	lda #MODE_AT_FLOOR		; none, but not MODE_RESTS
	sta e_mode
	jmp (.loword(patterns),x)

; A flat floor under empty tiles. How deep is the object in it? The next box goes as far to the sides as the floor does
; (at most NEAR_MOST tiles), and in y it holds what this step finds: standing in it, exactly on it, or above it.
floor:
	and #63
	dec a
	SHIFT_LEFT MID_SHIFT
	sta w_1
	lda e_shape
	lsr a				; C = SHAPE_NO_FLOOR
	bcs floor_tiles
	lda e_x + 1			; the box in x: this tile, and w_1 on both sides of it
	and #IN_TILE
	sec
	sbc w_1
	sta e_box_x
	lda w_1
	asl a
	adc #MID_TILE
	sta e_box_w
	lda e_y				; how deep is its lower edge in the floor?
	and #TILE - 1
	clc
	adc e_hit_bottom
	sec
	sbc #TILE / 2
	beq at_floor
	bmi above_floor
	cmp #3 * PIXEL + 1		; not deeper than 3 pixels: the floor lifts it, and nothing else counts
	bcc on_floor
floor_tiles:
	ldx #2 * 12			; too deep: now the sides of the tiles count, too
	bra in_blocks
on_floor:				; A = how deep it is in the floor
	eor #$FFFF			; y = y - A
	sec
	adc e_y
	sta e_y
	sta e_floor
	bcs :+
	dec e_y + 2
:	stz e_yspeed
	lda #TOUCH_FLOOR
	sta e_touch
	sta e_mode			; the same bit: MODE_ON_FLOOR
	lda e_y + 1
	dec a
	sta e_box_y
	stz e_box_h			; FALLS_INTO: an object that falls faster than that comes here again
	NEXT_AFTER
at_floor:
	stz e_touch
	lda e_y
	sta e_floor
	lda #MODE_AT_FLOOR
	sta e_mode
	lda e_y + 1
	dec a
	sta e_box_y
	stz e_box_h			; 1
	NEXT_AFTER
above_floor:				; down to where it would stand
	stz e_touch
	stz e_mode
	lda e_y + 1			; the box in y: from the tile's upper edge ...
	and #IN_TILE
	dec a
	sta e_box_y
	lda #TILE / 2			; ... to where its lower edge reaches the floor
	sec
	sbc e_hit_bottom
	xba
	and #$00FF
	sta e_box_h
	NEXT_AFTER

; remember: see NOTE_PLACE. In: the numbers that it kept, and what the walls have made of the object. The box is this one place, and the mode says
; what happens to an object that comes there again: nothing, a push to the side, up or down
remember_here:				; nothing has moved it since it came
	NOTE_PLACE
remember:
	lda e_touch
	bit #TOUCH_UP
	bne @ceiling
	and #TOUCH_FLOOR | TOUCH_SLOPE_L | TOUCH_SLOPE_R
	bne @floor
	lda e_x				; at most a wall beside it
	cmp w_from_x
	beq @free
	sta e_floor
	lda #MODE_SAME_PUSHED
	bra @same
@floor:
	lda w_from_yspeed		; it rose: not kept
	bmi @no
	lda w_from_y			; lifted, or not moved at all
	sec
	sbc e_y
	bmi @no
	lda #MODE_SAME_STANDS
	bra @up_down
@ceiling:
	and #TOUCH_FLOOR | TOUCH_SLOPE_L | TOUCH_SLOPE_R
	bne @no
	lda w_from_yspeed		; it fell: not kept
	beq :+
	bpl @no
:	lda e_y				; put down, or not moved at all
	sec
	sbc w_from_y
	bmi @no
	lda #MODE_SAME_HANGS
@up_down:
	tay
	lda e_x
	cmp w_from_x
	bne @no				; both ways at once are not kept
	lda e_y
	sta e_floor
	tya
	bra @same
@free:	lda #MODE_SAME_FREE
@same:	sta e_mode
	lda w_from_x + 1		; the box: the one place from which it came ...
	sta e_box_x
	lda w_from_y + 1
	dec a
	sta e_box_y
	lda #1
	sta e_box_w
	stz e_box_h			; 1, too
	sep #$20			; ... to the first bytes of x and y
	.a8
	lda w_from_x
	sta e_low
	lda w_from_y
	sta e_low + 1
	rep #$20
	.a16
	NEXT_AFTER
@no:	stz e_box_w
	lda #MODE_AT_FLOOR		; none, but not MODE_RESTS
	sta e_mode
	NEXT_AFTER

; own_walls (called with jsl from the object's own routine): the walls for the place where the object is now, whatever its bits say. e_touch, its
; place, its speed and its box are then as behind the second walk. Changes everything but D
.export .ident(.sprintf("far_own_walls_%d", HALF / RECORD_SIZE)) : far := own_walls
.export .ident(.sprintf("walls_done_%d", HALF / RECORD_SIZE)) := walls_done
own_walls:
	phd
	lda e_link			; the way on is walls_done for this once
	pha
	lda #LINK_WALLS
	sta e_link
	lda e_touch			; does it rest (MODE_RESTS)?
	bpl @up
	lda e_mode
	bne @up
	lda e_floor
	beq @up
	jmp stood			; it rested, from the second walk: that falls into the floor for it, as the original in each step
@up:	jmp stood_up
walls_done:				; the way on is LINK_WALLS, so D is not the object's any more
	pla
	pld
	sta e_link
	rtl

; Its walls are tested. A box holds only where the level does not come as long as the boxes hold
.export .ident(.sprintf("level_done_%d", HALF / RECORD_SIZE)) := level_done
level_done:
	lda w_level_this		; the way on that `level` has put aside
	tcd
	lda w_level_link
	sta e_link
	lda w_level			; the touch for all places here: water or nothing
	tsb e_touch
	lda e_box_w			; 0: no box, nothing to limit
	beq @next
	lda e_box_y			; how far is the box below the level?
	sec
	sbc level_was
	bmi @above
	cmp #LEVEL_FAR
	bcs @next
@void:	stz e_box_w
	lda #MODE_AT_FLOOR		; none, but not MODE_RESTS
	sta e_mode
@next:	NEXT_AFTER
@above:	ldy e_mode			; A = its upper edge. Where is its lower one? Each mode has the height somewhere else
	clc
	beq @high
	cpy #MODE_SAME_X
	beq @x
	cpy #MODE_WALL_LEFT
	bcc @low
	cpy #MODE_ON_FLOOR
	bcs @low
	adc e_low
	bra @low
@x:	clc
	adc e_floor
	bra @low
@high:	adc e_box_h
@low:	tax				; also the lower edge has to be far above the level
	bpl @void
	cmp #.loword(-LEVEL_FAR)
	bcs @void
	NEXT_AFTER

; ---- Three by three tiles, from the one that holds x - 8, y - 8 pixels ----
to_cells_2:
	jmp cells
to_mixed_2:
	jmp mixed_3
; big: size 3. As small, but with the entry of the 2 x 2 tiles from the middle one on; a box is counted from half a tile beside the tiles
big:
	lda e_y + 1
	sec
	sbc #MID_TILE / 2
	cmp map_bottom
	bcs to_cells_2
	SHIFT_RIGHT MID_SHIFT - 1
	and #$FFFE
	tax
	lda e_x + 1
	sec
	sbc #MID_TILE / 2
	cmp map_right
	bcs to_cells_2
	SHIFT_RIGHT MID_SHIFT		; X = 2 * its row, A = its column
	clc
	adc f:ROW_START + 6,x		; the row in the middle
	tax
	lda f:NEAR_MAP + 1,x		; and the column in the middle: its surroundings hold for the whole object
	and #$00FF
	beq to_mixed_2
	cmp #NEAR_FLOOR
	bcs @not_free
	sbc #1				; - 2, C = 0
	bmi to_mixed_2
	SHIFT_LEFT MID_SHIFT
	stz e_touch
@free:
	sta w_1
	lda e_x + 1			; the box as in `free`, but all of it from half a tile beside the tiles
	sec
	sbc #MID_TILE / 2
	and #IN_TILE
	sec
	sbc w_1
	clc
	adc #MID_TILE / 2
	sta e_box_x
	lda e_y + 1			; y the same
	sec
	sbc #MID_TILE / 2
	and #IN_TILE
	clc
	sbc w_1
	clc
	adc #MID_TILE / 2
	sta e_box_y
	lda w_1
	clc
	adc #MID_TILE
	asl a
	sta e_box_w
	sta e_box_h
	stz e_mode
	NEXT_AFTER
@tiles:	cmp #NEAR_CURRENT		; plain blocks: tested one by one. The same current everywhere:
	bcc @no
	tay
	and #NEAR_MOST - 1
	beq @no				; the nine tiles are the surroundings of these four
	dec a
	SHIFT_LEFT MID_SHIFT
	sta w_1
	tya
	TOUCH_OF_CURRENT 1
	lda w_1
	bra @free
@no:	jmp mixed_3
@not_free:
	cmp #NEAR_WATER
	bcc @floor
	cmp #NEAR_BLOCKS
	bcs @tiles
	tay				; water everywhere, how many tiles far: 2 less, as for open space
	lda e_shape
	and #SHAPE_NO_WATER
	bne @no
	tya
	sec
	sbc #NEAR_WATER + 2
	bmi @no
	SHIFT_LEFT MID_SHIFT
	tay
	lda #TOUCH_WATER
	sta e_touch
	tya
	jmp @free
@floor:					; three tiles of floor, two rows of nothing above
	cmp #NEAR_FLOOR + 2		; the floor has to go on for one more tile at both sides
	bcc to_mixed_3
	lda e_shape
	lsr a
	bcs to_mixed_3
	txa				; the three tiles of the upper row have to be empty
	sec
	sbc map_pitch
	tax
	lda f:WALL_MAP,x
	ora f:WALL_MAP + 1,x
	bne to_mixed_first
	lda e_y				; how deep is its lower edge in the floor?
	sec
	sbc #TILE / 2
	and #TILE - 1
	clc
	adc e_hit_bottom
	sec
	sbc #TILE
	tay				; how deep, for below
	beq @known
	bmi @known
	cmp #3 * PIXEL + 1
	bcs to_mixed_first
@known:
	lda e_x + 1			; the box in x: as long as it has these three columns
	sec
	sbc #MID_TILE / 2
	and #IN_TILE
	clc
	adc #MID_TILE / 2
	sta e_box_x
	lda #MID_TILE
	sta e_box_w
	tya
	beq @at_floor
	bmi @above
	jmp on_floor
@at_floor:
	jmp at_floor
@above:
	stz e_touch
	stz e_mode
	lda e_y + 1			; above the floor: down to where it would stand
	sec
	sbc #MID_TILE / 2
	and #IN_TILE
	clc
	adc #MID_TILE / 2 - 1
	sta e_box_y
	lda #TILE
	sec
	sbc e_hit_bottom
	xba
	and #$00FF
	sta e_box_h
	NEXT_AFTER
to_mixed_first:
	jmp mixed_first
to_mixed_3:
	jmp mixed_3

; ---- Plain blocks and nothing else, two by two ----
; The original tests every block in turn, each time with the place that the ones before have left: from the left, the right, below and
; above. With the middle of the object in the upper left tile only two of the four can come true for each block.
;   w_left   = x - back  - (x of the left tiles),   w_right  = x + back   - (that + 8 pixels)
;   w_top    = y - top   - (y of the upper tiles),  w_bottom = y + bottom - (that + 8 pixels)
; A side touches when its number is above 0 and below 8 pixels. TOUCHES goes to `no` when it does not; BELOW and ABOVE ask for the other direction,
; whether the block counts there at all. A PUSH_* puts the object to the side of the block and makes the numbers of that direction anew.
.macro TOUCHES side, no
	lda side
	dec a
	cmp #TILE / 2 - 1
	bcs no
.endmacro
.macro BELOW side, limit, no		; signed
	.local @yes
	lda side
	bmi @yes
	cmp #limit
	bcs no
@yes:
.endmacro
.macro ABOVE side, limit, no
	lda side
	bmi no
	cmp #(limit) + 1
	bcc no
.endmacro
.macro PUSH_RIGHT			; a wall on its left
	lda e_x
	and #.loword(-TILE)
	clc
	adc #TILE / 2
	clc
	adc e_hit_back
	sta e_x
	bcc :+
	inc e_x + 2
:	lda #TILE / 2
	sta w_left
	lda e_hit_back
	asl a
	sta w_right
	lda #TOUCH_LEFT
	tsb e_touch
.endmacro
.macro PUSH_LEFT			; a wall on its right
	lda e_x
	and #.loword(-TILE)
	clc
	adc #TILE / 2
	sec
	sbc e_hit_back
	sta e_x
	bcs :+
	dec e_x + 2
:	stz w_right
	lda #TILE / 2
	sec
	sbc e_hit_back
	sbc e_hit_back
	sta w_left
	lda #TOUCH_RIGHT
	tsb e_touch
.endmacro
.macro PUSH_DOWN			; a ceiling
	lda e_y
	and #.loword(-TILE)
	clc
	adc #TILE / 2
	clc
	adc e_hit_top
	sta e_y
	bcc :+
	inc e_y + 2
:	lda #TILE / 2
	sta w_top
	lda e_hit_top
	clc
	adc e_hit_bottom
	sta w_bottom
	stz e_yspeed
	lda #TOUCH_UP
	tsb e_touch
.endmacro
.macro PUSH_UP				; a floor
	lda e_y
	and #.loword(-TILE)
	clc
	adc #TILE / 2
	sec
	sbc e_hit_bottom
	sta e_y
	bcs :+
	dec e_y + 2
:	stz w_bottom
	stz e_yspeed
	lda #TOUCH_FLOOR
	tsb e_touch
.endmacro

; PATTERN: the four tiles, with a bit for each block as in NEAR_BLOCKS. Block after block in the original's order, then the next box
.macro PATTERN tiles
	.local @no_side_1, @end_1, @no_side_2, @end_2, @no_side_4, @end_4, @no_side_8, @end_8, @still
	stz e_touch
	lda e_x				; the left and the right side both change with a push
	and #TILE - 1
	sec
	sbc e_hit_back
	sta w_left
	clc
	adc e_hit_back
	clc
	adc e_hit_back
	sec
	sbc #TILE / 2
	sta w_right
	; only the numbers that a block of this pattern can need
	.if (tiles) & 3
	lda e_y
	and #TILE - 1
	sec
	sbc e_hit_top
	sta w_top
	.endif
	.if (tiles) & 12
	lda e_y
	and #TILE - 1
	clc
	adc e_hit_bottom
	sec
	sbc #TILE / 2
	sta w_bottom
	.endif
	.if (tiles) & 1
	BELOW w_top, 5 * PIXEL, @no_side_1
	TOUCHES w_left, @no_side_1
	PUSH_RIGHT
@no_side_1:
	TOUCHES w_top, @end_1
	BELOW w_left, 5 * PIXEL, @end_1
	PUSH_DOWN
@end_1:
	.endif
	.if (tiles) & 2
	BELOW w_top, 5 * PIXEL, @no_side_2
	TOUCHES w_right, @no_side_2
	PUSH_LEFT
@no_side_2:
	TOUCHES w_top, @end_2
	ABOVE w_right, 3 * PIXEL, @end_2
	PUSH_DOWN
@end_2:
	.endif
	.if (tiles) & 4
	ABOVE w_bottom, 3 * PIXEL, @no_side_4
	TOUCHES w_left, @no_side_4
	PUSH_RIGHT
@no_side_4:
	TOUCHES w_bottom, @end_4
	BELOW w_left, 5 * PIXEL, @end_4
	PUSH_UP
@end_4:
	.endif
	.if (tiles) & 8
	ABOVE w_bottom, 3 * PIXEL, @no_side_8
	TOUCHES w_right, @no_side_8
	PUSH_LEFT
@no_side_8:
	TOUCHES w_bottom, @end_8
	ABOVE w_right, 3 * PIXEL, @end_8
	PUSH_UP
@end_8:
	.endif
	lda e_touch			; 0: the box comes from what it does not reach
	bne @touched
	FREE_WAYS tiles
@touched:
	lda e_box_w			; 1: it does not move to the sides (in_blocks): the place is kept
	bne @still
	.if (tiles) = 1 || (tiles) = 4 || (tiles) = 5
	lda e_touch
	cmp #TOUCH_LEFT
	bne :+
	jmp .ident(.sprintf("beside_%d", tiles))
:
	.elseif (tiles) = 2 || (tiles) = 8 || (tiles) = 10
	lda e_touch
	cmp #TOUCH_RIGHT
	bne :+
	jmp .ident(.sprintf("beside_%d", tiles))
:
	.endif
	NEXT_AFTER
@still:	jmp remember
.endmacro
; It moves and a wall has pushed it aside: bats and jumpers go on like that for many steps. The box holds the places from where this wall, and
; nothing else, pushes it. In x less than 3 pixels, because floors and ceilings count from there on; in y, where the wall's blocks count: from
; less than 5 pixels below the middle of the upper one, from more than 5 above that of the lower one
WALL_DEEP	= 5			; half pixels
.macro BESIDE tiles, side
	.local @none
.ident(.sprintf("beside_%d", tiles)):
	lda e_shape
	and #SHAPE_LONG
	bne @none
	.if (tiles) = 5 || (tiles) = 10
	lda e_hit_top			; two blocks, one above the other: a whole tile high
	clc
	adc e_hit_bottom
	cmp #6 * PIXEL + 1		; no gap between the two
	bcc @none
	lda #MID_TILE
	sta e_low
	lda e_y + 1
	and #IN_TILE
	dec a
	.else
	.if (tiles) & 3
	lda e_hit_top			; a block above: down to 5 pixels below its middle
	clc
	adc #5 * PIXEL
	xba
	and #$00FF
	sta e_low
	lda e_y + 1
	and #IN_TILE
	dec a
	.else
	lda #11 * PIXEL			; a block below: from 5 pixels above its middle on
	sec
	sbc e_hit_bottom
	xba
	and #$00FF
	sta w_1				; the last half pixel where it does not touch
	lda #MID_TILE - 1
	sec
	sbc w_1
	sta e_low
	lda e_y + 1
	and #IN_TILE
	clc
	adc w_1
	.endif
	.endif
	sta e_box_y
	lda e_x				; where the wall has put it
	sta e_floor
	lda e_x + 1
	.if side				; on the right the first half pixel counts, too: slow ones never leave it. x just at the wall touches nothing: pass.s
	sta e_box_x
	lda #WALL_DEEP + 1
	.else
	sec
	sbc #WALL_DEEP
	sta e_box_x
	lda #WALL_DEEP
	.endif
	sta e_box_w
	stz e_box_h
	lda #MODE_WALL_LEFT + (side) * (MODE_WALL_RIGHT - MODE_WALL_LEFT)
	sta e_mode
@none:	NEXT_AFTER
.endmacro

; Nothing was touched: is there room to move without a look at the walls? tiles: the blocks, 1 upper left, 2 right, 4 lower left, 8 right.
; When it does not reach a column (row) of them, it may move until it does. Falls through when it has to look again.
.macro FREE_ROW row, no
	.if (row) = 1
	lda w_top
	bmi no
	cmp #TILE / 2
	bcc no
	.elseif (row) = 2
	lda w_bottom
	bpl no
	.endif
.endmacro
.macro FREE_IF column, row		; numbers of free_*: 0 = no matter, 1 = the first, 2 = the second is not reached
	.local @no, @beside
	.if (column) = 1
	lda w_left
	bmi @no
	cmp #TILE / 2
	bcc @no
	.elseif (column) = 2
	lda w_right
	beq @beside
	bpl @no
	.endif
	FREE_ROW row, @no
	jmp .ident(.sprintf("free_%d_%d", column, row))
	.if (column) = 2
@beside:				; just beside a wall on its right, as after a push
	FREE_ROW row, @no
	jmp .ident(.sprintf("free_3_%d", row))
	.endif
@no:
.endmacro
.macro FREE_ONE column, row		; a single block: who moves up and down only wants to stay beside it, others above or below
	.local @sideways, @done
	lda e_box_w			; 1: its xspeed is 0
	beq @sideways
	FREE_IF column, 0
	FREE_IF 0, row
	bra @done
@sideways:
	FREE_IF 0, row
	FREE_IF column, 0
@done:
.endmacro
.macro FREE_WAYS tiles
	.if (tiles) = 3
	FREE_IF 0, 1
	.elseif (tiles) = 12
	FREE_IF 0, 2
	.elseif (tiles) = 5
	FREE_IF 1, 0
	.elseif (tiles) = 10
	FREE_IF 2, 0
	.elseif (tiles) = 1
	FREE_ONE 1, 1
	.elseif (tiles) = 2
	FREE_ONE 2, 1
	.elseif (tiles) = 4
	FREE_ONE 1, 2
	.elseif (tiles) = 8
	FREE_ONE 2, 2
	.elseif (tiles) = 7
	FREE_IF 1, 1
	.elseif (tiles) = 11
	FREE_IF 2, 1
	.elseif (tiles) = 13
	FREE_IF 1, 2
	.elseif (tiles) = 14
	FREE_IF 2, 2
	.elseif (tiles) = 6
	FREE_IF 2, 2
	FREE_IF 1, 1
	.elseif (tiles) = 9
	FREE_IF 1, 2
	FREE_IF 2, 1
	.endif
.endmacro

; free_C_R: the box for an object that touches nothing: as long as its middle stays in this tile (then it asks for the same 2 x 2), and
; does not come nearer than 8 pixels and its side to column C and row R: 0 = none of them, 1 = the first, 2 = the second.
.macro FREE_AXIS way, pos, before, behind, box, width, less
	lda pos + 1			; where the tile begins that its middle is in
	and #IN_TILE
	.if (way) = 1
	sta w_1
	lda before + 1			; not nearer than that to the first column (row)
	and #$00FF
	clc
	adc #MID_TILE / 2
	tay
	clc
	adc w_1
	.endif
	.if less
	dec a
	.endif
	sta box
	.if (way) = 0
	lda #MID_TILE
	.elseif (way) = 1
	tya
	eor #$FFFF
	sec
	adc #MID_TILE
	.else
	lda behind + 1			; the tile ends before it is that near to the second one
	and #$00FF
	eor #$FFFF
	sec
	adc #MID_TILE / 2
	.endif
	sta width
.endmacro
.repeat 3, C
.repeat 3, R
.ident(.sprintf("free_%d_%d", C, R)):
	FREE_AXIS C, e_x, e_hit_back, e_hit_back, e_box_x, e_box_w, 0
	FREE_AXIS R, e_y, e_hit_top, e_hit_bottom, e_box_y, e_box_h, 1
	stz e_mode
	NEXT_AFTER
.endrepeat
.endrepeat
.repeat 3, R				; column 3: this very x, whatever is beside it
.ident(.sprintf("free_3_%d", R)):
	lda e_x + 1			; this half pixel, and `this_x` cuts it down to the very x
	sta e_box_x
	lda #1
	sta e_box_w
	FREE_AXIS R, e_y, e_hit_top, e_hit_bottom, e_box_y, e_box_h, 1
	jmp this_x
.endrepeat

; The same behind cells.s for 2 x 2 tiles, whatever they are. key = 16 * tiles + the columns and rows that are reached: 8 first column,
; 4 second, 2 first row, 1 second. upright = 1: rather free to move up and down. Which column and which row must not be reached?
.macro FREE_ENTRY upright, key
	F_ROW_0 .set ((key) >> 4) & 3
	F_ROW_1 .set (key) >> 6
	F_X .set (((key) >> 3) & 1) | (((key) >> 1) & 2)
	F_Y .set (((key) >> 1) & 1) | (((key) << 1) & 2)
	.if upright
	F_NO_Y .set ((F_ROW_0 & F_X) <> 0) | (((F_ROW_1 & F_X) <> 0) << 1)
	F_NO_X .set 0
	.if !(F_NO_Y & 1)
	F_NO_X .set F_ROW_0
	.endif
	.if !(F_NO_Y & 2)
	F_NO_X .set F_NO_X | F_ROW_1
	.endif
	F_NO_X .set F_NO_X & (3 ^ F_X)
	.else
	F_NO_X .set 0
	.if F_Y & 1
	F_NO_X .set F_ROW_0
	.endif
	.if F_Y & 2
	F_NO_X .set F_NO_X | F_ROW_1
	.endif
	F_NO_Y .set (((F_ROW_0 & (3 ^ F_NO_X)) <> 0) | (((F_ROW_1 & (3 ^ F_NO_X)) <> 0) << 1)) & (3 ^ F_Y)
	.endif
	.if (F_NO_X & F_X) || (F_NO_Y & F_Y) || F_NO_X = 3 || F_NO_Y = 3
	.if upright
	.addr .loword(between)
	.else
	.addr .loword(ahead)
	.endif
	.else
	.addr .loword(.ident(.sprintf("free_%d_%d", F_NO_X, F_NO_Y)))
	.endif
.endmacro
frees_sideways:
.repeat 256, N
	FREE_ENTRY 0, N
.endrepeat
frees_upright:
.repeat 256, N
	FREE_ENTRY 1, N
.endrepeat

.repeat 15, N
.ident(.sprintf("pattern_%d", N + 1)):
	PATTERN N + 1
.endrepeat
	BESIDE 1, 0
	BESIDE 2, 1
	BESIDE 4, 0
	BESIDE 5, 0
	BESIDE 8, 1
	BESIDE 10, 1
patterns:
	.addr 0
.repeat 15, N
	.addr .loword(.ident(.sprintf("pattern_%d", N + 1)))
.endrepeat
.repeat 16
	.addr 0
.endrepeat
.repeat 32
	.addr .loword(currents)
.endrepeat
currents:
	CURRENTS

; ---- Contact with the player ----
; pass.s found the object within REACH_X and REACH_Y of him. C = 0, X = e_x + 1. All ways end at the walls, with C = 1 and that X.
; First x: of ten objects that are near him seven stand too far aside. y comes after RESTS, because it may count from another place.
near_wide:				; some object reaches further than REACH_X, but is it this one?
	lda e_shape
	bit #SHAPE_VAST
	beq :+
	jmp vast
:	txa				; x: is his middle within REACH_X?
	sec
	sbc p_x + 1
	clc
	adc #REACH_X
	cmp #2 * REACH_X + 1
	bcs to_walls
	lda e_y + 1			; y the same
	sbc p_low_y
	cmp #2 * REACH_Y + 1
	bcs to_walls
near:
	lda e_bits
	bit #BIT_SOFT | BIT_HARD
	bne near_solid
	; His middle, 2 pixels to each side, against the hit box. The box has its front where the object looks
	lda p_point_x
	sbc e_x				; carry is clear: 1 less
	ldy e_dir
	cpy #DIR_LEFT
	beq @left
	clc
	adc e_hit_back
	cmp e_span_x
	bcs to_walls
	bra @in_x
@left:	clc
	adc e_hit_front
	cmp e_span_x
	bcs to_walls
@in_x:	RESTS near_point
	jmp stood_near
near_point:				; C = 0
	lda p_point_y			; the same in y
	sbc e_y
	clc
	adc e_hit_top
	cmp e_span_y
	bcs to_walls
	lda #TOUCH_LEFT			; the original's 1
touched:
	jsr contact
back_to_walls:
	ldx e_x + 1
	sec
to_walls:
	jmp (ret_walls + THIS)		; C = 1 from the compare

.macro FIVE_SIXTHS speed			; of it, -$1FFF to $1FFF, rounded to the nearest: SPEED_IS_A of the objects
	lda speed
	asl a
	sta FACTOR_1
	lda #27307			; 5/6 * 32768
	sta FACTOR_2
	nop
	nop
	lda PRODUCT
	asl a
	lda PRODUCT + 2
	adc #0
	sta speed
.endmacro
; Something solid. The rules are long and the same for both halves, so contact.s has them; here are the numbers it needs. First: do the two
; hit boxes meet at all? Every rule of both kinds asks for |dx| < back + his side, and dy between -(top + his bottom) and bottom + his top
near_solid:
	lda p_x				; x: his middle beside the object's, less its half, has to be less than his own half
	sbc e_x				; 1 less
	bmi @behind
	sec
	sbc e_hit_back
	bmi @in_x
	cmp #PLAYER_SIDE - 1
	bcs to_walls
	bra @in_x
@behind:
	eor #$FFFF			; - dx
	sec
	sbc e_hit_back
	bmi @in_x
	cmp #PLAYER_SIDE
	bcs to_walls
@in_x:	RESTS solid
	jmp stood_near
solid:
	lda e_hit_bottom		; y: the same with heights
	sta w_lower
	lda e_hit_top
	sta w_upper
	clc
	adc e_hit_bottom
	adc #PLAYER_TOP + PLAYER_BOTTOM
	sta w_1
	lda p_y
	sec
	sbc e_y
	sta w_dy
	clc
	adc w_upper
	clc
	adc #PLAYER_BOTTOM
	cmp w_1
	bcs @no
	lda e_hit_back			; they meet: what contact.s wants to know besides
	sta w_back
	lda p_x
	sec
	sbc e_x
	sta w_dx
	lda e_xspeed
	sta w_xspeed
	lda e_yspeed
	sta w_yspeed
	.if STEPS <> 50
	ldx e_type
	lda f:whole_steps,x
	lsr a
	bcc :+				; whose speeds are the original's own is seen to go 5/6 of them in a frame: he goes along with that
	FIVE_SIXTHS w_xspeed
	FIVE_SIXTHS w_yspeed
:
	.endif
	lda e_bits
	sta w_bits
	lsr a				; BIT_SOFT comes first, as in the original
	bcc @hard
	jsr solid_soft
	bra @both
@hard:	jsr solid_hard
@both:	tax
	beq @back
	tsb p_touch
	.if STEPS <> 50
	jmp rides
	.else
	jmp touched
	.endif
@back:	jmp back_to_walls
@no:	jmp (ret_walls + THIS)

	.if STEPS <> 50
; For the drawing (ride_shown, src/join/ride.s): does he stand on it, or does it hold him from the side? In and out: A = the sides that touch
rides:
	pha
	THIS_HANDLE
	lda 1,s
	bit #TOUCH_LEFT | TOUCH_RIGHT
	beq :+
	lda w_bits
	lsr a				; BIT_SOFT: that only slows him
	bcs :+
	txa
	sta f:ride_x
:	lda 1,s
	bpl :+				; TOUCH_FLOOR
	txa
	sta f:ride_y
	lda f:ride_x
	bne :+				; another one holds him from the side: across he goes with that
	txa
	sta f:ride_x
:	pla
	jmp touched
	.endif

vast:	; Its hit box does not fit in 16 bits, so it is kept without the lowest byte, which is always 0. No such object is solid.
	; The player's middle less 1 has to reach the near side, the middle itself must not reach the far one.
	sep #$20			; dx - 1. The lowest byte counts for the borrow alone
	.a8
	clc				; 1 less
	lda p_x
	sbc e_x
	rep #$20
	.a16
	lda p_x + 1
	sbc e_x + 1			; (p_x - 1 - e_x) / 256
	ldy e_dir			; the near side in x: the front is where the object looks
	cpy #DIR_LEFT
	beq @left
	clc
	adc e_hit_back
	bra @near_side
@left:	clc
	adc e_hit_front
@near_side:
	clc
	adc #PLAYER_POINT / 256
	bmi to_walls_2
	sep #$20			; dx, against the far side
	.a8
	sec
	lda p_x
	sbc e_x
	rep #$20
	.a16
	lda p_x + 1
	sbc e_x + 1
	sec
	sbc #PLAYER_POINT / 256
	cpy #DIR_LEFT
	beq @right
	sec
	sbc e_hit_front
	bra @far_side
@right:	sec
	sbc e_hit_back
@far_side:
	bpl to_walls_2
	sep #$20			; dy - 1, against the upper side
	.a8
	clc
	lda p_y
	sbc e_y
	rep #$20
	.a16
	lda p_y + 1
	sbc e_y + 1
	clc
	adc e_hit_top
	clc
	adc #PLAYER_POINT / 256
	bmi to_walls_2
	sep #$20			; dy, against the lower one
	.a8
	sec
	lda p_y
	sbc e_y
	rep #$20
	.a16
	lda p_y + 1
	sbc e_y + 1
	sec
	sbc #PLAYER_POINT / 256
	sec
	sbc e_hit_bottom
	bpl to_walls_2
	lda #TOUCH_LEFT
	jmp touched
to_walls_2:
	sec
	jmp (ret_walls + THIS)

; contact: what it means that they touch, in the original's order: he takes what lies there, its script runs, it hurts him, or he speaks to it.
; In:      A = the sides of him that touch, TOUCH_*, never 0. D = the object, and stays
; Changes: A, X, Y, w_touch, w_1, t_*; what player_hurt, script_start and the events change. A thing that he takes is deleted
contact:
	sta w_touch
	lda e_type			; the three things that he takes: experience, ammunition, a heart
	dec a
	beq @crystal
	cmp #TYPE_MISSILE - 1
	beq @ammo
	cmp #TYPE_HEART - 1
	beq @heart
	bra @scripts
@crystal:
	lda #SOUND_EXPERIENCE		; the number of its sound
	ldy #EVENT_EXP
	bra @room
@ammo:
	lda #SOUND_MISSILES		; and here
	ldy #EVENT_AMMO
@room:	; what it gives comes with its event: when this step's list has no room for that and the sound it stays where it is until the next step
	ldx event_end
	cpx #EVENT_SPACE - EVENT_KEPT - 2 * EVENT_SIZE + 1
	bcc @take
	rts
@heart:
	lda p_hp			; at once: something else may hurt him in this same step
	clc
	adc e_exp
	bmi @heals			; another object has killed him in this step: he stays dead
	cmp p_hp_most
	bcc :+
	lda p_hp_most
:
	.import health_shown
	sta health_shown		; the number and the long bar follow at once, also when they still fell
@heals:	sta p_hp
	lda #20				; and here
	ldy #EVENT_HEAL
@take:	; sound A; then an event Y with the amount and, for ammunition, which weapon
	phy
	ENGINE_CALL sound_new
	pla
	ldy e_exp
	ENGINE_CALL event_new
	bcs :+
	lda e_event
	sta f:EVENTS + 12,x
:	jsr @scripts			; the rest holds for it, too, as in the original
	THIS_HANDLE
	ENGINE_CALL object_delete
	rts
@scripts:
	lda game_flags			; no script begins while one runs
	and #GAME_SCRIPT
	bne @hurt
	lda e_bits
	and #BIT_TOUCH_EVENT
	beq @hurt
	lda e_event
	jsr script_start
@hurt:
	lda game_flags			; he is not hurt while he cannot be moved, nor by one to whom he can speak
	and #GAME_CONTROL
	beq @talk
	lda e_bits
	bit #BIT_TALK_EVENT
	bne @talk
	and #BIT_FRONT_ONLY
	bne @front
	lda e_damage
	beq @talk
	ldx game_flags
	txa
	and #GAME_SCRIPT
	bne @talk
	jsr @hurts
	bra @talk
@front:	; only the side that moves towards him. Each side asks for itself, as in the original: when he dies of the first, the second
	; hurts him again
	lda w_touch
	and #TOUCH_RIGHT
	beq :+
	lda e_xspeed
	bpl :+
	jsr @hurts
:	lda w_touch
	and #TOUCH_LEFT
	beq :+
	lda e_xspeed
	beq :+
	bmi :+
	jsr @hurts
:	lda w_touch
	bpl :+				; TOUCH_FLOOR
	lda e_yspeed
	bpl :+
	jsr @hurts
:	lda w_touch
	and #TOUCH_UP
	beq @talk
	lda e_yspeed
	beq @talk
	bmi @talk
	jsr @hurts
@talk:
	lda game_flags			; he has asked (the key down), and it is one that answers
	and #GAME_SCRIPT
	bne @done
	lda p_flags
	and #PLAYER_ASKS
	beq @done
	lda e_bits
	and #BIT_TALK_EVENT
	beq @done
	lda e_event
	jsr script_start
	stz p_xspeed
	stz p_question
@done:
	rts
@hurts:	lda e_damage
	jmp player_hurt

.macro TILE_SET cell, bit		; X = a bit for each tile that is something for this object
	.local @empty
	lda w_masks + 2 * (cell)
	and w_all
	beq @empty
	txa
	ora #bit
	tax
@empty:
.endmacro

.macro NO_BOX				; the next step asks again
	lda #MODE_AT_FLOOR		; none, but not MODE_RESTS
	sta e_mode
	stz e_box_w
.endmacro
; Every way out of here sets the box or takes it away with NO_BOX: until then e_box_x and e_box_w say where its last one was (between)
.macro MIXED_STARTS
	lda e_bits
	sta w_bits
	lda e_hit_back
	sta w_back
	lda e_hit_top
	sta w_upper
	lda e_hit_bottom
	sta w_lower
	lda e_yspeed
	sta w_yspeed
.endmacro
; It touches something. `puts` = a macro that puts it where the walls want it. Without a speed the place is kept for
; it, but not when its routine moves it to the sides all the same, as a foot's does: then this place is worth nothing in the next step
.macro MIXED_ENDS puts
	.local @asks, @moves, @stays
	lda e_xspeed
	beq @asks
@moves:	puts
	NO_BOX
	NEXT_AFTER
@asks:	lda e_x + 1
	cmp e_box_x
	beq @stays
	sta e_box_x
	jmp @moves
@stays:	NOTE_PLACE
	puts
	jmp remember
.endmacro
.macro MOVED now, before, pos
	.local @back, @done
	lda now
	sec
	sbc before
	beq @done
	bmi @back
	clc
	adc pos
	sta pos
	bcc @done
	inc pos + 2
	bra @done
@back:	clc
	adc pos
	sta pos
	bcs @done
	dec pos + 2
@done:
.endmacro
; mixed: slopes, currents, water with something else: test by test, see mixed.inc. X = the first tile. What mixed.inc does not know (C = 1) goes to
; cells
too_long:
	jmp cells
mixed:
	lda e_shape
	and #SHAPE_LONG
	bne too_long
	stx w_index
	MIXED_STARTS
	lda e_x				; where it is in the tile of its middle
	and #TILE - 1
	sta w_x
	lda e_y
	and #TILE - 1
	sta w_y
	jsl mixed_tiles
	bcs too_long
	lda w_touch
	sta e_touch
	bne mixed_touches
; It touches nothing: the index of frees_*, as FREE_ENTRY has it: a bit for each tile that is something, then the columns and rows that it reaches
mixed_free:
	lda #$FFFF
	sta w_all
	.repeat 4, N			; a bit for each tile that is something
	ldx w_masks + 2 * (3 - N)
	cpx #1
	rol a
	.endrepeat
	and #$000F
	sta w_1				; and which columns and rows it reaches, the same bits as in cells_free
	lda w_back			; the first column
	clc
	adc #8 * PIXEL
	cmp w_x
	rol w_1
	lda w_x				; the second
	clc
	adc w_back
	cmp #8 * PIXEL
	rol w_1
	lda w_upper			; the first row
	clc
	adc #8 * PIXEL
	cmp w_y
	rol w_1
	lda w_y				; the second
	clc
	adc w_lower
	cmp #8 * PIXEL
	lda w_1
	rol a
	asl a
	tax
	lda e_xspeed
	beq :+
	jmp (.loword(frees_sideways),x)
:	jmp (.loword(frees_upright),x)
mixed_touches:
	and #TOUCH_CURRENTS
	beq mixed_touch
	jmp mixed_current
.macro PUTS_SMALL
	lda w_yspeed			; mixed.inc has changed w_x, w_y and the speed
	sta e_yspeed
	lda e_x				; w_x, w_y: 0 to TILE
	and #.loword(-TILE)
	clc
	adc w_x
	sta e_x
	bcc :+
	inc e_x + 2
:	lda e_y
	and #.loword(-TILE)
	clc
	adc w_y
	sta e_y
	bcc :+
	inc e_y + 2
:
.endmacro
mixed_touch:
	MIXED_ENDS PUTS_SMALL

; mixed_3, mixed_first: the same for 3 x 3 tiles. X = the first tile of the row in the middle, or the first of all
too_long_3:
	jmp cells
mixed_3:
	txa
	sec
	sbc map_pitch
	tax
mixed_first:
	lda e_shape
	and #SHAPE_LONG
	bne too_long_3
	stx w_index
	MIXED_STARTS
	lda e_x				; where it is in the first tile of the nine, 8 to 24 pixels. The second copy tells by how much it was moved
	sec
	sbc #TILE / 2
	and #TILE - 1
	clc
	adc #TILE / 2
	sta w_x
	sta w_1
	lda e_y
	sec
	sbc #TILE / 2
	and #TILE - 1
	clc
	adc #TILE / 2
	sta w_y
	sta w_2
	jsl mixed_big
	bcs too_long_3
	lda w_touch
	sta e_touch
	bne mixed_touches_3
mixed_free_3:
	lda #$FFFF
	sta w_all
	lda w_back			; which columns and rows it reaches: bit 15 for free_3
	clc
	adc #8 * PIXEL
	cmp w_x
	ror a
	sta w_reached_x
	lda w_x				; the third column; the second is always reached
	clc
	adc w_back
	cmp #24 * PIXEL
	ror a
	sta w_reached_x + 4
	lda w_upper			; the rows the same way
	clc
	adc #8 * PIXEL
	cmp w_y
	ror a
	sta w_reached_y
	lda w_y
	clc
	adc w_lower
	cmp #24 * PIXEL
	ror a
	sta w_reached_y + 4
	lda w_slopes			; without slopes the plain tiles alone decide
	ora w_slopes + 2
	ora w_slopes + 4
	bne :+
	jmp three
:	jmp over_slopes
mixed_touches_3:
	and #TOUCH_CURRENTS
	beq mixed_touch_3
	jmp mixed_current_3
.macro PUTS_BIG
	lda w_yspeed
	sta e_yspeed
	MOVED w_x, w_1, e_x
	MOVED w_y, w_2, e_y
.endmacro
mixed_touch_3:
	MIXED_ENDS PUTS_BIG
over_slopes:
	ldx e_xspeed			; slopes under or above its middle, which it does not touch
	jsl free_3_slopes
	bcs @none
	lda e_x + 1			; w_1, w_2: where the box begins in x from the first tile on, and how wide it is
	sbc #MID_TILE / 2 - 1		; carry is clear
	and #IN_TILE
	clc
	adc w_1
	sta e_box_x
	lda w_2
	sta e_box_w
	lda e_y + 1			; w_span_x, w_span_y: the same for y
	sec
	sbc #MID_TILE / 2
	and #IN_TILE
	clc
	adc w_span_x
	dec a
	sta e_box_y
	lda w_span_y
	sta e_box_h
	stz e_mode
	NEXT_AFTER
@none:	jmp no_box_there

; A current counts wherever the object stands in these tiles. When there is nothing else, but for water that a current with water makes
; superfluous, the same comes out for all places that have these tiles
.macro ONLY_CURRENTS tiles, no
	sep #$20			; all that is in the tiles (stream_of): bit 0 a current with water, bit 1 water, bit 2 something else
	.a8
	lda #0
	.repeat tiles, N
	ldx w_masks + 2 * N
	ora f:stream_of,x
	.endrepeat
	lsr a				; C = a current with water
	rep #$20
	.a16
	and #$00FF
	bcs :+
	bne no
:	cmp #2
	bcs no
	lda #0
.endmacro
mixed_current:
	ONLY_CURRENTS 4, @no
	jmp free
@no:	jmp mixed_touch
mixed_current_3:
	ONLY_CURRENTS 9, @no
	lda e_x + 1			; the box: as long as these are its nine tiles
	sec
	sbc #MID_TILE / 2
	and #IN_TILE
	clc
	adc #MID_TILE / 2
	sta e_box_x
	lda e_y + 1
	sec
	sbc #MID_TILE / 2
	and #IN_TILE
	clc
	adc #MID_TILE / 2 - 1
	sta e_box_y
	lda #MID_TILE
	sta e_box_w
	sta e_box_h
	stz e_mode
	NEXT_AFTER
@no:	jmp mixed_touch_3

; cells: everything that the quick ways leave out: the numbers go to cells.s, which tests the tiles as the original does. Then its place, speed and
; touch are written, and the next box comes from what cells.s found, if nothing touches
cells:
	NOTE_PLACE
	ldx #8				; 2 * number of tiles
	lda e_shape
	and #SHAPE_BIG
	beq :+
	ldx #18
:	stx w_cells
	lda e_bits			; what cells.s wants to know of the object
	sta w_bits
	lda e_hit_back
	sta w_back
	lda e_hit_top
	sta w_upper
	lda e_hit_bottom
	sta w_lower
	lda e_yspeed
	sta w_yspeed
	lda e_x
	sta w_x
	lda e_x + 1
	sta w_column
	lda e_y
	sta w_y
	lda e_y + 2
	sta w_place_y + 2
	lda e_y + 1
	sta w_row
	jsl walls_cells			; returns w_1, w_2 = how far x and y are moved
	lda w_touch
	sta e_touch
	lda w_yspeed
	sta e_yspeed
	lda w_1				; x + w_1, which has a sign
	beq @x_moved
	ldy #0
	cmp #$8000
	bcc :+
	dey
:	clc
	adc e_x
	sta e_x
	tya
	adc e_x + 2
	sta e_x + 2
@x_moved:
	lda w_2				; y + w_2
	beq @y_moved
	ldy #0
	cmp #$8000
	bcc :+
	dey
:	clc
	adc e_y
	sta e_y
	tya
	adc e_y + 2
	sta e_y + 2
@y_moved:
	lda e_touch
	ora level_near
	bne cells_end
	jmp cells_free
; cells_end: it touches something, or a moving level of water is near: the place is kept when it does not move to the sides and no such level is near
cells_end:
	lda level_near
	ora e_xspeed
	bne :+
	jmp remember
:	NO_BOX
	NEXT_AFTER

; It touches nothing: a box for it, from what cells.s found out about the tiles and what it reaches
.macro REACHES flags			; A = A * 2 + 1 when it is reached
	ldy flags
	cpy #$8000
	rol a
.endmacro
cells_free:
	lda w_cells
	cmp #9
	bcc :+
	jmp three
:	lda e_x + 1			; the edge of the room has other rules
	cmp map_right
	bcs cells_end
	lda e_y + 1
	cmp map_bottom
	bcs cells_end
	ldx #0				; the index of frees_*: the four tiles, then what it reaches
	TILE_SET 0, 1
	TILE_SET 1, 2
	TILE_SET 2, 4
	TILE_SET 3, 8
	txa
	REACHES w_reached_x
	REACHES w_reached_x + 2
	REACHES w_reached_y
	REACHES w_reached_y + 2
	asl a
	tax
	lda e_xspeed
	beq :+
	jmp (.loword(frees_sideways),x)
:	jmp (.loword(frees_upright),x)
; between: it moves up and down beside or between tiles, over a slope for the most part: the box is as wide as its x is now, and as high as there
; is room above and below
between:
	lda e_x + 1			; without a speed to the sides, but does it move there all the same? A foot does, its routine puts it into its place.
	sec				; Then its last box says where to: it left it there, or is in the half where it began
	sbc e_box_x
	beq @upright
	bcc @left
	cmp e_box_w
	bcs @right
	asl a
	cmp e_box_w
	bcc @right
@left:	ldx #$FFFF
	bra moving
@right:	ldx #1
	bra moving
@upright:
	jsl free_upright
	bcs @no
	lda e_x + 1			; as wide as this x
	sta e_box_x
	lda #1
	sta e_box_w
	lda w_2				; as high as free_upright says
	sta e_box_h
	lda e_y + 1
	and #IN_TILE
	clc
	adc w_1
	dec a
	sta e_box_y
	lda w_half			; not 0: it holds for this very x only
	bne this_x
	stz e_mode
	NEXT_AFTER
@no:	jmp remember_here
; ahead: the same for one that moves to the sides, too. moving: X = the way it goes, less than 0 to the left
ahead:
	ldx e_xspeed
moving:
	jsl free_moving
	bcs @none
	lda w_half			; the low byte of both is 0
	xba
	sta w_half
	lda e_x + 1			; x: from w_half to w_half_2 in the tile
	and #IN_TILE
	clc
	adc w_half
	sta e_box_x
	lda w_half_2
	xba
	sec
	sbc w_half
	sta e_box_w
	lda w_2
	sta e_box_h
	lda e_y + 1			; y: from w_1 on, w_2 high
	and #IN_TILE
	clc
	adc w_1
	dec a
	sta e_box_y
	stz e_mode
	NEXT_AFTER
@none:	lda e_xspeed			; no box. When it stands, this place is kept
	beq @no
	NO_BOX
	NEXT_AFTER
@no:	jmp remember_here
this_x:					; the box is good for this very x only
	sep #$20
	.a8
	lda e_x
	sta e_low
	rep #$20
	.a16
	lda #MODE_SAME_X
	sta e_mode
	lda e_box_h
	sta e_floor
	stz e_box_h
	NEXT_AFTER

; three: the box of an object of size 3 that touches nothing, from the masks of the nine tiles and from what it reaches of them (free_3)
three:
	lda e_x + 1			; the edge of the room has other rules
	sec
	sbc #MID_TILE / 2
	cmp map_right
	bcs @end
	and #IN_TILE
	sta e_box_x
	lda e_y + 1
	sec
	sbc #MID_TILE / 2
	cmp map_bottom
	bcs @end
	and #IN_TILE
	dec a
	sta e_box_y
	jsl free_3			; w_1, w_2 = where it begins from there on, how wide it is; w_span_* for y
	bcs @end
	lda e_box_x
	adc w_1
	sta e_box_x
	lda w_2
	sta e_box_w
	lda e_box_y
	clc
	adc w_span_x
	sta e_box_y
	lda w_span_y
	sta e_box_h
	stz e_mode
	NEXT_AFTER
@end:
no_box_there:				; nothing that a box could keep: the next step asks again, or this very place is kept
	lda level_near
	ora e_xspeed
	bne :+
	jmp remember_here
:	NO_BOX
	NEXT_AFTER
