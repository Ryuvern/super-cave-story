; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The room for the walls: WALL_MAP with the attribute of each tile, and NEAR_MAP, which says for each tile what the 2 x 2 tiles from it
; on look like and how far around it stays so (NEAR_*, engine.inc). Made when a room begins; a changed tile corrects only its
; surroundings.
;
; Both maps have a rim of empty tiles, 2 columns and 2 rows, so that no test has to ask for the edge. The 2 columns stand between the
; rows and serve as the rim on the right of one and on the left of the next.
;
; For all routines here: SA-1, A and X 16 bits, and A, X, Y and the flags are lost unless a head says "keeps". The entries for the others (make_maps,
; set_tile, change_tile, change_column) want DB = 0. Those that work on the maps want them within reach, as MAP_BANK sets it up and GAME_BANK ends it:
; DB = $41 for the maps, D = VARS for the engine's variables, V(name). Where a routine takes or leaves A with 8 bits its head says so.
.include "engine.inc"
.segment "ENGINE"

; Variables through D = VARS, data through DB = $41
VARS	= $3200
.define V(name)	<(name - VARS)
.define NEAR_AT(n) .loword(NEAR_MAP + (n))
.define WALL_AT(n) .loword(WALL_MAP + (n))

CLASS_BLOCK	= 2			; two entries of class_of, as in cells.s
CLASS_WATER	= 6

.macro MAP_BANK
	pea $4141
	plb
	plb
	lda #VARS
	tcd
.endmacro
.macro GAME_BANK
	pea 0
	plb
	plb
	lda #0
	tcd
.endmacro

; A = A * 16 pixels, as x and y are from their second byte on
.macro TIMES_MID
	.repeat MID_SHIFT
	asl a
	.endrepeat
.endmacro
.macro MID_OF_TILES from, to
	lda from
	TIMES_MID
	sta to
.endmacro
; to (4 bytes) = tile A * 16 pixels
.macro TILE_PLACE to
	pha
	.repeat 16 - TILE_SHIFT
	lsr a
	.endrepeat
	sta to + 2
	pla
	xba
	and #$FF00
	.repeat TILE_SHIFT - 8
	asl a
	.endrepeat
	sta to
.endmacro

; The code for the maps lies beside the engine's bank, which is full: called with jsl, 6 bytes and 13 cycles
.segment "ENGINE"
; make_maps: the near entry of far_make_maps
make_maps:
	jsl far_make_maps
	rts
.segment "ENGINE_DATA"
; far_make_maps: WALL_MAP, NEAR_MAP and ROW_START for a new room, from BLOCK_MAP, TILE_KINDS, map_width and map_height. Then all boxes are void. D =
; 0, DB = 0, and so afterwards. Changes A, X, Y, t_1 to t_3, t_5, t_6, t_8, map_pitch, map_right, map_bottom, cell_at
far_make_maps:
	lda map_width
	inc a
	inc a
	sta map_pitch
	MID_OF_TILES map_width, map_right
	MID_OF_TILES map_height, map_bottom
	; The places of the 9 tiles in the original's order
	ldy #16
@places:
	lda order_y,y
	tax
	lda #0
@one_row_down:
	dex
	bmi @row_known
	clc
	adc map_pitch
	bra @one_row_down
@row_known:
	clc
	adc order_x,y
	sta cell_at,y
	dey
	dey
	bpl @places
	; Where the rows begin, from row -2 on
	lda map_height
	clc
	adc #4
	tay
	ldx #0
	lda #2
@rows:
	sta f:ROW_START,x
	clc
	adc map_pitch
	inx
	inx
	dey
	bne @rows
	sta t_8				; bytes used by the maps
	; Empty tiles everywhere, then the room
	MAP_BANK
	ldx V(t_8)
@clear:
	stz WALL_AT(0),x
	dex
	dex
	bpl @clear
	stz WALL_AT(0)
	stz V(t_1)			; from here in BLOCK_MAP
	lda V(map_height)
	sta V(t_2)
	lda V(map_pitch)
	asl a
	inc a
	inc a
	tay				; tile 0, 0
@row:
	lda V(map_width)
	sta V(t_3)
@tile:
	ldx V(t_1)
	lda f:BLOCK_MAP,x
	and #$00FF
	inx
	stx V(t_1)
	tax
	lda f:TILE_KINDS,x
	sep #$20
	.a8
	sta WALL_AT(0),y
	rep #$20
	.a16
	iny
	dec V(t_3)
	bne @tile
	iny
	iny
	dec V(t_2)
	bne @row
	; What the tiles look like, for each of them and the rim
	lda V(t_8)
	sec
	sbc V(map_pitch)
	dec a
	dec a
	tax
