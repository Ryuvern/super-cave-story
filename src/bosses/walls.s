; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The parts of a boss against the map: 0x473080. For each living part without BIT_NO_WALLS the original tests the tiles around it in an
; order of its own, 4 for a size of 0 to 2 and 16 for size 3, and each one that moves the part changes what the next ones see.
;
; The rules for blocks, slopes and water are those of the objects (cells.s), but not the list of the tiles: here water ($02, $60, $61, $64)
; is a block, too; $03, $04, $62 and the currents are nothing; and nobody asks for the level of the water in a room.
;
; Three ways, from cheap to dear. The first two are PART_WALLS in walls.inc, in the engine's bank:
;	nothing near	the box of NEAR_MAP, as an object has it: as long as the part stays in it, no tile is looked at
;	as before	the same place and hit box as in the last test: the same comes of it. That is a part that stands, hangs or pushes
;	part_walls	the tiles
; Hit boxes: up to 39 pixels to a side, 24 up and 24 down. In a room without slopes also up to 40 up, 39 down. The largest one that the walls
; stop in the game has 24 to a side, 24 up and 16 down (Omega).
; While the tiles are asked, D = PAGE and DB = this bank; part_walls leaves D = 0, DB = 0.
.include "bosses.inc"
.include "walls.inc"
.segment "ENGINE"

; boss_walls: the parts of the room's boss that walls stop. NEAR, D = 0, DB = 0, BMAP = BOSS_BLOCK. Changes A, X, Y.
boss_walls:
	ldx boss_there
	jmp (.loword(boss_walled),x)

; boss_tiles: tiles have changed (boxes_void), so the parts look at the walls again. step_boss calls it behind the boss's routine: the
; second walk of the objects clears boxes_void before boss_walls comes. NEAR, any D, DB = 0, BMAP = BOSS_BLOCK. Changes A, X.
boss_tiles:
	ldx boss_there
	jmp (.loword(boss_voids),x)

.include "walled.inc"		; made by make_list.py: boss_walled, boss_voids and their routines

; ---------------------------------------------------------------- the tiles
.segment "ENGINE_DATA"
walls_begin:

; Locals, from the first of the walls' own on; D is their page
PAGE		= w_masks & $FF00
LOCAL_AT .set w_masks
.macro LOCAL name, size
	.ident(name) = LOCAL_AT
	LOCAL_AT .set LOCAL_AT + (size)
.endmacro
LOCAL "b_part",	2		; the part's offset
LOCAL "b_x",	2		; its middle, from the middle of the first tile on (column = x / 16 pixels). Every tile below is relative to that one
LOCAL "b_y",	2
LOCAL "b_from_x", 2		; the same before any tile has moved it
LOCAL "b_from_y", 2
LOCAL "b_back",	2		; its hit box: the back counts for both sides
LOCAL "b_top",	2
LOCAL "b_bottom", 2
LOCAL "b_yspeed", 2
LOCAL "b_touch", 2
LOCAL "b_stops", 2		; not 0: a block has set yspeed to 0
LOCAL "b_tiles", 16		; attributes of the tiles, 4 rows of 4; the first tile is the second in the second row
LOCAL "b_reach_x", 4		; what the part reaches in each column and row: REACH_*, a byte each
LOCAL "b_reach_y", 4
LOCAL "b_flags", 2
LOCAL "b_tile",	2		; the tile that acts: its attribute and its cell
LOCAL "b_cell",	2
LOCAL "b_height", 2		; surface of a slope
LOCAL "b_column", 2
LOCAL "b_row",	2
.assert LOCAL_AT <= PAGE + $100, error, "The locals of the walls leave their page"
.assert LOCAL_AT <= ENGINE_LOCALS_END, error, "The locals of the walls leave the engine's"
.assert .hibyte(map_right) = .hibyte(PAGE), error, "part_walls reads the size of the map through D"

; What a tile can do, and what the part reaches of a column or a row. A tile acts when the three have a bit in common.
ACT_LEFT	= $01		; a block pushes the part to the right: its left side is in the tile's right half, its height within 5 pixels
ACT_RIGHT	= $02
ACT_UP		= $04		; ... down: its top is in the tile's lower half, its width within 5 pixels
ACT_DOWN	= $08
ACT_WATER	= $10		; within 6 pixels
ACT_SLOPE	= $20		; a slope: within 8 pixels; its own routine asks the rest
ACT_BLOCK	= ACT_LEFT | ACT_RIGHT | ACT_UP | ACT_DOWN