@codes:
	jsr near_code
	dex
	bpl @codes
	; How far it stays so: first from the upper left on, then back
	lda V(map_pitch)
	asl a
	inc a
	inc a
	tax
	lda V(map_height)
	sta V(t_2)
@down:
	lda V(map_width)
	sta V(t_3)
@right:
	jsr spread_down
	inx
	dec V(t_3)
	bne @right
	inx
	inx
	dec V(t_2)
	bne @down
	lda V(map_height)
	sta V(t_2)
@up:
	dex
	dex
	lda V(map_width)
	sta V(t_3)
@left:
	dex
	jsr spread_up
	dec V(t_3)
	bne @left
	dec V(t_2)
	bne @up
	GAME_BANK
	lda #BOXES_ALL
	sta boxes_void
	rtl

; near_code: the entry of tile X, without how far it reaches. DB = $41, D = VARS. Keeps X. Changes A, Y, t_5, t_6.
near_code:
	txa				; the four tiles: X, the one beside it, and the two below them
	clc
	adc V(map_pitch)
	tay
	lda WALL_AT(0),x
	ora WALL_AT(0),y
	beq @free
	cmp #$0505			; often: all four are blocks, inside of the ground
	bne @tiles
	lda WALL_AT(0),x
	and WALL_AT(0),y
	cmp #$0505
	bne @tiles
	lda #NEAR_BLOCKS + 15
	bra @store
@free:	lda #NEAR_FREE + 1
	bra @store
@tiles:
	phx
	stz V(t_5)			; a bit for each plain block
	stz V(t_6)			; the same for water
	lda WALL_AT(0),y
	pha
	lda WALL_AT(0),x
	pha
	ldy #1
@one:					; four bytes on the stack, the first one at 1,s
	pla
	sep #$20
	.a8
	xba
	pha
	rep #$20
	.a16
	xba
	and #$00FF
	tax
	lda f:class_of,x
	and #$00FF
	beq @empty
	cmp #CLASS_BLOCK
	beq @block
	cmp #CLASS_WATER
	bne @mixed
	tya
	tsb V(t_6)
	bra @empty
@block:	tya
	tsb V(t_5)
@empty:
	tya
	asl a
	tay
	cpy #16
	bcc @one
	plx
	lda V(t_6)			; water in all four, in none of them, or something mixed
	beq @blocks
	cmp #15
	bne @mix
	lda #NEAR_WATER + 1
	bra @store
@blocks:
	lda V(t_5)
	beq @free			; attributes that are nothing for an object
	cmp #12
	beq @floor
	ora #NEAR_BLOCKS
	bra @store
@floor:	lda #NEAR_FLOOR + 1
	bra @store
@mixed:	; take the rest from the stack
	tya
@drop:	cmp #8
	bcs @dropped
	asl a
	tay
	sep #$20
	pla
	rep #$20
	tya
	bra @drop
@dropped:
	plx
	bra @current
@mix:	lda #NEAR_MIXED
@store:
	sep #$20
	.a8
	sta NEAR_AT(0),x
	rep #$20
	.a16
	rts
@current:
	lda WALL_AT(0),x		; the same current four times?
	sta V(t_5)
	xba
	cmp V(t_5)
	bne @not
	txa
	clc
	adc V(map_pitch)
	tay
	lda WALL_AT(0),y
	cmp V(t_5)
	bne @not
	and #$00FF
	phx
	tax
	lda f:class_of,x
	plx
	and #$00FF
	sec
	sbc #CLASS_CURRENT
	bcc @not
	asl a
	ora #NEAR_CURRENT
	bra @store
@not:	jmp @mix

; The distance to where something else begins is one more than the smallest of the neighbours', if those are of the same kind
; (NEAR_FREE, NEAR_FLOOR, NEAR_WATER); a neighbour of another kind counts 0. A floor asks only to the left and right.
; t_5 = kind, t_6 = smallest so far. A8.
.macro NEIGHBOUR offset, index, nearest
	lda NEAR_AT(offset),index
	sec
	sbc V(t_5)
	beq nearest			; cannot be: the numbers begin with 1
	cmp #NEAR_MOST + 1
	bcs nearest			; something else begins right there
	cmp V(t_6)
	bcs :+
	sta V(t_6)