FIRST		= 5		; the first tile in b_tiles

; What is reached in each column (row). lower = the left side or the top, in 128 steps of a pixel: which columns begin late enough. upper = the
; right side or the bottom. 71 cycles
.macro REACHES place, before, behind, lower, upper, reach
	lda <place
	sec
	sbc <before
	xba				; / 512 * 4
	and #$00FE
	asl a
	tax
	lda <place
	clc
	adc <behind
	dec a
	xba
	and #$00FE
	asl a
	tay
	lda a:lower,x
	and a:upper,y
	sta <reach
	lda a:lower + 2,x
	and a:upper + 2,y
	sta <reach + 2
.endmacro

; One tile, in the original's order. A8, X16, the high byte of A = 0
.macro LOOK column, row
	.local next, cell
cell	= FIRST + 4 * (row) + (column)
	lda <b_tiles + cell
	beq next
	tax
	lda a:tile_acts,x
	and <b_reach_x + 1 + (column)
	and <b_reach_y + 1 + (row)
	beq next
	ldy #2 * cell
	jsr tile_does
next:
.endmacro

; The same for two of them side by side, which are often both empty
.macro LOOK_2 column, row
	.local next
	ldx <b_tiles + FIRST + 4 * (row) + (column)
	beq next
	LOOK column, row
	LOOK (column) + 1, row
next:
.endmacro

; to = place / 16 pixels, and the way from there. A = the place from its second byte on, a number of the room
.macro COLUMN_OF
	.repeat MID_SHIFT
	lsr a
	.endrepeat
.endmacro

; Y = the part: its numbers
.macro TAKES
	lda a:PARTS + r_hit_back,y
	sta <b_back
	lda a:PARTS + r_hit_top,y
	sta <b_top
	lda a:PARTS + r_hit_bottom,y
	sta <b_bottom
	lda a:PARTS + r_yspeed,y
	sta <b_yspeed
	stz <b_touch
	stz <b_stops
.endmacro

; part_walls: part X against the tiles around it, when its box or its memory does not help. D = 0, DB = 0, BMAP = BOSS_BLOCK. FAR. Leaves D = 0
; and what it found in the part. Changes A, X, Y.
part_walls:
	lda a:PARTS + r_type,x
	bne :+
	rtl				; not alive
:	lda #PAGE
	tcd
	stx <b_part
	txy
	lda a:PARTS + r_x + 1,y
	cmp <map_right
	bcs @far
	COLUMN_OF
	sta <b_column
	lda a:PARTS + r_y + 1,y
	cmp <map_bottom
	bcs @far
	.repeat MID_SHIFT - 1
	lsr a
	.endrepeat
	and #$FFFE
	tax
	lda f:ROW_START + 4,x
	clc
	adc <b_column
	tax				; the first tile
	lda f:NEAR_MAP,x
	and #$00FF
	beq near			; NEAR_MIXED
	cmp #NEAR_FLOOR
	bcs near
	; Empty tiles as far as A - 1 around the 2 x 2 first ones. How many tiles may it move? The 4 x 4 of a large part take one of them
	dec a
	sta <b_height
	lda a:PARTS + r_size,y
	cmp #3
	lda <b_height
	bcc :+
	dec a
	bmi near
:	.repeat MID_SHIFT
	asl a
	.endrepeat
	sta <b_height
	lda a:PARTS + r_x + 1,y
	and #.loword(-MID_TILE)
	sec
	sbc <b_height
	sta a:PARTS + r_box_x,y
	lda a:PARTS + r_y + 1,y
	and #.loword(-MID_TILE)
	clc
	sbc <b_height			; one less
	sta a:PARTS + r_box_y,y
	lda <b_height
	asl a
	adc #MID_TILE			; C = 0
	sta a:PARTS + r_box_w,y
	sta a:PARTS + r_box_h,y
	lda #0
	sta a:PARTS + r_mode,y
	sta a:PARTS + r_touch,y
	tcd
	rtl
@far:	jmp outside

near:	; There is something. Take the part and its tiles
	lda a:PARTS + r_x,y
	and #TILE - 1
	sta <b_x
	sta <b_from_x
	lda a:PARTS + r_y,y
	and #TILE - 1
	sta <b_y
	sta <b_from_y
	TAKES
	lda a:PARTS + r_size,y
	cmp #3
	bcs :+
	jmp small