:
.endmacro
; spread_down, spread_up: how far around tile X it stays as it is. The way down goes from the upper left on and asks the neighbours to the left and
; above; the way back up asks those to the right and below and makes the number smaller where they are nearer. DB = $41, D = VARS. A16. Keep X. Change
; A, Y, t_5, t_6
.macro SPREAD name, offset, back
name:
	sep #$20
	.a8
	lda NEAR_AT(0),x
	beq @done
	cmp #NEAR_BLOCKS
	bcs @current
	pha				; its kind, and what the search begins with: the way back starts from what the way down has found
	and #$C0
	sta V(t_5)
	pla
	.if back
	and #$3F
	dec a
	beq @done			; it cannot get smaller
	.else
	lda #NEAR_MOST - 1
	.endif
@least:	sta V(t_6)
	NEIGHBOUR offset, x, @nearest
	lda V(t_5)
	cmp #NEAR_FLOOR
	beq @store
	rep #$20
	.a16
	txa				; then the three entries in the row above, on the way back below
	.if back
	clc
	adc V(map_pitch)
	.else
	sec
	sbc V(map_pitch)
	.endif
	tay
	sep #$20
	.a8
	NEIGHBOUR -1, y, @nearest
	NEIGHBOUR 0, y, @nearest
	NEIGHBOUR 1, y, @nearest
@store:
	lda V(t_6)
	sec
	adc V(t_5)
	sta NEAR_AT(0),x
@done:
	rep #$20
	.a16
	rts
	.a8
@nearest:
	lda #0
	sta V(t_6)
	bra @store
@current:
	cmp #NEAR_CURRENT
	bcc @out
	pha				; the numbers begin with 0 there, so the kind is one less
	and #.lobyte(~(NEAR_MOST - 1))
	dec a
	sta V(t_5)
	pla
	.if back
	and #NEAR_MOST - 1
	beq @out
	.else
	lda #NEAR_MOST - 1
	.endif
	jmp @least
@out:	jmp @done
	.a16
.endmacro
	SPREAD spread_down, -1, 0
	SPREAD spread_up, 1, 1

; nine_tiles: the entries of the 2 x 2 tiles around tile X, the four that look at it, from the nine tiles that they look at. Out: t_4 = 1: one of them
; was NEAR_FREE before and is not any more, + 2: the same for NEAR_WATER. What was a floor is dealt with here, since that asks only to the sides. D =
; VARS, DB = $41; in: A8, out: A16, t_8 = the tile. Changes A, X, Y, t_5 to t_7, w_1. About 400 cycles
QUADS	= t_5				; for each of the three rows its two pairs of tiles: 2 bits for each tile (quad_of), 6 bytes
NEW	= w_1				; the entry as it is now
.macro ROW_OF_TILES row
	lda WALL_AT(0),y
	tax
	lda f:quad_of,x
	sta V(NEW)
	lda WALL_AT(1),y
	tax
	lda f:quad_of + 256,x		; the same, two bits further up
	ora V(NEW)
	sta V(QUADS + 2 * row)
	lda f:quad_of,x
	sta V(NEW)
	lda WALL_AT(2),y
	tax
	lda f:quad_of + 256,x
	ora V(NEW)
	sta V(QUADS + 2 * row + 1)
.endmacro
.macro NEXT_ROW
	rep #$21
	.a16
	tya
	adc V(map_pitch)
	tay
	lda #0				; the upper half of A stays 0 for the indices
	sep #$20
	.a8
.endmacro
.macro ENTRY row, column
	lda V(QUADS + 2 * row + 2 + column)
	asl a
	asl a
	asl a
	asl a
	ora V(QUADS + 2 * row + column)
	tax
	lda f:near_of,x
	jsr entry
.endmacro
nine_tiles:
	.a8
	stx V(t_8)
	rep #$20
	.a16
	txa
	clc
	sbc V(map_pitch)		; the tile above it to the left
	tay
	pha
	stz V(t_4)
	lda #0
	sep #$20
	.a8
	ROW_OF_TILES 0			; the nine tiles, two bits for each
	NEXT_ROW
	ROW_OF_TILES 1
	NEXT_ROW
	ROW_OF_TILES 2
	ply
	ENTRY 0, 0			; and the four entries that look at them
	iny
	ENTRY 0, 1
	NEXT_ROW
	dey
	ENTRY 1, 0
	iny
	ENTRY 1, 1
	rep #$20
	.a16
	rts
; entry: A = what entry Y is now. It is written, and t_4 notes when an open space or water ends there. A8. Keeps X, Y. Changes A, w_1
entry:	.a8
	cmp NEAR_AT(0),y
	beq @out
	sta V(NEW)
	lda NEAR_AT(0),y
	beq @new
	cmp #NEAR_BLOCKS
	bcs @new			; nothing around looks at these; for currents see no_currents
	eor V(NEW)
	and #$C0
	bne @other
	lda V(NEW)
	bne @out			; as before, and it reaches as far as before
@other:	lda NEAR_AT(0),y		; open space gives 1, water 2; a floor is dealt with below
	and #$C0
	asl a
	bmi @floor
	rol a				; 0 -> 1, 128 -> 2
	inc a
	ora V(t_4)
	sta V(t_4)
@new:	lda V(NEW)
	sta NEAR_AT(0),y
@out:	rts
@floor:	; only the floor in the same row counts, and only up to where it ends
	.repeat NEAR_MOST - 1, N
	lda NEAR_AT(N + 1),y
	cmp #NEAR_FLOOR + N + 2
	bcc @left
	cmp #NEAR_FLOOR + NEAR_MOST + 1
	bcs @left
	lda #NEAR_FLOOR + N + 1
	sta NEAR_AT(N + 1),y
	.endrepeat
@left:	.repeat NEAR_MOST - 1, N
	lda NEAR_AT(-N - 1),y
	cmp #NEAR_FLOOR + N + 2
	bcc @new
	cmp #NEAR_FLOOR + NEAR_MOST + 1
	bcs @new
	lda #NEAR_FLOOR + N + 1
	sta NEAR_AT(-N - 1),y
	.endrepeat
	bra @new
	.a16

; square_free, square_water: the entries around these four (t_8 = the tile), row by row from them on: an open space, or water, reaches only up to them
; now. DB = $41, D = VARS, A16. Change A, X, Y. A distance is never more than one larger than that of a neighbour of the same kind. So: when a row has
; none that reaches as far as here, no further row has one, and to the sides it is the same. ROW_AROUND: entry Y is in the left column of the four,
; `away` rows above or below them. X <> 0: there was one. A8
.macro REACHES column, far, kind, no
	lda NEAR_AT(column),y
	cmp #kind + far + 1
	bcc no
	cmp #kind + NEAR_MOST + 1
	bcs no
	lda #kind + far
	sta NEAR_AT(column),y
	tyx
.endmacro
.macro ROW_AROUND away, kind
	.local @left, @end
	.a8
	.repeat 2 * away + 2, C		; those that are `away` tiles away
	.scope
	REACHES C - away, away + (away = 0), kind, @next
@next:
	.endscope
	.endrepeat
	.repeat NEAR_MOST - 1 - away, C	; and outwards, a tile further each
	REACHES 2 + away + C, away + 1 + C, kind, @left
	.endrepeat
@left:	.repeat NEAR_MOST - 1 - away, C
	REACHES -(away + 1 + C), away + 1 + C, kind, @end
	.endrepeat
@end:	rts
.endmacro
.macro SQUARE name, kind
	.local @down, @end
	.ident(.concat(name, "_0")): ROW_AROUND 0, kind
	.ident(.concat(name, "_1")): ROW_AROUND 1, kind
	.ident(.concat(name, "_2")): ROW_AROUND 2, kind
	.ident(.concat(name, "_3")): ROW_AROUND 3, kind
	.assert NEAR_MOST = 4, error
	.a16
.ident(name):
	lda V(t_8)			; the row of the upper two entries, then up to three above it: a row that has none that reaches as far as here is the last
	clc
	sbc V(map_pitch)
	tay
	sep #$20
	.a8
	jsr .ident(.concat(name, "_0"))
	.repeat 3, N
	rep #$20
	.a16
	tya
	sec
	sbc V(map_pitch)
	tay
	ldx #0
	sep #$20
	.a8
	jsr .ident(.sprintf("%s_%d", name, N + 1))
	cpx #0
	beq @down
	.endrepeat
@down:	ldy V(t_8)			; the same from the row of the lower two entries down
	dey
	jsr .ident(.concat(name, "_0"))
	.repeat 3, N
	rep #$21
	.a16
	tya
	adc V(map_pitch)
	tay
	ldx #0
	sep #$20
	.a8
	jsr .ident(.sprintf("%s_%d", name, N + 1))
	cpx #0
	beq @end
	.endrepeat
@end:	rep #$20
	.a16
	rts
.endmacro
QUADS_ROWS	= w_1			; edge: where these six rows begin, from the left column of the four on
.macro EDGE_ROWS
	lda V(t_8)
	clc
	sbc V(map_pitch)
	.repeat 3, N
	sec
	sbc V(map_pitch)
	sta V(QUADS_ROWS + 2 * N)
	.endrepeat
	lda V(t_8)
	dec a
	.repeat 3, N
	clc
	adc V(map_pitch)
	sta V(QUADS_ROWS + 6 + 2 * N)
	.endrepeat