:	txa
	sec
	sbc <map_pitch
	tax
	.repeat 4, R
	lda f:WALL_MAP - 1,x
	sta <b_tiles + 4 * R
	lda f:WALL_MAP + 1,x
	sta <b_tiles + 4 * R + 2
	.if R < 3
	txa
	clc
	adc <map_pitch
	tax
	.endif
	.endrepeat
	lda a:PARTS + r_bits,y
	bit #BIT_PASS_44
	beq large
	jsr passes_44
large:	phk
	plb
	REACHES b_x, b_back, b_back, lower_x, upper_x, b_reach_x
	REACHES b_y, b_top, b_bottom, lower_y, upper_y, b_reach_y
	lda #0				; the high byte stays 0
	sep #$20
	.a8
	LOOK_2 0, 0
	LOOK_2 0, 1
	LOOK 2, 0
	LOOK 2, 1
	LOOK 2, 2
	LOOK_2 0, 2
	LOOK -1, -1
	LOOK -1, 0
	LOOK -1, 1
	LOOK -1, 2
	LOOK_2 0, -1
	LOOK 2, -1
	rep #$20
	.a16
	jmp ends

; The same for a part of size 0 to 2: the 2 x 2 first tiles alone
small:	lda f:WALL_MAP,x
	sta <b_tiles + FIRST
	txa
	clc
	adc <map_pitch
	tax
	lda f:WALL_MAP,x
	sta <b_tiles + FIRST + 4
	lda a:PARTS + r_bits,y
	bit #BIT_PASS_44
	beq four
	jsr passes_44
four:	phk
	plb
	REACHES b_x, b_back, b_back, lower_x, upper_x, b_reach_x
	REACHES b_y, b_top, b_bottom, lower_y, upper_y, b_reach_y
	lda #0
	sep #$20
	.a8
	LOOK 0, 0
	LOOK 1, 0
	LOOK 0, 1
	LOOK 1, 1
	rep #$20
	.a16

; What came of it: into the part, and into its memory for the next step
ends:	lda #0
	pha
	plb
	plb
	ldy <b_part
	lda <b_touch
	sta a:PARTS + r_touch,y
	lda <b_back
	clc
	adc <b_bottom
	sta a:PARTS + r_from_box,y
	lda a:PARTS + r_y + 2,y
	xba
	ora a:PARTS + r_x + 2,y
	sta a:PARTS + r_from_high,y
	lda a:PARTS + r_x,y
	sta a:PARTS + r_from_x,y
	lda a:PARTS + r_y,y
	sta a:PARTS + r_from_y,y
	ldx #MODE_STOPS
	lda <b_stops
	bne @stops
	ldx #MODE_STILL
	lda <b_touch
	and #.loword(~TOUCH_WATER)
	bne @slopes			; every move leaves a bit in it
	lda #MODE_NOTHING
	sta a:PARTS + r_mode,y
	lda #0
	tcd
	rtl
@slopes:
	lda <b_yspeed			; a slope may have stopped it
	sta a:PARTS + r_yspeed,y
	bra @moved
@stops:	lda #0
	sta a:PARTS + r_yspeed,y
@moved:
; Puts the place where it belongs. X = the mode; 0 = nothing is known, because the part comes into other 128 pixels
.macro PUT place, from, to, out
	.local back, forward, same, put
	lda <place
	sec
	sbc <from
	beq same
	cmp #$8001			; 64 pixels are still forward: a sloped ceiling in the last row on a top of 24
	bcs back
	adc a:PARTS + to,y
	bcc put
	pha
	lda a:PARTS + to + 2,y
	inc a
	bra forward
back:	clc
	adc a:PARTS + to,y
	bcs put
	pha
	lda a:PARTS + to + 2,y
	dec a
forward:
	sta a:PARTS + to + 2,y
	pla
	ldx #0
	bra put
	.if to = r_y
same:	lda a:PARTS + to,y
	.endif
put:	sta a:PARTS + to,y
	sta a:PARTS + out,y
	.if to = r_x
	txa				; MODE_X, if anything is known
	beq same
	inx
same:
	.endif
.endmacro
	PUT b_x, b_from_x, r_x, r_out_x
	PUT b_y, b_from_y, r_y, r_out_y
	txa
	sta a:PARTS + r_mode,y
	bne :+
	sta a:PARTS + r_box_w,y
:	lda #0
	tcd
	rtl

; passes_44: tiles $44 are nothing for this part. No boss has such a one. D = PAGE. Keeps Y. Changes A, X, b_tiles
passes_44:
	ldx #15
	sep #$20
	.a8