.endmacro
.macro SQUARES_BESIDE column		; squares, but this column stays as it is
	EDGE_ROWS
	.repeat 6, N
	ldy V(QUADS_ROWS + 2 * N)
	lda NEAR_AT(column),y
	pha
	.endrepeat
	jsr squares
	EDGE_ROWS
	.repeat 6, N
	ldy V(QUADS_ROWS + 10 - 2 * N)
	sep #$20
	.a8
	pla
	sta NEAR_AT(column),y
	pla
	rep #$20
	.a16
	.endrepeat
.endmacro
; squares_left, squares_right: squares at the left or right edge of the room, where the next columns in memory belong to another row: what gets in
; there is taken back. In and out as squares. Change also w_1, w_2 and w_left to w_bottom
squares_left:
	SQUARES_BESIDE -3
	rts
squares_right:
	SQUARES_BESIDE 4
	rts
; squares: around the four entries of tile t_8 the open space and the water end nearer now. In: t_4 as nine_tiles leaves it. DB = $41, D = VARS.
; Changes A, X, Y
squares:
	lda V(t_4)
	lsr a
	bcc :+
	jsr square_free
:	lda V(t_4)
	and #2
	beq :+
	jmp square_water
:	rts
; no_currents: tile X, in a current, changes, as nearly never: all currents around it are for the test tile by tile from now on. DB = $41, D = VARS,
; A8 before and after. Keeps X. Changes A, Y, t_5, t_8
no_currents:
	stx V(t_8)
	rep #$20
	.a16
	txa
	.repeat NEAR_MOST
	clc
	sbc V(map_pitch)		; this many rows above it and columns before it
	.endrepeat
	tax
	lda #2 * NEAR_MOST
	sta V(t_5)
@row:	txa
	bmi @above			; above the map: with DB = $41 such a place is in the next bank, where the objects' records show again
	ldy #2 * NEAR_MOST
	sep #$20
	.a8
@one:	lda NEAR_AT(0),x
	cmp #NEAR_CURRENT
	bcc :+
	stz NEAR_AT(0),x
:	inx
	dey
	bne @one
	rep #$21
	.a16
	txa
	sbc #2 * NEAR_MOST - 1
@above:	clc
	adc V(map_pitch)
	tax
	dec V(t_5)
	bne @row
	ldx V(t_8)
	sep #$20
	.a8
	rts
	.a16
	SQUARE "square_free", NEAR_FREE
	SQUARE "square_water", NEAR_WATER

; far_tile: for set_tile: block t_1 at column t_2, row t_3 and Y gets into the maps, and boxes_void says which boxes that concerns. A block with the
; same attribute goes into BLOCK_MAP alone: nothing changes for the walls. DB = 0. Leaves D = 0. Changes A, X, Y, t_4 to t_8, w_1, w_2, w_left to w_bottom
far_tile:
	ldx map_width			; its place in BLOCK_MAP: row * width + column
	stx FACTOR_1
	sty FACTOR_2
	nop
	lda t_2
	clc
	adc PRODUCT
	tax
	sep #$20
	.a8
	lda t_1
	sta f:BLOCK_MAP,x
	rep #$20
	.a16
	and #$00FF
	tax
	lda f:TILE_KINDS,x
	and #$00FF
	sta t_4
	lda t_3				; the same tile in WALL_MAP: the table of the rows begins with row -2
	inc a
	inc a
	asl a
	tax
	lda f:ROW_START,x
	clc
	adc t_2
	tax				; the tile in WALL_MAP
	lda f:WALL_MAP,x
	eor t_4
	and #$00FF
	bne :+
	jmp @end
:			; the same for the walls
	MAP_BANK
	sep #$20
	.a8
	lda WALL_AT(0),x
	bpl :+				; the attributes of currents are $80 and more
	jsr no_currents
	.a8
:	lda V(t_4)
	sta WALL_AT(0),x
	.a16
	; The four entries that look at this tile, from the nine tiles that they look at. X = the tile, A8
	jsr nine_tiles
	.a16
	lda V(t_4)
	bne @around
	jmp @done			; none of them was part of an open space: nothing around has reached over this tile
@around:
	; Something is there where an open space or water was: around it both reach only so far now
	; At the left and right edge of the room the next tiles in memory belong to another row. What gets in there is taken back
	lda V(t_2)
	cmp #2
	bcc @left
	inc a
	cmp V(map_width)
	bcs @right
	jsr squares
	bra @done
@left:	jsr squares_left
	bra @done
@right:	jsr squares_right
@done:
	GAME_BANK
	; Everything between the tiles that changed in this step: which boxes that concerns, void_boxes finds out for all of them at once
	lda t_2
	TIMES_MID
	tax
	lda t_3
	TIMES_MID
	ldy boxes_void
	beq @first
	cpy #BOXES_TOLD			; those before are known: this one begins anew
	bne @wider
@first:	stx void_left
	stx void_right
	sta void_top
	sta void_bottom
	lda #BOXES_BETWEEN
	sta boxes_void
	rtl
@wider:
	cmp void_top			; the bounds grow to this tile
	bpl :+
	sta void_top
:	cmp void_bottom
	bmi :+
	sta void_bottom
:	txa
	cmp void_left
	bpl :+
	sta void_left
:	cmp void_right
	bmi @end
	sta void_right
@end:	rtl

; far_column: for change_column: the walls of a whole column at once. BLOCK_MAP has the blocks already; t_1 = the block, t_2 = the column, t_3 = the
; first row, t_4 = how many. Tile by tile each entry of NEAR_MAP would be made twice and all around it limited seven times: here each is made once,
; and what reaches over a row is limited in this row, only above the first tile and below the last one in the rows around, too. 700 cycles a tile
; instead of 2,000. DB = 0. Leaves D = 0. Changes A, X, Y, t_4 to t_8, w_1, w_2, w_left to w_bottom, w_masks
C_KIND		= w_masks		; none of these are used by what is called here
C_FIRST		= w_masks + 2		; the first tile
C_ROWS		= w_masks + 4		; how many
C_LEFT		= w_masks + 6
C_CHANGED	= w_masks + 8
C_TOP		= w_masks + 10		; the first entry that looks at them, and the last one
C_BOTTOM	= w_masks + 12
C_AT		= w_masks + 14
.macro ENDS_BESIDE column		; column_ends, but this column stays as it is: see squares_left
	lda V(C_TOP)			; the six rows around, whose entries in this column are kept on the stack
	.repeat 3, N
	sec
	sbc V(map_pitch)
	sta V(QUADS_ROWS + 2 * N)
	.endrepeat
	lda V(C_BOTTOM)
	.repeat 3, N
	clc
	adc V(map_pitch)
	sta V(QUADS_ROWS + 6 + 2 * N)
	.endrepeat
	.repeat 6, N
	ldy V(QUADS_ROWS + 2 * N)
	lda NEAR_AT(column),y
	pha
	.endrepeat
	jsr column_ends
	.repeat 6, N
	ldy V(QUADS_ROWS + 10 - 2 * N)
	sep #$20
	.a8
	pla
	sta NEAR_AT(column),y
	pla
	rep #$20
	.a16
	.endrepeat
.endmacro
far_column:
	lda t_1
	and #$00FF
	tax
	lda f:TILE_KINDS,x
	and #$00FF
	sta C_KIND
	lda t_3				; the first tile's place in WALL_MAP
	inc a
	inc a
	asl a
	tax
	lda f:ROW_START,x
	clc
	adc t_2
	sta C_FIRST
	tax
	MAP_BANK
	lda V(t_4)
	sta V(C_ROWS)
	sta V(C_LEFT)
	stz V(C_CHANGED)
	stz V(t_4)
@tiles:	sep #$20
	.a8
	lda WALL_AT(0),x
	cmp V(C_KIND)
	beq @same
	cmp #$80
	bcc :+				; the attributes of currents are $80 and more
	jsr no_currents
	.a8
:	lda V(C_KIND)
	sta WALL_AT(0),x
	inc V(C_CHANGED)
@same:	rep #$21
	.a16
	txa
	adc V(map_pitch)
	tax
	dec V(C_LEFT)
	bne @tiles
	; X = the tile below the last one
	dec a
	sec
	sbc V(map_pitch)
	sta V(C_BOTTOM)
	lda V(C_CHANGED)
	bne :+
	GAME_BANK
	rtl
:	; The entries, two in each row, from the one above the first tile on
	lda V(C_ROWS)
	inc a
	sta V(C_LEFT)
	lda V(C_FIRST)
	clc
	sbc V(map_pitch)
	sta V(C_TOP)
	tay
	lda #0
	sep #$20
	.a8
	ROW_OF_TILES 0
@entries:
	NEXT_ROW
	.a8
	ROW_OF_TILES 1
	rep #$20
	.a16
	tya
	sec
	sbc V(map_pitch)
	tay
	lda #0
	sep #$20
	.a8
	ENTRY 0, 0
	iny
	ENTRY 0, 1
	rep #$21
	.a16
	lda V(QUADS + 2)		; the lower tiles are the upper ones of the next row
	sta V(QUADS)
	tya
	adc V(map_pitch)
	dec a
	tay
	lda #0
	sep #$20
	.a8
	dec V(C_LEFT)
	bne @entries
	rep #$20
	.a16
	lda V(t_4)
	lsr a
	bcs :+
	jmp @water