@one:	lda <b_tiles,x
	cmp #$44
	bne :+
	stz <b_tiles,x
:	dex
	bpl @one
	rep #$20
	.a16
	rts

; ---------------------------------------------------------------- a tile that acts
; tile_does: one tile pushes the part out, or wets it. In: A = what of it the part reaches, X = its attribute, Y = 2 * its cell. D = PAGE, DB = this
; bank. In and out A8, high byte of A = 0. What it does is in b_x, b_y, b_touch, b_stops and b_yspeed; after a move b_reach_x or b_reach_y fit the new
; place. Changes A, X, Y
	.a8
tile_does:
	stx <b_tile
	sty <b_cell
	rep #$20
	.a16
	sta <b_flags
	bit #ACT_SLOPE
	beq :+
	jmp on_slope
:
; A block: at most one of the four sides, because whatever one of them does takes the part out of the reach of the others. A bit is also
; set when that side lies just in the middle of the tile, where the original does nothing; so that is asked here
	lsr a
	bcs push_left
no_left:
	lsr a
	bcs push_right
no_right:
	lsr a
	bcs push_up
no_up:	lsr a
	bcs push_down
	jmp maybe_water
; In each of the four: is the part's side just the middle of the tile? Then the next bit of b_flags is asked. Else it stands at the tile's edge
push_left:
	lda <b_x
	sec
	sbc <b_back
	cmp a:cell_x,y
	bne :+
	lda <b_flags
	lsr a
	bra no_left
:	lda a:cell_x,y			; a wall on its left
	clc
	adc #8 * PIXEL
	adc <b_back
	sta <b_x
	lda #TOUCH_LEFT
	jmp moved_x
push_right:
	lda <b_x
	clc
	adc <b_back
	cmp a:cell_x,y
	bne :+
	lda <b_flags
	lsr a
	lsr a
	bra no_right
:	lda a:cell_x,y
	sec
	sbc #8 * PIXEL
	sec
	sbc <b_back
	sta <b_x
	lda #TOUCH_RIGHT
	jmp moved_x
push_up:
	lda <b_y
	sec
	sbc <b_top
	cmp a:cell_y,y
	bne :+
	lda <b_flags
	lsr a
	lsr a
	lsr a
	bra no_up
:	lda a:cell_y,y			; a ceiling
	clc
	adc #8 * PIXEL
	adc <b_top
	sta <b_y
	lda #TOUCH_UP
	sta <b_stops
	jmp moved_y
push_down:
	lda <b_y
	clc
	adc <b_bottom
	cmp a:cell_y,y
	beq maybe_water
	lda a:cell_y,y			; a floor
	sec
	sbc #8 * PIXEL
	sec
	sbc <b_bottom
	sta <b_y
	lda #TOUCH_FLOOR
	sta <b_stops
	jmp moved_y
; Nothing has moved it: a tile that is water, too, says so
maybe_water:
	lda <b_flags
	and #ACT_WATER
	beq :+
	lda #TOUCH_WATER
	tsb <b_touch
	lda #0
:	sep #$20			; A = 0
	.a8
	rts
	.a16

; Slopes. The surface of the tile under the part's middle is half the way from the tile's middle, rounded towards 0, plus or minus, and an
; offset. That the part's other end reaches the tile at all, ACT_SLOPE says exactly. The differences hold for 48 pixels from its top to its bottom
on_slope:
	txa
	and #7
	asl a
	tax
	lda <b_x
	sec
	sbc a:cell_x,y
	clc
	adc #8 * PIXEL - 1
	cmp #2 * 8 * PIXEL - 1
	bcs @edge
	sbc #8 * PIXEL - 2		; C = 0. The way from the middle again
	bpl :+
	inc a
:	cmp #$8000
	ror a
	jmp (.loword(slopes),x)
@edge:	cmp #$FFFF			; the left edge itself belongs to $55 alone
	bne maybe_water
	cpx #2 * 5
	bne maybe_water
	lda #.loword(-4 * PIXEL)
	bra slope_55

; The eight slopes. In: A = half the way of the part's middle to the right of the tile's middle, Y = 2 * the cell, A16. All end as tile_does ends.
; Where the surface of a slope lies, in pixels below the tile's middle, from the tile's left end to its right end: ceilings 50: 8 to 0, 51: 0 to -8,
; 52: -8 to 0, 53: 0 to 8; floors 54: -8 to 0, 55: 0 to 8, 56: 8 to 0, 57: 0 to -8
slope_50:
	eor #$FFFF
	sec
	adc #4 * PIXEL
	bra ceiling