:	; Something is there where an open space was: in the rows of the column it reaches only to its sides
	ldy V(C_TOP)
	lda V(C_ROWS)
	inc a
	sta V(C_LEFT)
@rows:	sep #$20
	.a8
	jsr square_free_0
	rep #$21
	.a16
	tya
	adc V(map_pitch)
	tay
	dec V(C_LEFT)
	bne @rows
	lda V(t_2)
	cmp #2
	bcc @left
	inc a
	cmp V(map_width)
	bcs @right
	jsr column_ends
	bra @water
@left:	jsr ends_left
	bra @water
@right:	jsr ends_right
@water:	lda V(t_4)
	and #2
	beq @done
	jsr column_water
@done:	GAME_BANK
	lda t_2
	TIMES_MID
	tax
	lda t_3
	clc
	adc C_ROWS
	dec a
	TIMES_MID
	tay
	lda t_3
	TIMES_MID
	; X = the column, A = the first row, Y = the last one: as in far_tile
	pha
	lda boxes_void
	beq @first
	cmp #BOXES_TOLD
	bne @wider
@first:	lda #BOXES_BETWEEN
	sta boxes_void
	stx void_left
	stx void_right
	pla
	sta void_top
	sty void_bottom
	rtl
@wider:	pla
	cmp void_top
	bpl :+
	sta void_top
:	tya
	cmp void_bottom
	bmi :+
	sta void_bottom
:	txa
	cmp void_left
	bpl :+
	sta void_left
:	cmp void_right
	bmi :+
	sta void_right
:	rtl
; column_ends: above the first tile and below the last one an open space ends nearer now: like square_free. In: C_TOP, C_BOTTOM. DB = $41, D = VARS,
; A16. Changes A, X, Y
column_ends:
	ldy V(C_TOP)			; upwards, until a row has none that reaches as far as here; then the same downwards
	.repeat 3, N
	rep #$20
	.a16
	tya
	sec
	sbc V(map_pitch)
	tay
	ldx #0
	sep #$20
	.a8
	jsr .ident(.sprintf("square_free_%d", N + 1))
	cpx #0
	beq @down
	.endrepeat
@down:	ldy V(C_BOTTOM)
	.repeat 3, N
	rep #$21
	.a16
	tya
	adc V(map_pitch)
	tay
	ldx #0
	sep #$20
	.a8
	jsr .ident(.sprintf("square_free_%d", N + 1))
	cpx #0
	beq @end
	.endrepeat
@end:	rep #$20
	.a16
	rts
; ends_left, ends_right: column_ends at the left or right edge of the room, as squares_left and squares_right. Change also w_1, w_2 and w_left to
; w_bottom
ends_left:
	ENDS_BESIDE -3
	rts
ends_right:
	ENDS_BESIDE 4
	rts
; column_water: water was there: no column of the game falls into water, so tile by tile. In: C_FIRST, C_ROWS. DB = $41, D = VARS. Changes A, X, Y,
; t_4, t_8, C_LEFT, C_AT and what squares_left does
column_water:
	lda V(C_ROWS)
	sta V(C_LEFT)
	lda V(C_FIRST)
	sta V(C_AT)
@tile:	lda V(C_AT)
	sta V(t_8)
	lda #2
	sta V(t_4)
	lda V(t_2)			; at the edges of the room the columns beside it belong to other rows
	cmp #2
	bcc @left
	inc a
	cmp V(map_width)
	bcs @right
	jsr squares
	bra @next
@left:	jsr squares_left
	bra @next
@right:	jsr squares_right
@next:	lda V(C_AT)
	clc
	adc V(map_pitch)
	sta V(C_AT)
	dec V(C_LEFT)
	bne @tile
	rts

.segment "ENGINE"
; set_tile: block A at column X, row Y. The maps and the walls know it at once; for the picture there is an EVENT_TILE.
; In the surroundings the distances get smaller where the new tile is nearer. They don't grow again when something disappears: that
; costs an object a new box now and then, never a wrong one. A16, X16, DB = 0, D = any. Changes everything but D. 1,035 cycles for the middle one of
; the game's tiles, 3,718 at most.
set_tile:
	phd
	sta t_1
	stx t_2
	sty t_3
	jsl far_tile
	lda #EVENT_TILE
	.assert EVENT_TILE <> 0, error
	sta tiles_changed		; the shots look at all their tiles again
	ldy t_1
	jsr event_new
	bcs :+
	lda t_2
	sta f:EVENTS + 4,x
	lda t_3
	sta f:EVENTS + 8,x
:	pld				; who rests beside it wakes in void_boxes
	rts

; change_tile: like set_tile, with three clouds of smoke at that place. A block that is there already is no change: nothing happens, no smoke
; either. 0x413A60. 45 cycles for nothing. In: as set_tile. Changes everything but D, new_* as well
change_tile:
	pha
	phx
	phy
	lda map_width
	sta FACTOR_1
	sty FACTOR_2			; row * width
	txa
	clc
	adc PRODUCT
	tax
	lda f:BLOCK_MAP,x
	eor 5,s
	and #$00FF
	bne @new
	ply
	plx
	pla
	rts
@new:	lda 3,s
	tax
	lda 5,s
	jsr set_tile
	pla
	TILE_PLACE new_y
	pla
	TILE_PLACE new_x
	pla
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
	.ifdef POOLS
	lda #0
	tay
	ldx #3
	jmp pool_burst
	.else
	lda #3
@smoke:
	pha
	ldy #0
	lda #TYPE_CLOUD
	jsr create_object
	pla
	dec a
	bne @smoke
	rts
	.endif

; change_column: change_tile with block A at column X for t_4 tiles from row Y down: a wall that falls (type 354). The same blocks, events and clouds
; in the same order. 20 blocks into open space with the pool's 24 clouds: 30,900 cycles, tile by tile 55,600. Changes everything but
; D, new_* as well; t_1 to t_4 are block, column, row and number again before the walls are made
change_column:
	sta t_1
	phy				; 13: the first row
	lda t_4
	pha				; 11: how many
	phy				; 9: this row
	phx				; 7
	lda t_1
	pha				; 5: the block
	lda t_4
	pha				; 3: how many are left
	lda map_width
	sta FACTOR_1
	sty FACTOR_2
	txa
	clc
	adc PRODUCT
	pha				; 1: its place in BLOCK_MAP
	tya
	TILE_PLACE new_y
	txa
	TILE_PLACE new_x
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
@row:	lda 1,s				; the same block there already: no event and no smoke
	tax
	lda f:BLOCK_MAP,x
	eor 5,s
	and #$00FF
	beq @next
	lda 5,s
	tay
	sep #$20
	.a8
	sta f:BLOCK_MAP,x
	rep #$20
	.a16
	lda #EVENT_TILE
	sta tiles_changed
	jsr event_new
	bcs :+
	lda 7,s
	sta f:EVENTS + 4,x
	lda 9,s
	sta f:EVENTS + 8,x
:	.ifdef POOLS
	lda #0
	tay
	ldx #3
	jsr pool_burst
	.else
	.repeat 3
	ldy #0
	lda #TYPE_CLOUD
	jsr create_object
	.endrepeat
	.endif
@next:	lda 1,s				; a row further down
	clc
	adc map_width
	sta 1,s
	lda 9,s
	inc a
	sta 9,s
	TILE_PLACE new_y
	lda 3,s
	dec a
	sta 3,s
	bne @row
	pla				; t_1 to t_4 again, for the maps
	pla
	pla
	sta t_1
	pla
	sta t_2
	pla
	pla
	sta t_4
	pla
	sta t_3
	phd
	jsl far_column
	pld
	rts

.segment "ENGINE_DATA"
; What a tile is for NEAR_MAP: 0 nothing, 1 a plain block, 2 water, 3 anything else. As class_of (cells.s)
.macro QUAD_OF N, shift
	.if N = 5 || N = 3 || N = $41 || N = $43
	.byte 1 << shift
	.elseif N = 2 || N = $60 || N = $62
	.byte 2 << shift
	.elseif N = 4 || N = $61 || N = $64 || N = $44 || (N >= $50 && N <= $57) || (N >= $70 && N <= $77) || (N >= $80 && N <= $83) || (N >= $A0 && N <= $A3)
	.byte 3 << shift
	.else
	.byte 0
	.endif
.endmacro
quad_of:
.repeat 256, N
	QUAD_OF N, 0
.endrepeat
.repeat 256, N
	QUAD_OF N, 2
.endrepeat
; ... and the entry for four of them: upper left, right, lower left, right, from the lowest two bits on
near_of:
.repeat 256, N
	.if N = $AA
	.byte NEAR_WATER + 1
	.elseif N & $AA
	.byte NEAR_MIXED
	.elseif N = 0
	.byte NEAR_FREE + 1
	.elseif N = $50
	.byte NEAR_FLOOR + 1
	.else
	.byte NEAR_BLOCKS | N & 1 | (N & 4) >> 1 | (N & $10) >> 2 | (N & $40) >> 3
	.endif
.endrepeat
.segment "NEAR_DATA"
order_x:	.word 0, 1, 0, 1, 2, 2, 2, 0, 1
order_y:	.word 0, 0, 1, 1, 0, 1, 2, 2, 2