slope_51:
	eor #$FFFF
	sec
	adc #.loword(-4 * PIXEL)
	bra ceiling
slope_52:
	clc
	adc #.loword(-4 * PIXEL)
	bra ceiling
slope_53:
	clc
	adc #4 * PIXEL
; A + the tile's middle = the surface. The part's top above it: it goes down to it and rises no longer
ceiling:
	clc
	adc a:cell_y,y
	sta <b_height
	lda <b_y
	sec
	sbc <b_top
	sec
	sbc <b_height
	bpl maybe_water
	lda <b_height
	clc
	adc <b_top
	sta <b_y
	lda <b_yspeed
	bpl :+
	stz <b_yspeed
:	lda #TOUCH_UP
	bra moved_y
slope_54:
	clc
	adc #.loword(-4 * PIXEL)
	bra rising
slope_55:
	clc
	adc #4 * PIXEL
rising:	ldx #TOUCH_RISING
	bra ground
slope_56:
	eor #$FFFF
	sec
	adc #4 * PIXEL
	bra falling
slope_57:
	eor #$FFFF
	sec
	adc #.loword(-4 * PIXEL)
falling:
	ldx #TOUCH_FALLING
; The same for a floor, X = its bit for b_touch: the part's bottom below the surface goes up to it, and it falls no longer
ground:	clc
	adc a:cell_y,y
	sta <b_height
	lda <b_y
	clc
	adc <b_bottom
	sec
	sbc <b_height
	beq nothing_there
	bmi nothing_there
	lda <b_height
	sec
	sbc <b_bottom
	sta <b_y
	lda <b_yspeed
	bmi :+
	stz <b_yspeed
:	txa
	bra moved_y
nothing_there:
	jmp maybe_water

; moved_x, moved_y: the part has been moved: what does it reach now? And a tile that is water, too, looks for itself at the new place.
; In: A = what it touches, A16. Out: A8, as tile_does ends
moved_x:
	tsb <b_touch
	REACHES b_x, b_back, b_back, lower_x, upper_x, b_reach_x
	bra moved
moved_y:
	tsb <b_touch
	REACHES b_y, b_top, b_bottom, lower_y, upper_y, b_reach_y
moved:	ldx <b_tile
	lda a:tile_acts,x
	and #ACT_WATER
	bne @wet
	sep #$20			; A = 0
	.a8
	rts
	.a16
@wet:	lda <b_cell			; 2 * (4 * row + column), both one more than in LOOK
	lsr a
	pha
	and #3
	tax
	lda <b_reach_x,x
	sta <b_flags
	pla
	lsr a
	lsr a
	tax
	lda <b_reach_y,x
	and <b_flags
	and #ACT_WATER
	beq :+
	lda #TOUCH_WATER
	tsb <b_touch
:	lda #0
	sep #$20
	.a8
	rts
	.a16

slopes:	.addr .loword(slope_50), .loword(slope_51), .loword(slope_52), .loword(slope_53)
	.addr .loword(slope_54), .loword(slope_55), .loword(slope_56), .loword(slope_57)

; ---------------------------------------------------------------- outside of the room
; A place that is not one of the room (y = -8 on the way through a ceiling): the tiles one by one, those outside are nothing. The original divides
; by 16 pixels towards 0, so the first tile of a place before the room is behind it. Y = the part
.macro FIRST_TILE place, first, way, from
	.local inside
	lda a:PARTS + place + 1,y
	.repeat MID_SHIFT
	cmp #$8000
	ror a
	.endrepeat
	sta <first
	lda a:PARTS + place,y
	and #TILE - 1
	sta <way
	beq inside
	bit <first
	bpl inside
	inc <first
	sec
	sbc #TILE
	sta <way
inside:	sta <from
.endmacro
; part_walls comes here for such a place: it fills b_tiles itself, goes through the same tests as every other part, and forgets what it must not keep
outside:
	FIRST_TILE r_x, b_column, b_x, b_from_x
	FIRST_TILE r_y, b_row, b_y, b_from_y
	TAKES
	ldx #15
@tile:	stx <b_cell
	txa
	lsr a
	lsr a
	dec a
	clc
	adc <b_row
	cmp <map_height
	bcs @nothing
	asl a
	sta <b_height
	txa
	and #3
	dec a
	clc
	adc <b_column
	cmp <map_width
	bcs @nothing
	ldx <b_height
	adc f:ROW_START + 4,x		; C = 0
	tax
	lda f:WALL_MAP,x
	and #$00FF
	bra @put
@nothing:
	lda #0
@put:	ldx <b_cell
	sep #$20
	.a8
	sta <b_tiles,x
	rep #$20
	.a16
	dex
	bpl @tile
	lda a:PARTS + r_bits,y
	bit #BIT_PASS_44
	beq :+
	jsr passes_44
:	phk				; `ends` comes back here
	per @ended - 1
	lda a:PARTS + r_size,y
	cmp #3
	bcc :+
	jmp large
:	jmp four
@ended:	tyx				; D = 0, Y = the part. A place before the room in x or y is not kept: r_from_high could mean two of them
	lda a:PARTS + r_from_high,x
	bpl @done
	stz a:PARTS + r_mode,x
	stz a:PARTS + r_box_w,x
	lda b_from_y			; from above the room a part can be moved up to 80 pixels down, which looks like 48 up
	bpl @done
	lda b_y
	sec
	sbc b_from_y
	cmp #$8001
	bcc @done
	cmp #$A001
	bcs @done
	inc a:PARTS + r_y + 2,x
@done:	rtl

.assert ^walls_begin = ^*, lderror, "The walls of the bosses call each other with jsr: they have to lie in one bank"

; ---------------------------------------------------------------- tables, read with DB = this bank
; The tiles' middles, from the first tile on
cell_x:
.repeat 4
	.word .loword(-TILE), 0, TILE, 2 * TILE
.endrepeat
cell_y:
.repeat 4, R
	.repeat 4
	.word .loword((R - 1) * TILE)
	.endrepeat
.endrepeat
; What a tile can do, by its attribute (the original's table at 0x47392E): not the list of the objects
tile_acts:
.repeat 256, N
	.if N = 5 || N = $41 || N = $43 || N = $44
	.byte ACT_BLOCK
	.elseif N = 2 || N = $60 || N = $61 || N = $64
	.byte ACT_BLOCK | ACT_WATER
	.elseif N >= $50 && N <= $57
	.byte ACT_SLOPE
	.elseif N >= $70 && N <= $77
	.byte ACT_SLOPE | ACT_WATER
	.else
	.byte 0
	.endif
.endrepeat
	.byte 0
; For each pixel from -87 to 40 where the left side or the top is (as a number from 0 to 127), and from -25 to 102 where the last bit of the right
; side or the bottom is: which of the four columns or rows begin early enough and reach far enough. Blocks leave a part with its middle from -8 - back
; to 8 + back, slopes from -24 - bottom to 40 + top: the limits of the hit boxes come from there
.assert UNIT = 512, error, "These tables count pixels of 512"
ACT_SIDES	= ACT_LEFT | ACT_RIGHT
ACT_ENDS	= ACT_UP | ACT_DOWN
.macro LOWER side, across, slope
.repeat 128, P
EDGE .set P - 128 * (P >= 41)
.repeat 4, C
	.byte (side * (EDGE >= 16 * (C - 1) && EDGE <= 16 * (C - 1) + 7)) | (ACT_BLOCK - side - across) | (across * (EDGE <= 16 * (C - 1) + 4)) | (ACT_WATER * (EDGE <= 16 * (C - 1) + 5)) | (ACT_SLOPE * (EDGE <= 16 * (C - 1) + slope))
.endrepeat
.endrepeat
.endmacro
.macro UPPER side, across, slope
.repeat 128, P
EDGE .set P - 128 * (P >= 103)
.repeat 4, C
	.byte (side * (EDGE >= 16 * (C - 1) - 8 && EDGE <= 16 * (C - 1) - 1)) | (ACT_BLOCK - side - across) | (across * (EDGE >= 16 * (C - 1) - 5)) | (ACT_WATER * (EDGE >= 16 * (C - 1) - 6)) | (ACT_SLOPE * (EDGE >= 16 * (C - 1) - slope))
.endrepeat
.endrepeat
.endmacro
lower_x:	LOWER ACT_LEFT, ACT_ENDS, 8
upper_x:	UPPER ACT_RIGHT, ACT_ENDS, 9
lower_y:	LOWER ACT_UP, ACT_SIDES, 7
upper_y:	UPPER ACT_DOWN, ACT_SIDES, 8
