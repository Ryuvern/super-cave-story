; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; A boss's body on layer 2, or, where the room is layer 2 (level_layer), on layer 1: only the registers are others. The left half of the layer's map of
; 64 x 32 entries has pictures one above the other, and HDMA channel 5 says for each band of lines which of them it shows and where; the other half is
; empty, for the lines between them. So the body moves without a word of the map being sent, and pictures of other parts can use the lines that it
; leaves free.
; The order in a frame: layer_begin, boss_body (his own lines), then the parts in their order: body_turn where the body stands in it, layer_free and
; free_strips for a part whose picture can be on the layer (picture.s); at last layer_end. The tables are make_looks.py's. All: SA-1, A16, X16;
; D = $3000, DB = $41 where nothing else is said. A, X, Y and the scratch words l_x to l_b are lost, but where a head says that they are kept.
.p816
.smart -
.include "platform.inc"
.include "fx.inc"
.include "drawing.inc"
.import up_left, up_next, part_corner
.import boss_pictures, boss_layers, boss_sets, other_body
.import back_boss, back_boss_gone, room_number : far
.import behind_colours : far, behind_bits : far, behind_from : far, behind_to : far	; the interface's (src/ui/ui.s): the room's picture on layer 3, on his lines
.import view_x : abs, view_y : abs
.import boss_there : abs
.import cut_blocks : far, cut_places : far
.export cut_wanted
.export boss_mark : far
.export layer_begin, layer_end, boss_body, body_turn, boss_layer_start, layer_free, free_strips, send, boss_waits

T		= ^boss_layers << 16		; f:T + LAYER_...,x with X = an address in the tables' bank
BAND_MOST	= 127				; lines in one entry of an HDMA table
NO_LINES	= .loword(-512)			; above everything that is on the screen in part
SHORT_PLACE	= PKT_FX + FX_TABLES + WINDOW_BYTES	; where a sky has its bands: no room has both
SHORT_BYTES	= 5 * 5 + 1
LONG_BYTES	= (BANDS_MAX + BANDS_MAX + 1 + 3) * 5 + 1	; bands, gaps, and gaps in pieces
.assert SHORT_BYTES <= BANDS_BYTES, error, "one band and its gaps do not fit where a sky has its bands"
JOB_ROOM	= PKT_FX - 2 * JOB_BYTES		; the list of jobs has room for two while up_next is not beyond this place in the packet

boss_mark	= $410000 + bl_mark	; for the frame

; The layer's names for the scratch words
l_x		= bt_0
l_y		= bt_1
l_w		= bt_2
l_from		= bt_3
l_to		= bt_4
l_line		= bt_5
l_a		= bt_6
l_b		= bt_7

.segment "BOSSDRAW"
.a16
.i16

; boss_layer_start: the pictures of boss X / 2. boss_start calls it, in the loader's dark frame, whose packet takes 32,000 bytes: his tiles, the
; first map and the colours go with it. A boss who is sprites only has no layer in boss_layers: then only his pictures and colours are noted.
; FAR, any D, DB = 0, keeps both. In: X = 2 * boss; the parts and variables are cleared (boss_start). Changes A, X, Y, the window.
boss_layer_start:
	phd
	phb
	lda #$3000
	tcd
	pea $4141
	plb
	plb
	lda f:T + .loword(boss_pictures),x
	sta a:bl_pictures
	lda f:T + .loword(boss_sets),x
	sta a:bl_sets
	lda f:T + .loword(boss_layers),x
	sta a:bl_layer
	ldx #PART_BYTES * (PARTS_ALL - 1)
	lda #$8000			; the end of a chain: the drawing's loop comes back after one part
:	sta a:PART_AT + part_draw,x
	pha
	txa
	sec
	sbc #PART_BYTES
	tax
	pla
	bcs :-
	ldx a:bl_layer
	beq @none
	lda f:T + LAYER_EDGES,x
	sta a:bl_edges
	lda #STRIP_WALL
	sta a:bl_rows
	sta a:bl_rows + 2
	lda f:T + LAYER_SHARES,x
	cmp f:room_number
	bne :+
	inc a:bl_shares
:	lda #1
	sta a:bl_tint
	.repeat 4, N
	lda f:T + LAYER_STARTS + 2 * N,x
	sta a:bl_places + 2 * N
	.endrepeat
	lda #0				; the picture's rows of layer 3 come in their usual mode (src/ui/behind.s)
	sta f:behind_bits
	lda f:T + LAYER_JOBS,x		; how many jobs, then the jobs
	tax
	lda f:T,x
	inx
	inx
	tay
@job:	.repeat 4, N
	lda f:T + 2 * N,x
	sta <up_src + 2 * N
	.endrepeat
	phx
	lda <up_bank + 1		; JOB_KIND
	and #$00FF
	jsr send
	plx
	txa
	clc
	adc #JOB_BYTES
	tax
	dey
	bne @job
@none:	plb
	pld
	rtl

; send: the job in up_src ... up_size goes with this packet: bytes for video memory or for the colours. In: A = its kind, UP_... Out: carry set =
; refused: the packet has no room. Keeps Y. Changes A, X
send:
	phb
	pea 0
	plb
	plb
	jsl fupload
	plb
	rts

; layer_begin: a new picture: all lines are free, nothing on them is high, and which look the body has (bl_row, bl_kind). In: X = bl_layer.
; Out: X = the part with the body, carry clear; carry set = none: it is not alive, shows nothing or a look without LOOK_BODY.
layer_begin:
	stz a:bl_bands
	stz a:bl_high
	stz a:bl_row
	stz a:bl_kind
	stz a:bl_behind
	lda #NO_LINES
	sta a:bl_box + 6		; no line is in it
	lda #$FFFF
	sta a:bl_over
	stz a:bl_over + 2
	lda a:.loword(DRAWN_FRAMES)	; the half of a class that gives way last is the one whose bit is not the frame's
	inc a
	lsr a
	lda #0
	bcc :+
	lda #WHO_HALF
:	sta a:bl_hides			; what is hidden goes with the second half of the smoke, before the rings and blasts, which can be seen
	lda f:level_layer
	beq @lifts
	stz a:bl_was
	stz a:bl_cuts
	lda #WHO_BEHIND			; the room is layer 2, and its picture is cut away there (cut_table): a gap would be seen, so it goes behind the rings
	tsb a:bl_hides
	lda a:bl_edges
	beq @on				; nothing is ever lifted
@lifts:	lda a:bl_dirty
	beq @clean
	stz a:bl_dirty
	lda #$00FF			; nothing
	.repeat 28, N
	sta a:bl_strips + 2 * N
	.endrepeat
@clean:	stz a:bl_clear_h
	lda a:bl_edges
	bne @on
	jsr clear_box
@on:
	lda f:T + LAYER_PART,x
	tay
	lda a:PART_AT + part_type,y
	beq @none
	lda a:PART_AT + part_look,y
	bit #LOOK_BODY
	beq @none
	and #LOOK_PICTURE		; the row: look * 32, + 16 with LOOK_FLASH
	asl a
	sta <l_a
	lda a:PART_AT + part_look,y
	and #LOOK_FLASH
	cmp #1				; carry
	lda <l_a
	bcc :+
	inc a
	clc
:	asl a
	asl a
	asl a
	asl a
	adc f:T + LAYER_BODIES,x
	sta a:bl_row
	tax
	lda f:T + BODY_SENT,x
	bit #BODY_ASKS
	beq :+
	jsr meets_front
	bcc @all_high
	ldx #.loword(other_body)
	stx a:bl_row
	lda f:T + BODY_SENT,x
	bra :+
@all_high:
	lda #0
:	and #BODY_MIXED | BODY_LOW
	sta a:bl_kind
	sta a:bl_behind
	tyx
	clc
	rts
@none:	sec
	rts

; meets_front: does a block that stands in front of things meet a target of Monster X that lives (parts 3 to 6, 16x16 around their places)?
; Carry set = yes. Such a target is seen behind the block only when it has priority 2, and then the inside has to be low (BODY_ASKS). With the doors
; shut nobody asks. Keeps Y. Changes A, X, l_x, l_y, l_w, l_line. About 90 cycles while all four are in the box where no such block is (LAYER_CLEAR),
; as in most of the fight, else 270 for a target
FIRST_TARGET	= PART_AT + 3 * 128
.macro EDGE_OF place, by, to		; the row or column of blocks in which this side of target X is
	lda a:FIRST_TARGET + place + 1,x	; half pixels
	lsr a
	clc
	adc #.loword(by)
	lsr a
	lsr a
	lsr a
	lsr a
	sta <to
.endmacro
.macro FRONT_IN_ROW row, yes		; its two blocks there. Changes A, X, Y
	lda <row
	asl a
	tax
	lda f:MAP_ROW,x
	pha
	clc
	adc <l_x
	tay
	lda a:.loword(MAP_BLOCKS),y
	and #$00FF
	asl a
	tax
	pla
	clc
	adc <l_w
	tay
	lda f:BLOCK_PICTURES,x
	bit #MAP_IN_FRONT
	bne yes
	lda a:.loword(MAP_BLOCKS),y
	and #$00FF
	asl a
	tax
	lda f:BLOCK_PICTURES,x
	bit #MAP_IN_FRONT
	bne yes
.endmacro
meets_front:
	lda f:map_fronts		; is the box as it was made?
	bne @asks
	ldx a:bl_layer
	lda a:FIRST_TARGET + 4 * 128 + part_x + 1	; his middle
	lsr a
	sec
	sbc #30
	cmp f:T + LAYER_CLEAR,x
	bcc @asks
	adc #66 - 1			; carry is set
	cmp f:T + LAYER_CLEAR + 2,x
	bcs @asks
	lda a:FIRST_TARGET + 4 * 128 + part_y + 1
	lsr a
	sec
	sbc #24
	cmp f:T + LAYER_CLEAR + 4,x
	bcc @asks
	adc #46 - 1			; carry is set
	cmp f:T + LAYER_CLEAR + 6,x
	bcs @asks
	rts				; carry is clear
@asks:	phy
	ldx #0
@target:
	lda a:FIRST_TARGET + part_type,x
	bne :+
	jmp @next
:	EDGE_OF part_x, -8, l_x
	EDGE_OF part_x, 7, l_w
	EDGE_OF part_y, -8, l_y
	EDGE_OF part_y, 7, l_line
	phx
	FRONT_IN_ROW l_y, @yes
	FRONT_IN_ROW l_line, @yes
	plx
@next:	txa
	clc
	adc #128
	tax
	cmp #4 * 128
	beq :+
	jmp @target
:	ply
	clc
	rts
@yes:	plx
	ply
	sec
	rts

; box_look: a block that stands in front came to some place (map_fronts has MAP_IN_FRONT): was it in the box? One row of the box is looked at in each
; frame, about 32 cycles for a block, and until all of them are free again there is no box. In: A = map_fronts, not 0; X = bl_layer, keeps it.
; map_fronts: 0 = free, else 1 + the next row, or BOX_TAKEN = one is there. Changes A, Y, map_fronts, l_x, l_a, l_w, l_line
BOX_TAKEN	= $4000
.assert BOX_TAKEN <> MAP_IN_FRONT, error, "map_fronts: two meanings"
box_look:
	cmp #BOX_TAKEN
	beq @none
	bit #MAP_IN_FRONT
	beq :+
	lda #1
:	sta <l_a
	lda f:T + LAYER_CLEAR,x
	lsr a
	lsr a
	lsr a
	lsr a
	sta <l_x
	lda f:T + LAYER_CLEAR + 2,x
	lsr a
	lsr a
	lsr a
	lsr a
	sta <l_w
	lda f:T + LAYER_CLEAR + 6,x
	sbc f:T + LAYER_CLEAR + 4,x	; carry is clear: a line less
	lsr a
	lsr a
	lsr a
	lsr a
	inc a
	sta <l_line			; its rows
	lda f:T + LAYER_CLEAR + 4,x
	phx
	lsr a
	lsr a
	lsr a
	lsr a
	adc <l_a			; carry is clear: whole blocks
	dec a
	asl a
	tax
	lda f:MAP_ROW,x
	tax				; its first cell
	clc
	adc <l_x
	tay
	txa
	adc <l_w
	sta <l_w			; the cell behind the last one
@block:	lda a:.loword(MAP_BLOCKS),y
	and #$00FF
	asl a
	tax
	lda f:BLOCK_PICTURES,x
	and #MAP_IN_FRONT
	bne @taken
	iny
	cpy <l_w
	bcc @block
	lda <l_a
	inc a
	cmp <l_line
	beq @more
	bcc @more
	lda #0
	bra @more
@taken:	lda #BOX_TAKEN
@more:	sta f:map_fronts
	plx
@none:	rts

; clear_box: where on the screen nothing of the level stands in front of things (LAYER_CLEAR), for lift of picture.s: a sprite that lies wholly in it
; need not ask for the blocks under it. In: X = bl_layer, keeps it. Out: bl_clear, bl_clear_w, bl_clear_h; bl_clear_h = 0: no such box is on the screen.
; Changes A, l_x, l_y, and what box_look changes while map_fronts is not 0. About 200 cycles by count.
clear_box:
	stz a:bl_clear_h
	lda f:map_fronts
	beq :+
	jmp box_look
:	lda f:T + LAYER_CLEAR,x
	sec
	sbc f:view_x
	bpl :+
	lda #0
:	sta <l_x
	lda f:T + LAYER_CLEAR + 2,x
	sec
	sbc f:view_x
	bmi @none
	cmp #SCREEN_W + 1
	bcc :+
	lda #SCREEN_W
:	sec
	sbc #15				; a sprite of 16 pixels that begins at the last one ends at the edge
	sec
	sbc <l_x
	beq @none
	bmi @none
	sta a:bl_clear_w
	lda f:T + LAYER_CLEAR + 4,x
	sec
	sbc f:view_y
	bpl :+
	lda #0
:	cmp #SCREEN_H
	bcs @none
	sta <l_y
	lda f:T + LAYER_CLEAR + 6,x
	sec
	sbc f:view_y
	bmi @none
	cmp #SCREEN_H + 15 + 1
	bcc :+
	lda #SCREEN_H + 15		; below the screen there is nothing to hide it
:	sec
	sbc #15
	sec
	sbc <l_y
	beq @none
	bmi @none
	xba
	sta a:bl_clear_h
	lda <l_y
	clc
	adc #16
	xba
	ora <l_x
	dec a
	sta a:bl_clear
@none:	rts

; boss_body: the body of the look that layer_begin has found (bl_row), at bd_x, bd_y: its picture and colours are sent when video memory has others,
; then it gets its band of lines. When the frame has no room for them the last picture stays for this frame.
boss_body:
	ldx a:bl_row
	lda f:T + BODY_W,x
	bne :+
@out:	rts				; this look shows nothing
:	jsr body_place
	bcs @out			; nothing of it is on the screen
	; The picture: is it in the map?
	lda f:T + BODY_PICTURE,x
	ldy #0
@look:	cmp a:bl_places,y
	beq body_there
	iny
	iny
	cpy #8
	bne @look
	jmp body_new
body_there:	; Y = 2 * its place in the map
	sty a:bl_last
	stx a:bl_shown
	lda f:T + BODY_TINT,x
	cmp a:bl_tint
	beq body_band
	jsr body_colours
body_band:	; X = row: its lines, l_from to l_to, are his; those behind it in the order of the parts have to know his box
	lda f:T + BODY_W,x
	sta <l_w
	lda f:room_number
	cmp #COVERED_ROOM
	bne :+
	jsr uncovered
	bcc :+
	rts
:
	lda a:bl_behind
	beq :+
	lda <l_x
	sta a:bl_box
	clc
	adc <l_w
	sta a:bl_box + 2
	lda <l_from
	sta a:bl_box + 4
	lda <l_to
	sta a:bl_box + 6
	jsr low_columns
:
	lda a:bl_last
	clc
	adc a:bl_layer
	tax
	lda f:T + LAYER_LINES,x
	jmp add_band

; low_columns: only the columns of his low tiles decide which of the sprites behind him have to go behind the picture as well: his high ones hide them
; by themselves. X = row, keeps it. Changes A, Y
low_columns:
	phx
	jsr opens_of
	beq @out
	phb
	phy
	plb
	plb
	lda a:OPEN_LOW,x
	plb
	pha
	and #$00FF
	clc
	adc <l_x
	sta a:bl_box
	pla
	xba
	and #$00FF
	clc
	adc <l_x
	bpl :+
	lda #0				; they are left of the screen: `behind` has nothing to do then
:	sta a:bl_box + 2
@out:	plx
	rts

; opens_of: X = the group of tables that make_looks.py's opens_of has for the body in row X, Z set = none; Y = its bank in both bytes
opens_of:
	txa
	ldx a:bl_layer
	sec
	sbc f:T + LAYER_BODIES,x
	lsr a
	lsr a
	pha
	lda f:T + LAYER_OPENS,x
	beq @none
	clc
	adc 1,s
	tax
	pla
	lda f:T + 2,x
	tay
	lda f:T,x
	tax
	rts
@none:	plx
	tax
	rts

; body_place: l_x, l_y, l_from, l_to = where the picture of row X is; carry set = not on the screen. Keeps X.
body_place:
	lda f:T + BODY_X0,x
	clc
	adc <bd_x
	sta <l_x
	sta a:bl_body_x
	lda f:T + BODY_Y0,x
	clc
	adc <bd_y
	sta <l_y
	sta a:bl_body_y
	lda f:T + BODY_W,x
	sta <l_w
	lda f:T + BODY_H,x
	ldy a:bl_lines			; a dying Core loses its lowest lines
	beq :+
	cmp a:bl_lines
	bcc :+
	tya
:	; falls into clip

; clip: the lines of the screen, l_from to l_to, that a picture of A lines and l_w columns has at l_x, l_y. Carry set = none. Keeps X.
clip:
	clc
	adc <l_y
	bmi @out
	beq @out
	cmp #SCREEN_H + 1
	bcc :+
	lda #SCREEN_H
:	sta <l_to
	lda <l_y
	bpl :+
	lda #0
:	sta <l_from
	cmp <l_to
	bcs @out			; below the screen
	lda <l_x
	bmi @left
	cmp #SCREEN_W
	rts				; carry = right of it
@left:	clc
	adc <l_w
	beq @out
	bpl @in
@out:	sec
	rts
@in:	clc
	rts

; body_new: the map does not have the picture of row X. A = BODY_PICTURE. It goes to the place that is not on the screen, its tiles with it.
body_new:
	lda f:T + BODY_SENT,x
	and #.loword(~(BODY_MIXED | BODY_LOW | BODY_ASKS))
	sta <l_a			; bytes of tiles
	phx
	ldx a:bl_layer
	clc
	adc f:T + LAYER_ROWS,x
	adc #2 * JOB_COST
	cmp <up_left
	bcs @late
	lda <up_next
	sec
	sbc <pkt_base
	cmp #JOB_ROOM + 1
	bcs @late
	lda a:bl_last			; the next place
	inc a
	inc a
	cmp f:T + LAYER_PLACES,x
	bcc :+
	lda #0
:	sta a:bl_last
	clc
	adc a:bl_layer
	tay
	plx
	jmp body_send
@late:	inc a:bl_late			; no room: once more what was shown last, where the body is now
	plx
	ldx a:bl_shown
	beq @nothing			; nothing was
	jsr body_place
	bcs @nothing
	jmp body_band
@nothing:
	rts

; body_send: X = row, Y = bl_layer + 2 * place
body_send:
	lda f:T + BODY_MAP,x
	sta <up_src
	lda f:T + BODY_PICTURE,x
	xba
	and #$00FF
	sta <up_bank
	phx
	tyx
	lda f:T + LAYER_LINES,x
	asl a
	asl a				; 8 lines = 32 entries
	adc #L2_MAP
	sta <up_dest
	ldx a:bl_layer
	lda f:T + LAYER_ROWS,x
	sta <up_size
	lda #UP_VRAM
	jsr send			; both have room: it was asked before
	lda <l_a
	beq @sent
	sta <up_size
	ldx a:bl_layer
	lda <up_src
	clc
	adc f:T + LAYER_ROWS,x
	sta <up_src
	lda f:T + LAYER_SENT,x
	sta <up_dest
	lda #UP_VRAM
	jsr send
@sent:	plx
	ldy a:bl_last
	lda f:T + BODY_PICTURE,x
	sta a:bl_places,y
	jmp body_there

; body_colours: X = row. Keeps X. Not sent = the old ones stay
body_colours:
	phx
	lda f:T + BODY_TINT,x
	sta <l_a
	ldx a:bl_layer
	lda f:T + LAYER_RUN + 4,x
	clc
	adc f:T + LAYER_RUN_2 + 4,x
	adc #2 * JOB_COST
	cmp <up_left
	bcs @late
	lda <up_next
	sec
	sbc <pkt_base
	cmp #JOB_ROOM + 1
	bcs @late
	.repeat 2, N
	lda f:T + LAYER_RUN + 6 * N + 4,x
	.if N
	beq @sent
	.endif
	sta <up_size
	lda f:T + LAYER_RUN + 6 * N,x
	clc
	adc <l_a
	sta <up_src
	lda f:T + LAYER_RUN + 6 * N + 2,x
	sta <up_dest
	lda f:T + LAYER_BANK,x
	sta <up_bank
	lda #UP_CGRAM
	jsr send
	ldx a:bl_layer
	.endrepeat
@sent:	lda <l_a
	sta a:bl_tint
	plx
	rts
@late:	inc a:bl_late
	plx
	rts

; add_band: show the picture whose first line in the map is A (and FREE_RIGHT) at l_x, l_y on the lines l_from to l_to. The bands stay in the
; order of their lines. Nobody comes here with BANDS_MAX bands. Changes A, X, Y, l_a, l_b.
add_band:
	pha
	and #FREE_LINE
	clc				; one less: line 1 is the first one shown
	sbc <l_y
	sta <l_a
	pla
	and #FREE_RIGHT
	beq :+
	lda #$0100
:	sec
	sbc <l_x
	and #$01FF
	sta <l_b
	ldx a:bl_bands
	beq @put
@look:	lda a:bl_band - 8 + BAND_TOP,x
	cmp <l_from
	bcc @put
	.repeat 4, N
	lda a:bl_band - 8 + 2 * N,x
	sta a:bl_band + 2 * N,x
	.endrepeat
	txa
	sbc #8				; carry is set
	tax
	bne @look
@put:	lda <l_from
	sta a:bl_band + BAND_TOP,x
	lda <l_to
	sta a:bl_band + BAND_END,x
	lda <l_b
	sta a:bl_band + BAND_H,x
	lda <l_a
	sta a:bl_band + BAND_V,x
	lda a:bl_bands
	clc
	adc #8
	sta a:bl_bands
	rts

; layer_free: a picture of sprites that may be on layer 2 instead: A = its number in the list, bd_x, bd_y = its corner. It gets the lines that no
; band has yet: all of its own, or those at one end. Out: bl_from, bl_to = the lines that need no sprites (0, 0 = none); carry set = that is all of it.
LEAST_LINES	= 16
layer_free:
	stz a:bl_from
	stz a:bl_to
	ldy a:bl_bands
	cpy #8 * BANDS_MAX
	bcs @not
	ldy a:bl_shares
	beq :+
	ldy a:bl_has
	bne :+				; the room has its picture there, until the body is on the screen or the fight begins
@not:	clc
	rts
:	asl a
	asl a
	asl a
	ldx a:bl_layer
	adc f:T + LAYER_FREE,x
	tax
	lda f:T,x
	sta <l_w
	lda f:T + 4,x
	sta <l_line
	bit #FREE_HAS_MATE
	beq :+
	lda #SCREEN_W			; the other half's picture must stay off the screen, so this one must be whole on it
	sec
	sbc <l_w
	cmp <bd_x
	bcc @not
:	lda <bd_x
	sta <l_x
	lda <bd_y
	sta <l_y
	lda f:T + 2,x
	pha
	jsr clip
	bcc :+
	jmp @drop
:	lda f:level_layer
	beq @bands
	; The room is layer 2. Sprites of the pictures drawn before have to be behind this one, but in front of the decoration and of what they lie over: so it does not
	; take the lines of one that it meets. No fight is known in which they meet.
	ldx a:bl_was
	beq @bands
	lda <l_w
	asl a
	inc a
	sta <l_b
@was:	lda <l_x
	sec
	sbc a:bl_was_at - WAS_BYTES + WAS_X,x
	clc
	adc <l_w
	cmp <l_b
	bcs @beside
	lda a:bl_was_at - WAS_BYTES + WAS_TOP,x
	cmp <l_to
	bcs @beside
	lda <l_from
	cmp a:bl_was_at - WAS_BYTES + WAS_END,x
	bcs @beside
	lda a:bl_was_at - WAS_BYTES + WAS_TOP,x
	sec
	sbc <l_from
	sta <l_a			; as with a band
	lda <l_to
	sec
	sbc a:bl_was_at - WAS_BYTES + WAS_END,x
	bmi @over
	cmp <l_a
	bmi @over
	lda a:bl_was_at - WAS_BYTES + WAS_END,x
	sta <l_from
	bra @beside
@over:	lda a:bl_was_at - WAS_BYTES + WAS_TOP,x
	sta <l_to
@beside:
	txa
	sec
	sbc #WAS_BYTES
	tax
	bne @was
@bands:	; Without the lines that a band has. They meet: keep the larger rest
	ldx #0
	bra @test
@band:	lda a:bl_band + BAND_TOP,x
	cmp <l_to
	bcs @next
	lda <l_from
	cmp a:bl_band + BAND_END,x
	bcs @next
	lda a:bl_band + BAND_TOP,x
	clc
	sbc <l_from
	inc a
	sta <l_a			; lines above the band, may be negative
	lda <l_to
	sec
	sbc a:bl_band + BAND_END,x	; lines below it
	bmi @above
	cmp <l_a
	bmi @above
	lda a:bl_band + BAND_END,x
	sta <l_from
	bra @next
@above:	lda a:bl_band + BAND_TOP,x
	sta <l_to
@next:	txa
	clc
	adc #8
	tax
@test:	cpx a:bl_bands
	bcc @band
	lda <l_to
	sec
	sbc <l_from
	bmi @drop
	cmp #LEAST_LINES
	bcs @some
@drop:	pla
	jsr was_add
	clc
	rts
@some:	; what is beyond the screen's edge needs no sprites either
	lda <l_from
	bne :+
	lda #.loword(-128)
:	sta a:bl_from
	lda <l_to
	cmp #SCREEN_H
	bcc :+
	lda #SCREEN_H + 128
:	sta a:bl_to
	lda <l_line
	jsr add_band
	pla				; its lines
	sta <l_line
	clc
	adc <l_y
	dec a
	cmp a:bl_to
	bpl @part			; signed, and both are small
	lda <l_y
	cmp a:bl_from
	bmi @part
	lda f:level_layer
	bne :+
	jsr box_strips
:	sec
	rts
@part:	lda <l_w			; free_strips, when its sprites are in the table: they must not get in front of themselves
	sta a:bl_free_w
	lda <l_line
	jsr was_add
	clc
	rts
; was_add: the picture at l_x, l_y with A lines gets sprites: later ones that go to his layer must stay off them (@was above). Only where the room is
; on layer 2
was_add:
	tay
	lda f:level_layer
	beq @out
	ldx a:bl_was
	cpx #4 * WAS_BYTES
	bcs @out
	lda <l_x
	sta a:bl_was_at + WAS_X,x
	tya
	clc
	adc <l_y
	sta a:bl_was_at + WAS_END,x
	lda <l_y
	bpl :+
	lda #0
:	sta a:bl_was_at + WAS_TOP,x
	txa
	clc
	adc #WAS_BYTES
	sta a:bl_was
@out:	rts
; free_strips: the lines of the last free picture that layer 2 shows (bl_from, bl_to) are high from now on: what is drawn later lies in front of them.
; Its own sprites are in the table already. In: bd_x, bl_free_w. Where the room is on layer 2 no picture of his is ever high, and nothing is noted.
free_strips:
	lda f:level_layer
	beq :+
	rts
:
	lda a:bl_free_w
	sta <l_w
	lda <bd_x
	sta <l_x
	lda a:bl_from
	bpl :+
	lda #0
:	sta <l_from
	lda a:bl_to
	cmp #SCREEN_H + 1
	bcc :+
	lda #SCREEN_H
:	sta <l_to

; ---- What is high on layer 2, for each 8 lines of the screen: sprites that are in front of it need priority 3 where they meet it (picture.s)
; box_strips: a picture of l_w columns at l_x, lines l_from to l_to, is high: into bl_strips and bl_top, bl_end
box_strips:
	jsr box_grows
	lda <l_x			; both edges on the screen
	bpl :+
	lda #0
:	sta <l_a
	lda <l_x
	clc
	adc <l_w
	dec a
	cmp #SCREEN_W
	bcc :+
	lda #SCREEN_W - 1
:	sta <l_b
	lda <l_to
	dec a
	lsr a
	lsr a
	lsr a
	sta <l_line			; the last row
	lda <l_from
	lsr a
	lsr a
	and #$FFFE
	tax
	sep #$20
	.a8
@row:	jsr widen
	inx
	inx
	txa
	lsr a
	cmp <l_line
	bcc @row
	beq @row
	rep #$20
	.a16
	rts

; widen: strip X also reaches from l_a to l_b, pixels of the screen. In and out A8. Keeps X, Y
	.a8
widen:
	lda <l_a
	cmp a:bl_strips,x
	bcs :+
	sta a:bl_strips,x
:	lda <l_b
	cmp a:bl_strips + 1,x
	bcc :+
	sta a:bl_strips + 1,x
:	rts
	.a16

; box_grows: bl_top, bl_end reach over the lines l_from to l_to, too. The first one in a frame begins them (bl_high)
box_grows:
	lda <l_to
	clc
	adc #16
	xba
	tay
	lda <l_from
	inc a
	xba
	ldx a:bl_high
	beq @first
	cmp a:bl_top
	bcs :+
	sta a:bl_top
:	tya
	cmp a:bl_end
	bcc :+
	sta a:bl_end
:	rts
@first:	sta a:bl_top
	sty a:bl_end
	lda #1
	sta a:bl_high
	sta a:bl_dirty
	rts

; body_turn: the part with the body comes in the order of the parts: when it is high, what follows is in front of it. A mixed one lies between them
; until all parts are drawn (layer_end).
body_turn:
	lda a:bl_kind
	beq body_strips
	rts
; body_strips: the outline of the body that is shown, row by row, is high (bl_strips)
body_strips:
	ldx a:bl_shown
	beq @not
	ldy a:bl_bands
	beq @not			; it is not on the screen
	jsr body_again
	bcc :+
@not:	rts
:	txa				; the row's outline: a word for each row in LAYER_OUTLINES
	sec
	ldx a:bl_layer
	sbc f:T + LAYER_BODIES,x
	lsr a
	lsr a
	lsr a
	clc
	adc f:T + LAYER_OUTLINES,x
	tax
	lda f:T,x
	pha
	lda a:bl_high
	pha
	jsr box_grows
	lda <l_to
	dec a
	lsr a
	lsr a
	lsr a
	sta <l_line			; the last row of the screen
	; Whole on the screen in x: then both edges of a row are one sum. 36 cycles a row, 80 when something else is there already, 165 the other way
	lda <l_x
	bmi @both
	clc
	adc <l_w
	cmp #SCREEN_W + 1
	bcs @both
	pla
	sta <l_b
	lda #7				; as below
	sec
	sbc <l_y
	bpl :+
	lda #0
:	lsr a
	lsr a
	and #$FFFE
	clc
	adc 1,s
	plx
	tax
	lda <l_line
	asl a
	sta <l_line
	lda <l_from
	lsr a
	lsr a
	and #$FFFE
	tay
	lda <l_x
	xba
	ora <l_x
	sta <l_a
	lda <l_b
	beq @first
	jmp @merge
@quick:	inx
	inx
	iny
	iny
@first:	lda f:T,x
	cmp #$00FF
	beq :+
	clc
	adc <l_a
	sta a:bl_strips,y
:	cpy <l_line
	bcc @quick
	rts
@both:	pla
	; 8 lines of the screen lie on two rows of the body: the table has the outline of both together
	lda #7
	sec
	sbc <l_y
	bpl :+				; it begins above the screen
	lda #0
:	lsr a
	lsr a
	and #$FFFE			; 2 * row of the body
	clc
	adc 1,s
	plx
	tax
	lda <l_from
	lsr a
	lsr a
	and #$FFFE
	tay
@row:	lda f:T,x			; left | right * 256
	cmp #$00FF
	beq @next			; nothing in these rows
	pha
	and #$00FF
	clc
	adc <l_x
	bpl :+
	lda #0
:	cmp #SCREEN_W
	bcs @beside
	sta <l_a
	pla
	xba
	and #$00FF
	clc
	adc <l_x
	bmi @next
	cmp #SCREEN_W
	bcc :+
	lda #SCREEN_W - 1
:	sta <l_b
	phx
	tyx
	sep #$20
	.a8
	jsr widen
	rep #$20
	.a16
	plx
	bra @next
@beside:
	pla
@next:	inx
	inx
	iny
	iny
	tya
	lsr a
	cmp <l_line
	bcc @row
	beq @row
	rts
@merge:	lda f:T,x
	cmp #$00FF
	beq @merged
	clc
	adc <l_a
	sta <l_b
	sep #$20
	.a8
	lda <l_b
	cmp a:bl_strips,y
	bcs :+
	sta a:bl_strips,y
:	lda <l_b + 1
	cmp a:bl_strips + 1,y
	bcc :+
	sta a:bl_strips + 1,y
:	rep #$20
	.a16
@merged:
	inx
	inx
	iny
	iny
	cpy <l_line
	bcc @merge
	beq @merge
	rts

; body_again: l_x ... l_to of the body that was put on the screen. In: X = its row, keeps it. Out: carry set = it is not on the screen (clip)
body_again:
	lda a:bl_body_x
	sta <l_x
	lda a:bl_body_y
	sta <l_y
	lda f:T + BODY_W,x
	sta <l_w
	lda f:T + BODY_H,x
	jmp clip

; room_strips: lines of the room that stand in front of things, on his layer: in the room's own blocks, which are layer 2, the picture behind them is
; drawn into them (COMPOSED of tools/art/level.py), so that they cannot be in front. A strip and he on the same lines: the lines are his, and where the
; edge is in front of him feet_table cuts it out of him. But while a row stands on the floor his lowest lines are the strip's, a few pixels of him.
; In: X = bl_edges
STRIP_TURN	= 192			; view_x: the map has 64 columns of the room, from the left one for a camera up to 256, from column 16 on for one from 128 on
STRIP_WALL	= 32			; where the row on the floor begins, and how wide one of those that stand there is
STRIP_SECOND	= 128			; the first pixel of the room that the second map has
STRIP_FIRST	= 512			; the one behind the last that the first map has
BODY_FEET	= 112
room_strips:
	stz a:bl_body_end
@strip:	lda f:T + STRIP_LINE,x
	bpl :+
	rts
:	sec
	sbc f:view_y
	sta <l_y
	lda f:T + STRIP_ROW,x
	beq :+
	jsr strip_row
:	stz <l_x
	lda #SCREEN_W
	sta <l_w
	lda f:T + STRIP_LINES,x
	jsr clip
	bcc :+
	jmp @next
:
	lda f:T + STRIP_ROW,x
	beq :+
	lda a:PART_AT + part_row_to
	bne @row
:	lda f:T + STRIP_EDGE,x		; nothing stands there: what is above the edge has no pixels
	clc
	adc <l_y
	bmi @row
	cmp <l_from
	bcc @row
	sta <l_from
	cmp <l_to
	bcc @row
	jmp @next
@row:	lda a:bl_bands
	beq @show
	lda a:bl_band + BAND_TOP	; the first one is his, or a strip further down, which meets none
	cmp <l_to
	bcs @show
	lda <l_from
	cmp a:bl_band + BAND_END
	bcs @show
	cmp a:bl_band + BAND_TOP
	bcc @above
	lda f:T + STRIP_ROW,x
	beq @his
	lda a:PART_AT + part_row_to
	beq @his			; feet_table cuts the edge out of him
	lda a:bl_body_y
	clc
	adc #BODY_FEET
	bmi @from_strip			; signed, and both are small
	cmp <l_from
	bcs @his_end
@from_strip:
	lda <l_from
@his_end:
	cmp a:bl_band + BAND_END
	bcs @his
	sta a:bl_band + BAND_END
@his:	lda a:bl_band + BAND_END
	sta <l_from
	cmp <l_to
	bcs @next
	bra @show
@above:	lda a:bl_band + BAND_TOP
	sta <l_to
@show:	lda f:view_x
	eor #$FFFF
	inc a
	sta <l_x
	phx
	lda f:view_x
	cmp #STRIP_TURN
	bcc :+
	inx
	inx
:	lda f:T + STRIP_MAP,x
	jsr add_band
	plx
@next:	txa
	clc
	adc #STRIP_BYTES
	tax
	jmp @strip

; strip_row: what stands on the floor side by side, up to the column of the room that part 0 has (part_row_to): each one goes into both maps, one of
; them in a frame, first into the one that is seen. It stands in front of all that is drawn before bl_mark. X = the strip, A = STRIP_ROW. Keeps X, l_y
strip_row:
	ldy a:PART_AT + part_row_to
	bne :+
	rts
:	sta <l_w
	phx
	lda <l_y
	pha
	ldy #0
	lda f:view_x
	cmp #STRIP_TURN
	bcc :+
	ldy #2
:	sty <l_line			; the map that is seen
	lda a:bl_rows,y
	cmp a:PART_AT + part_row_to
	bcc @send
	tya
	eor #2
	tay
	lda a:bl_rows,y
	cmp a:PART_AT + part_row_to
	bcc @send
	jmp @there
@send:	sta <l_x			; A = the column, Y = the map
	cpy #0
	bne :+
	cmp #STRIP_FIRST
	bcs @sent			; this map does not have it
	bra @wanted
:	cmp #STRIP_SECOND
	bcc @sent
@wanted:
	lda <up_left
	cmp #3 * JOB_COST + 3 * STRIP_WALL / 4 + 1
	bcc @there			; no room: in the next frame
	lda <up_next
	sec
	sbc <pkt_base
	cmp #JOB_ROOM - JOB_BYTES + 1
	bcs @there
	tya
	beq :+
	inx
	inx
:	lda f:T + STRIP_MAP,x		; 8 lines = 32 entries
	asl a
	asl a
	adc #L2_MAP			; carry is clear
	sta <l_a
	lda <l_x
	lsr a
	lsr a
	pha
	lsr a
	and #63
	cmp #32
	bcc :+
	adc #$0400 - 32 - 1		; carry is set: the map's right half
:	adc <l_a			; carry is clear
	sta <l_a
	pla
	clc
	adc <l_w
	sta <l_w
	ldx #3
@job:	phx
	lda <l_w
	sta <up_src
	adc #STRIP_WIDE			; carry is clear
	sta <l_w
	lda #^boss_layers
	sta <up_bank
	lda <l_a
	sta <up_dest
	adc #32
	sta <l_a
	lda #STRIP_WALL / 4
	sta <up_size
	lda #UP_VRAM
	jsr send			; it has room
	plx
	dex
	clc
	bne @job
@sent:	lda <l_x
	clc
	adc #STRIP_WALL
	sta a:bl_rows,y
@there:	; what of it is seen, for the sprites that are in front of it
	ldy <l_line
	lda a:bl_rows,y
	sec
	sbc f:view_x
	beq @done
	bmi @done
	cmp #SCREEN_W
	bcc :+
	lda #SCREEN_W
:	sta <l_w
	stz <l_x
	ldx a:bl_layer
	lda f:T + LAYER_ROW,x
	sec
	sbc f:view_y
	sta <l_y
	lda f:T + LAYER_ROW + 2,x
	jsr clip
	bcs @done
	jsr box_strips
	lda #1				; nothing else is high: he is behind the room
	sta a:bl_body_end
@done:	pla
	sta <l_y
	plx
	rts

; layer_end: all parts have been drawn: the table for HDMA, and whose layer it is. A room with a picture of its own gets the layer back when no band
; is left and no fight is on
layer_end:
	lda a:bl_kind
	bpl :+				; not BODY_MIXED
	jsr body_strips			; what is drawn after the boss is in front of all of it
:	ldx a:bl_edges
	beq :+
	jsr room_strips
:	ldy a:bl_bands
	bne @some
	lda a:bl_edges
	bne @some			; the strips lie in the map's lowest rows, of which the picture would show some without a table
	lda a:bl_shares
	beq @out			; layer 2 is where back_room has put it: at the map's empty half
	lda a:bl_fight
	bne @some			; the room's picture does not come back in the middle of a fight: a table with nothing in it
	lda a:bl_has
	beq @out
	stz a:bl_has
	jsr layer_back
@out:	rts
@some:	lda a:bl_shares
	beq :+
	lda a:bl_has
	bne :+
	inc a:bl_has
	jsr layer_taken
:	; falls into layer_tables

; layer_tables: the table of the bands, and the windows that go with them: at most one of open_table, feet_table and cut_table
layer_tables:
	jsr layer_table
	ldx a:bl_layer
	lda f:T + LAYER_OPENS,x
	beq :+
	jmp open_table
:	lda f:T + LAYER_FEET,x
	beq :+
	jmp feet_table
:	lda f:level_layer
	beq :+
	ldy a:bl_cuts
	beq :+
	lda f:colour_screens		; are the windows his in this frame, for layer 2 alone? The star of a beaten boss has them for all layers, and under a cover or a hard flash no layer is there
	and #$FF00			; TMW
	cmp #LAYER_2 << 8
	bne :+
	jmp cut_table
:	rts

; layer_table: the bands that there are, as a table for HDMA in this packet. Its place: the sky's in the packet for one band, else out of the
; packet's reserve
layer_table:
	lda a:bl_shares
	beq :+
	jmp shared_tables
:
	ldx a:bl_layer
	lda f:T + LAYER_EMPTY + 2,x
	sta <l_w			; lines that are empty in the right half
	lda f:T + LAYER_EMPTY,x
	sta <l_line
	lda <pkt_base
	clc
	adc #SHORT_PLACE
	tax
	lda a:bl_bands
	cmp #8 + 1
	bcs @long
	lda <l_w
	cmp #SCREEN_H
	bcs @have
@long:	lda #LONG_BYTES
	phb
	pea 0
	plb
	plb
	jsl farena_take
	plb
	bcc @have
	jmp layer_nowhere
@have:	phx
	stz <l_from			; the line that comes next
	ldy #0
	cpy a:bl_bands
	bcs @behind			; no body: the whole screen is one gap
@band:	lda a:bl_band + BAND_TOP,y
	jsr gap
	lda a:bl_band + BAND_END,y
	pha
	sec
	sbc a:bl_band + BAND_TOP,y
	sta f:BWRAM,x
	lda a:bl_band + BAND_H,y
	sta f:BWRAM + 1,x
	lda a:bl_band + BAND_V,y
	sta f:BWRAM + 3,x
	pla
	sta <l_from
	txa
	clc
	adc #5
	tax
	tya
	adc #8
	tay
	cpy a:bl_bands
	bcc @band
	; Behind the last band. One entry is enough where the whole half is empty: its values stay
@behind:
	lda <l_w
	cmp #SCREEN_H
	lda #SCREEN_H
	bcc :+
	lda <l_from
	cmp #SCREEN_H
	bcs @last
	inc a
:	jsr gap
@last:	lda #0
	sta f:BWRAM,x			; the table's end
	pla
table_there:	; A = where it is, in bank $40
	ldx <pkt_base
	sta f:BWRAM + PKT_FX + FX_BANDS,x
	lda f:BWRAM + PKT_HDMA,x
	ora #CH_BANDS
	sta f:BWRAM + PKT_HDMA,x
	lda f:BWRAM + PKT_FX + FX_STATE,x	; the colour part's vertical blank takes the table only from a packet with effects
	and #$00FF
	bne :+
	inc a				; the registers stay
	sta f:BWRAM + PKT_FX + FX_STATE,x
	lda #0
	sta f:BWRAM + PKT_FX + FX_PALETTE,x
:	rts

; boss_waits: a screen (list of items, map) stands in front of the room, which is not drawn again: this packet, too, says where the body is. Without
; that layer 2 would show some piece of the map. FAR, D = $3000, DB = 0, keeps both. Changes A, X, Y. In a room with no boss 7 cycles and the return.
boss_waits:
	ldy boss_there
	beq @none
	phb
	pea $4141
	plb
	plb
	ldy a:bl_layer			; the parts' bank has it only in a room with a boss
	beq :+
	lda a:bl_bands
	ora a:bl_has
	ora a:bl_edges
	beq :+
	jsr layer_tables
:	plb
@none:	rtl

;---- Decoration behind a picture of sprites that is behind the body, in a room on layer 2. Its sprites have priority 1, behind layer 1 and so behind the decoration, too,
; which has to be behind them. So the windows cut layer 2 away where the picture has pixels and decoration is: HDMA channel 7, both edges of both
; windows on every line. Two windows, since the picture has holes and a solid block can stand between two of decoration. Which pixels: make_looks.py,
; cut_tables, has worked it out for every place that the picture can have.
; cut_wanted: the free picture bl_number at bd_x, bd_y, of which layer 1 has the lines of layer_free, has sprites behind the body: is decoration there?
; Changes A, X, Y. About 90 cycles
LAYER_2		= 2			; TMW: the room
CUT_LEFT	= 5			; CUT_LEFT, CUT_COLUMNS and CUT_LINES of make_looks.py
CUT_ROW		= 2 * 64		; a row of cut_blocks
CUT_H		= 40
CUT_WINDOWS	= 4			; bytes a line
CUT_SPARE	= 64			; 8 runs, 9 gaps, the end
CUT_SEEN	= 62			; columns of a picture that have pixels
CUT_SOME	= $8000			; in a word of cut_blocks
CUT_PIECE	= 18			; bytes of code that copy a line's windows
; One window of a line when the picture reaches over the screen's right or left edge. A8, D's l_y = the picture's x, l_a = less 1 (left)
.macro RIGHT_WINDOW at
	.local @none, @put
	lda a:at,y
	clc
	adc <l_y
	bcs @none			; it begins behind the edge
	sta f:BWRAM + at,x
	lda a:at + 1,y
	adc <l_y
	bcc @put
	lda #SCREEN_W - 1
	bra @put
@none:	lda #1
	sta f:BWRAM + at,x
	dec a
@put:	sta f:BWRAM + at + 1,x
.endmacro
.macro LEFT_WINDOW at
	.local @none, @put
	lda a:at + 1,y
	clc
	adc <l_y
	bcc @none			; it ends before the edge
	sta f:BWRAM + at + 1,x
	lda a:at,y
	adc <l_a			; carry is set
	bcs @put
	lda #0
	bra @put
@none:	lda #0
	sta f:BWRAM + at + 1,x
	inc a
@put:	sta f:BWRAM + at,x
.endmacro
.macro NEXT_WINDOWS
	.repeat CUT_WINDOWS
	inx
	iny
	.endrepeat
	cpy <c_bytes
.endmacro
cut_wanted:
	lda f:level_layer
	bne :+
	rts
:	lda <bd_y
	sta <l_from
	clc
	adc #CUT_H
	sta <l_to
	lda <bd_free
	beq @lines
	lda a:bl_from			; layer 1 shows some lines of it: only the others
	sec
	sbc <bd_y
	bmi @below
	beq @below
	lda a:bl_from
	sta <l_to
	bra @lines
@below:	lda a:bl_to
	sta <l_from
@lines:	lda <l_from
	bpl :+
	lda #0
	sta <l_from
:	lda <l_to
	bmi @out
	cmp #SCREEN_H + 1
	bcc :+
	lda #SCREEN_H
	sta <l_to
:	cmp <l_from
	bcc @out
	beq @out
	lda <l_from
	adc f:view_y			; carry is set: a line more. The row's last line is no harm: the same row or the next
	dec a
	and #$FFF0
	asl a
	asl a
	sta <l_a
	lda <bd_x
	clc
	adc f:view_x
	clc
	adc #16 * CUT_LEFT
	tay
	lsr a
	lsr a
	lsr a
	lsr a
	clc
	adc <l_a
	asl a
	tax
	lda f:cut_blocks,x
	bpl @out			; none in the four rows of blocks from here on
	ldx a:bl_cuts
	cpx #2 * CUT_BYTES
	bcs @out
	tya
	and #15
	asl a
	sta a:bl_cut_at + CUT_FINE,x
	lda a:bl_number
	dec a
	sta a:bl_cut_at + CUT_PICTURE,x
	lda <bd_x
	sta a:bl_cut_at + CUT_X,x
	lda <bd_y
	sta a:bl_cut_at + CUT_Y,x
	lda <l_from
	sta a:bl_cut_at + CUT_FROM,x
	lda <l_to
	sta a:bl_cut_at + CUT_TO,x
	txa
	clc
	adc #CUT_BYTES
	sta a:bl_cuts
@out:	rts

; cut_table: the windows' table in this packet. Y = bl_cuts. DB = the picture's tables; X = place in the table, Y = in the tables
c_column	= bd_look
c_fine		= bd_x
c_beside	= bd_y			; 0 = all of it is on the screen, 1 = some of it is right of it, 2 = left
c_bytes		= bd_part		; CUT_WINDOWS * the lines of a run; at the screen's edge the place behind its last windows
c_windows	= l_b			; the run's windows
c_cut		= $410000 + bl_cut_at
cut_table:
	lda a:bl_cut_at + CUT_TO
	sec
	sbc a:bl_cut_at + CUT_FROM
	cpy #CUT_BYTES + 1
	bcc :+
	clc
	adc a:bl_cut_at + CUT_BYTES + CUT_TO
	sec
	sbc a:bl_cut_at + CUT_BYTES + CUT_FROM
:	asl a
	asl a
	adc #CUT_SPARE			; carry is clear
	jsl farena_take			; takes nothing with DB
	bcc :+
	rts				; no room: the decoration stays in front of him
:	phb
	phx
	stz <l_from			; the line that comes next
	ldy #0
	lda a:bl_cuts
	cmp #CUT_BYTES + 1
	bcc @last
	lda a:bl_cut_at + CUT_FROM
	cmp a:bl_cut_at + CUT_BYTES + CUT_FROM
	bcs @lower
	jsr cut_one
	ldy #CUT_BYTES
	bra @last
@lower:	ldy #CUT_BYTES			; the second one begins above the first
	jsr cut_one
	ldy #0
@last:	jsr cut_one
	lda #$0101			; one line without a window, which stays, and the end. At the end of the screen's last line HDMA goes once more
	sta f:BWRAM,x
	lda #$0100
	sta f:BWRAM + 2,x
	lda #0
	sta f:BWRAM + 4,x
	pla
	ldx <pkt_base
	sta f:BWRAM + PKT_FX + FX_WINDOW,x
	lda f:BWRAM + PKT_HDMA,x
	ora #CH_WINDOW
	sta f:BWRAM + PKT_HDMA,x
	plb
	rts

; cut_one: the lines of the cut Y. X = place in the table, goes on. About 130 cycles, 200 for each row of blocks with decoration and 31 for each line
cut_one:
	stx <c_bytes
	tyx
	lda f:c_cut + CUT_PICTURE,x	; the bank of its tables: 0 and 2 have the same outline (make_looks.py, CUT_BANKS)
	and #1
	clc
	adc #^cut_blocks
	sep #$20
	.a8
	pha
	plb
	rep #$20
	.a16
	lda f:c_cut + CUT_FINE,x
	sta <c_fine
	lda f:c_cut + CUT_FROM,x
	cmp <l_from
	bcs :+
	lda <l_from
:	sta <l_line
	lda f:c_cut + CUT_TO,x
	sta <l_to
	lda #0				; - 4 * its y
	sec
	sbc f:c_cut + CUT_Y,x
	asl a
	asl a
	sta <l_w
	lda f:c_cut + CUT_X,x
	ldx <c_bytes
	sta <l_x
	clc
	adc f:view_x
	clc
	adc #16 * CUT_LEFT
	lsr a
	lsr a
	lsr a
	lsr a
	sta <c_column
	ldy #0
	lda <l_x
	cmp #SCREEN_W - CUT_SEEN + 1
	bcc :+
	iny
	cmp #SCREEN_W
	bcc :+
	iny
:	sty <c_beside
	and #$00FF			; its x in both bytes
	sta <l_y
	xba
	ora <l_y
	sta <l_y
@row:	lda <l_line
	cmp <l_to
	bcc :+
	rts
:	adc f:view_y
	sta <l_a
	and #$FFF0
	asl a
	asl a
	adc <c_column
	asl a
	tay
	.assert CUT_ROW = 128, error, "cut_one"
	lda <l_a
	ora #15
	sec
	sbc f:view_y
	inc a
	cmp <l_to
	bcc :+
	lda <l_to
:	sta <l_a			; the line behind this row of blocks
	lda a:.loword(cut_blocks),y
	and #.loword(~CUT_SOME)
	bne @run
	lda <l_a
	sta <l_line
	bra @row
@run:	clc
	adc <c_fine
	tay
	lda a:.loword(cut_places),y
	sta <c_windows
	lda <l_line			; no window up to here
	sec
	sbc <l_from
	beq @there
	cmp #BAND_MOST + 1
	bcc :+
	sbc #BAND_MOST			; carry is set
	pha
	lda #BAND_MOST | $0100
	jsr @gap
	pla
:	ora #$0100
	jsr @gap
@there:	lda <l_line			; the first line's place in the windows
	asl a
	asl a
	adc <l_w			; carry is clear; l_w is most often below 0
	clc
	adc <c_windows
	tay
	lda <l_a
	sta <l_from
	sec
	sbc <l_line
	ora #$0080			; so many lines, each with windows of its own
	sta f:BWRAM,x
	inx
	asl a
	asl a
	and #$00FF
	sta <c_bytes
	lda <l_a
	sta <l_line
	lda <c_beside
	beq :+
	jmp @edge
:
	; Copied by as many of 16 pieces of code as there are lines: the first piece would take the place 16 lines before the end
	txa
	clc
	adc <c_bytes
	sec
	sbc #16 * CUT_WINDOWS
	tax
	tya
	clc
	adc <c_bytes
	sec
	sbc #16 * CUT_WINDOWS
	tay
	lda <c_bytes			; CUT_PIECE bytes of code for CUT_WINDOWS of the table
	lsr a
	sta <l_a
	lda <c_bytes
	asl a
	asl a
	adc <l_a
	.assert CUT_WINDOWS = 4 .and CUT_PIECE = 18, error, "cut_one"
	eor #$FFFF
	clc
	adc #.loword(@copied)		; the place before the piece, as rts wants it
	pha
	clc
	rts
@copy:	.repeat 16, N
	lda a:CUT_WINDOWS * N,y
	adc <l_y			; no carry: all of it is on the screen
	sta f:BWRAM + CUT_WINDOWS * N,x
	lda a:CUT_WINDOWS * N + 2,y
	adc <l_y
	sta f:BWRAM + CUT_WINDOWS * N + 2,x
	.endrepeat
@copied:
	.assert @copied - @copy = 16 * CUT_PIECE, error, "cut_one"
	txa
	adc #16 * CUT_WINDOWS
	tax
	jmp @row
@gap:	sta f:BWRAM,x
	lda #$0100
	sta f:BWRAM + 2,x
	lda #0
	sta f:BWRAM + 4,x
	txa
	clc
	adc #1 + CUT_WINDOWS
	tax
	rts
	; Some of the picture is beside the screen: 75 cycles a line
@edge:	tya
	clc
	adc <c_bytes
	sta <c_bytes
	lda <c_beside
	lsr a
	sep #$20
	.a8
	bcc @left
@right:	RIGHT_WINDOW 0
	RIGHT_WINDOW 2
	NEXT_WINDOWS
	bcc @right
	rep #$20
	.a16
	jmp @row
	.a8
@left:	lda <l_y
	dec a
	sta <l_a
:	LEFT_WINDOW 0
	LEFT_WINDOW 2
	NEXT_WINDOWS
	bcc :-
	rep #$20
	.a16
	jmp @row

; open_table: while Monster X's doors move, his inside is behind the sprites and so behind layer 1, too, with the room's decoration, which the original
; has behind him. So both windows cut layer 1 away where the inside and his legs, which hang behind him, have pixels (opens_of of make_looks.py), but
; not in the blocks that stand in front of things. HDMA channel 7, for this frame alone: the registers are the room's own again in the next one.
; Without decoration there about 300 cycles for each row of blocks; with it 60 for a line more
LAYER_1		= 1			; TMW and TSW: the room
FEET_BYTES	= 2 * 5 + 1 + 4 * FEET_LINES + 5 + 1	; the lines above, his, one line and the end
OPEN_SPARE	= 64			; at most 4 rows of blocks and 5 gaps, one of them in two entries, and the end
o_at		= bd_part		; the place in the table, 0 = there is none yet
o_edges		= bd_look		; OPEN_EDGES
o_group		= bd_part		; first of all: the tables of this body, and their bank in both bytes
o_bank		= bd_look
o_table		= l_b			; and the one of them for the place where his legs hang
o_first		= bd_x			; the columns of blocks that he may be seen in
o_last		= bd_y
o_lines		= l_w			; that table's lines as for line 0 of the screen
o_end		= l_a			; the line behind this row of blocks
o_run		= l_b			; the first of the blocks side by side that are not in front, + bit 15: one of them is decoration. Then the first and the last column that may be cut
o_screen	= l_y			; the same two on the screen, a byte each; or what moves both ends of a window at once
.macro OPEN_WINDOW at			; one window of a line that something limits: from the later one of two left ends to the earlier one of two right ends. A8. 41 to 56 cycles
	.local @in, @none, @from_first, @to_last, @to_last_2, @done
	lda a:at,y
	cmp <o_run
	bcc @from_first
	cmp <o_run + 1
	bcc @in
	bne @none
	clc
@in:	adc <l_x
	sta f:BWRAM + at,x
	lda a:at + 1,y
	cmp a:at,y
	bcc @none			; a piece without a pixel: its right end stands left of its left one
	cmp <o_run + 1
	bcs @to_last
	adc <l_x
	sta f:BWRAM + at + 1,x
	bra @done
@none:	lda #1				; nothing of it
	sta f:BWRAM + at,x
	dec a
	sta f:BWRAM + at + 1,x
	bra @done
@to_last:
	lda <o_screen + 1
	sta f:BWRAM + at + 1,x
	bra @done
@from_first:
	lda a:at + 1,y
	cmp <o_run
	bcc @none
	cmp <o_run + 1
	bcs @to_last_2
	adc <l_x
	bra :+
@to_last_2:
	lda <o_screen + 1
:	sta f:BWRAM + at + 1,x
	lda <o_screen
	sta f:BWRAM + at,x
@done:
.endmacro
open_out:
	rts
open_table:
	lda a:bl_row
	beq open_out			; nothing of him
	ldx a:bl_shown
	beq open_out
	phx
	jsr opens_of
	bne :+
	plx				; his doors stand still
open_off:
	rts
:	stx <o_group
	sty <o_bank
	ldx a:bl_layer			; where his legs hang now: so many pixels right of their leftmost place
	lda f:T + LAYER_LEG,x
	tax
	jsr part_corner
	ldx a:bl_layer
	lda <bd_x
	sec
	sbc a:bl_body_x
	clc
	adc f:T + LAYER_LEG_X,x
	plx
	clc
	adc f:T + BODY_X0,x
	bpl :+
	lda #0
:	cmp #OPEN_PLACES
	bcc :+
	lda #OPEN_PLACES - 1
:	tay
	lda #0				; the table for this place
	bra @count
@further:
	adc #OPEN_TABLE			; carry is clear
@count:	dey
	bpl @further
	clc
	adc <o_group
	sta <o_table
	jsr body_again
	bcs open_off
	lda <l_x			; the tables begin beside him and above him
	sec
	sbc #OPEN_BESIDE
	sta <l_x
	lda <l_w
	clc
	adc #2 * OPEN_BESIDE
	sta <l_w
	lda <l_y
	sec
	sbc #OPEN_ABOVE
	sta <l_y
	lda #OPEN_HEIGHT
	jsr clip
	bcs open_off
	lda f:colour_screens		; the star of a beaten boss has the windows, and covers him
	and #$FF00
	bne open_off
	ldx <o_group
	phb
	pei (o_bank)
	plb
	plb
	stz <o_at
	stz <l_line			; the line that comes next in the table
	lda <l_y			; the table's place of the screen's line 0. Its rows are 4 bytes
	asl a
	asl a
	eor #$FFFF
	sec
	adc #OPEN_LINES
	clc
	adc <o_table
	sta <o_lines
	lda a:OPEN_EDGES,x
	sta <o_edges
	and #$00FF
	jsr open_column
	sta <o_first
	lda <o_edges + 1
	and #$00FF
	jsr open_column
	sta <o_last
@row:	lda <l_from
	cmp <l_to
	bcc :+
	jmp @end
:	adc f:view_y			; carry is clear
	pha
	lsr a
	lsr a
	lsr a
	and #$FFFE
	tax
	pla
	ora #15
	sec
	sbc f:view_y
	inc a
	cmp <l_to
	bcc :+
	lda <l_to
:	sta <o_end
	lda f:MAP_ROW,x
	clc
	adc <o_first
	tax
	ldy <o_first
	sty <o_run
@block:	phx
	lda f:MAP_BLOCKS,x
	and #$00FF
	asl a
	tax
	lda f:BLOCK_PICTURES,x
	plx
	bit #MAP_IN_FRONT
	bne @front
	and #$03FF			; its tiles: 0 = there is nothing
	beq @go
	lda #$8000
	tsb <o_run
	bra @go
@front:	lda <o_run
	bmi @run
	tya
	inc a
	sta <o_run
@go:	inx
	cpy <o_last
	iny
	bcc @block
	lda <o_run
	bmi @run
	bra @none
@beside:
	pla
@none:	lda <o_end			; no decoration
	sta <l_from
	bra @row
@run:	asl a				; bit 15 goes. Y = the block behind them
	asl a
	asl a
	asl a
	sec
	sbc f:view_x
	bpl :+
	lda #0
:	sec
	sbc <l_x
	bpl :+
	lda #0
:	cmp #$0100
	bcs @none
	pha
	tya
	asl a
	asl a
	asl a
	asl a
	clc
	sbc f:view_x			; the last pixel
	bmi @beside
	cmp #SCREEN_W
	bcc :+
	lda #SCREEN_W - 1
:	sec
	sbc <l_x
	bmi @beside
	cmp #$0100
	bcc :+
	lda #$00FF
:	xba
	ora 1,s
	sta <o_run
	pla
	ldx <o_at
	bne @gap
	lda <l_to			; the first one with decoration
	sec
	sbc <l_from
	asl a
	asl a
	adc #OPEN_SPARE			; carry is clear
	jsl farena_take			; takes nothing with DB
	bcs @full
	txa
	sta f:$410000 + bl_open_at
@gap:	lda <l_from
	sec
	sbc <l_line
	beq @there
	cmp #BAND_MOST + 1
	bcc :+
	sbc #BAND_MOST			; carry is set
	pha
	lda #BAND_MOST
	jsr open_gap
	pla
:	jsr open_gap
	; As many of 16 pieces of code as there are lines, as in cut_one: X and Y are 16 lines before the end
@there:	lda <o_end
	sec
	sbc <l_from
	tay
	ora #$0080			; so many lines, each with windows of its own
	sta f:BWRAM,x
	tya
	asl a
	asl a
	sta <l_line			; carry is clear
	txa
	adc <l_line
	sec
	sbc #4 * 16 - 1
	pha				; X for the pieces
	lda <o_end
	sta <l_from
	asl a
	asl a
	adc <o_lines
	sec
	sbc #4 * 16
	tay
	lda <l_line
	lsr a
	tax				; 2 * the number of lines
	sep #$20
	.a8
	lda <o_edges			; is something in the way?
	cmp <o_run
	bcc @some
	lda <o_run + 1
	cmp <o_edges + 1
	bcc @some
	rep #$20
	.a16
	lda <l_x			; what moves both ends in one sum
	xba
	and #$FF00
	clc
	adc <l_x
	sta <o_screen
	lda f:@whole_from - 2,x
	plx
	pha
	rts
@full:	plb				; no room: the decoration stays in front of him
	rts
@some:	.a8
	lda <o_run
	clc
	adc <l_x
	sta <o_screen
	lda <o_run + 1
	clc
	adc <l_x
	sta <o_screen + 1
	rep #$20
	.a16
	lda f:@piece_from - 2,x
	plx
	pha
	sep #$20
	.a8
	rts
@pieces:
	.repeat 16, N
	OPEN_WINDOW 4 * N
	OPEN_WINDOW 4 * N + 2
	.endrepeat
@pieces_end:
	rep #$20
	.a16
	jmp @moved
@whole:	.repeat 32, N
	lda a:2 * N,y
	clc
	adc <o_screen
	sta f:BWRAM + 2 * N,x
	.endrepeat
@whole_end:
@moved:	txa
	clc
	adc #4 * 16
	tax
@lines:	lda <o_end
	sta <l_line
	stx <o_at
	jmp @row
@piece_from:				; where rts finds the last 1, 2, ... 16 of them
	.repeat 16, N
	.word .loword(@pieces_end - (N + 1) * ((@pieces_end - @pieces) / 16)) - 1
	.endrepeat
@whole_from:
	.repeat 16, N
	.word .loword(@whole_end - (N + 1) * ((@whole_end - @whole) / 16)) - 1
	.endrepeat
@end:	plb
	ldx <o_at
	bne open_shown
	rts
; open_shown: the end of a table for both windows over layer 1, and all that goes with it. In: X = the place in it, bl_open_at = where it begins. A
; line without a window, which stays, and the end
open_shown:
	lda #1
	jsr open_gap
	lda #0
	sta f:BWRAM,x
	phb
	pea 0
	plb
	plb
	ldy #L2_SCREEN
	lda f:level_layer
	beq :+
	ldy #0				; the room is layer 2: its registers have his map already
:	tya
	jsl back_boss			; the room's registers go with this packet, and with the next one
	plb
	ldx <pkt_base
	lda f:BWRAM + PKT_FX + FX_TMW,x	; and TSW. The windows are for layer 1 alone
	and #.loword(~(LAYER_2 << 8 | LAYER_2))
	ora #LAYER_1 << 8 | LAYER_1
	sta f:BWRAM + PKT_FX + FX_TMW,x
	lda f:colour_screens		; where the interface has other layers
	and #.loword(~(LAYER_2 << 8))
	ora #LAYER_1 << 8
	sta f:colour_screens
	lda a:bl_open_at
	sta f:BWRAM + PKT_FX + FX_WINDOW,x
	lda f:BWRAM + PKT_HDMA,x
	ora #CH_WINDOW
	sta f:BWRAM + PKT_HDMA,x
open_none:
	rts
; open_gap: A = lines without a window, 1 to 127. X = place in the table, goes on. Keeps Y. Changes A
open_gap:
	ora #$0100
	sta f:BWRAM,x
	lda #$0100
	sta f:BWRAM + 2,x
	lda #0
	sta f:BWRAM + 4,x
	txa
	clc
	adc #5
	tax
	rts
; feet_table: where Ballos sits, the edge of the floor is in front of his lowest lines: a few pixels of blocks that stand in front of things, but with
; the room's picture drawn into them (room_strips). There both windows cut layer 1, which is he alone, so that the room behind him shows its edge. The
; windows for each column of the room that his corner may have: feet_of of make_looks.py. About 700 cycles while he is on these lines, else 60
f_top		= l_a			; the first line with an edge, on the screen
feet_table:	; X = bl_layer
	lda a:bl_row
	beq open_none
	lda a:PART_AT + part_row_to	; a row stands on the floor: these lines show it, not him
	bne open_none
	lda f:colour_screens		; are the windows free for layer 2, as in every room on layer 2? The star of a beaten boss has them for all layers
	and #$FF00
	cmp #LAYER_2 << 8
	bne open_none
	lda f:T + LAYER_FEET_LINE,x
	sec
	sbc f:view_y
	sta <f_top
	phx
	ldx a:bl_shown
	jsr body_again			; his lines on the screen
	plx
	bcs open_none
	lda <f_top
	bmi :+
	cmp <l_from
	bcc :+
	sta <l_from
:	lda <f_top
	clc
	adc #FEET_LINES
	bmi open_none
	cmp <l_to
	bcs :+
	sta <l_to
:
	lda <l_from
	cmp <l_to
	bcs open_none
	lda <l_x
	clc
	adc f:view_x
	cmp #FEET_WIDE			; the column of the room
	bcs open_none
	asl a
	asl a
	asl a
	asl a
	.assert FEET_LINES = 4, error, "feet_table"
	adc f:T + LAYER_FEET,x		; carry is clear
	sta <l_y
	lda <l_from
	sec
	sbc <f_top
	asl a
	asl a
	adc <l_y			; carry is clear
	tay
	lda f:T + LAYER_FEET + 2,x
	pha
	lda #FEET_BYTES
	jsl farena_take
	bcs @full
	txa
	sta a:bl_open_at
	phb
	lda 2,s
	pha
	plb
	plb
	lda <l_from
	beq @lines
	cmp #BAND_MOST + 1
	bcc :+
	sbc #BAND_MOST			; carry is set
	pha
	lda #BAND_MOST
	jsr open_gap
	pla
:	jsr open_gap
@lines:	lda <l_to
	sec
	sbc <l_from
	sta <l_w
	ora #$0080
	sta f:BWRAM,x
	inx
@line:	jsr @window
	jsr @window
	dec <l_w
	bne @line
	plb
	pla
	jmp open_shown
@full:	pla				; no room: he is in front of the edge
	rts
; one window: Y = its two columns from his corner, X = its place. Both go on
@window:
	lda a:0,y
	xba
	and #$00FF
	clc
	adc <l_x			; the last column
	bmi @none
	cmp #SCREEN_W
	bcc :+
	lda #SCREEN_W - 1
:	xba
	sta <l_line
	lda a:0,y
	and #$00FF
	clc
	adc <l_x
	bpl :+
	lda #0
:	cmp #SCREEN_W
	bcs @none
	ora <l_line
	bra @put
@none:	lda #$0001			; the first one behind the last
@put:	sta f:BWRAM,x
	inx
	inx
	iny
	iny
	rts
; open_column: A = the column of blocks at the pixel A from l_x. Keeps X, Y
open_column:
	clc
	adc <l_x
	clc
	adc f:view_x
	lsr a
	lsr a
	lsr a
	lsr a
	rts

; uncovered: in Hell3 whole rows of blocks hang in front of the Heavy Press: they need none of his lines, and the room keeps its picture there. l_from
; = the first line of the lowest of them. Carry set = there is none. Keeps X. Changes A, Y.
COVERED_ROOM	= 82
.import map_width : far
BLOCK_MAP	= $410000		; memory.inc
FACTOR_1	= $2251
FACTOR_2	= $2253
PRODUCT		= $2306
uncovered:
	phx
	lda <l_w
	lsr a
	clc
	adc <l_x
	clc
	adc f:view_x
	lsr a
	lsr a
	lsr a
	lsr a
	pha				; column
	lda f:map_width
	sta f:FACTOR_1
	lda <l_from
	clc
	adc f:view_y
	lsr a
	lsr a
	lsr a
	lsr a
	sta f:FACTOR_2
	tay				; row
	pla
	clc
	adc f:PRODUCT
	tax
@row:	lda f:BLOCK_MAP,x
	and #$00FF
	beq @open
	txa
	clc
	adc f:map_width
	tax
	iny
	bra @row
@open:	plx
	dey				; the lowest of them has a hole for his eye
	tya
	asl a
	asl a
	asl a
	asl a
	sec
	sbc f:view_y
	bmi @same
	cmp <l_from
	bcc @same
	cmp <l_to
	bcs @out
	sta <l_from
@same:	clc
@out:	rts

; layer_nowhere: no room for the table: this frame does without his layer, so that no piece of the map stands there in a wrong place. Keeps Y.
; Changes A, X
layer_nowhere:
	inc a:bl_late
	lda f:level_layer
	cmp #1				; carry: his layer is layer 1
	ldx <pkt_base
	lda f:BWRAM + PKT_LAYERS,x
	and #$FFFD
	bcc :+
	lda f:BWRAM + PKT_LAYERS,x
	and #$FFFE
:
	sta f:BWRAM + PKT_LAYERS,x
	rts

; shared_tables: the same where the room has a picture of its own on layer 2: between the bands layer 2 is not empty but shows that picture. Its map
; lies elsewhere, so channel 1 says for each band and each gap which map it is (BG2SC). Sprites behind the body are behind the room's picture, too,
; where they reach out of his band: on these lines (bl_over) layer 2 is empty, and the text layer shows the picture as on his own.
SHARED_BANDS	= (BANDS_MAX * 2 + 1 + 1 + 2) * 5 + 1	; bands, gaps, one gap in two pieces, and the lines above and below the body's band
SHARED_PLACES	= (BANDS_MAX * 2 + 1 + 1 + 2) * 2 + 1
OVER_FROM	= l_a
OVER_TO		= l_b
shared_tables:
	lda #SHARED_BANDS + SHARED_PLACES
	phb
	pea 0
	plb
	plb
	jsl farena_take
	plb
	bcc :+
	jmp layer_nowhere
:	phx
	lda f:bg2_x
	sta <l_x
	lda f:bg2_y
	dec a				; line 1 is the first one shown
	sta <l_y
	stz <l_from
	lda a:bl_over
	xba
	and #$00FF
	sec
	sbc #16
	bpl :+
	lda #0
:	sta <OVER_FROM
	lda a:bl_over + 2
	xba
	and #$00FF
	sta <OVER_TO
	lda #0				; his lines, from the first to the last: there the text layer shows the picture. No band: none
	ldy a:bl_bands
	beq @none
	lda a:bl_band + BAND_TOP
	cmp <OVER_FROM
	bcc :+
	lda <OVER_FROM
:	sta f:behind_from
	lda a:bl_band + BAND_END - 8,y
	cmp <OVER_TO
	bcs @none
	lda <OVER_TO
@none:	sta f:behind_to
	ldx a:bl_layer
	lda f:T + LAYER_EMPTY,x
	sta <l_line
	plx
	phx
	ldy #0
	bra @test
@band:	lda a:bl_band + BAND_TOP,y
	jsr shared_gap
	lda a:bl_band + BAND_END,y
	sta <l_from
	sec
	sbc a:bl_band + BAND_TOP,y
	sta f:BWRAM,x
	lda a:bl_band + BAND_H,y
	sta f:BWRAM + 1,x
	lda a:bl_band + BAND_V,y
	sta f:BWRAM + 3,x
	txa
	clc
	adc #5
	tax
	tya
	adc #8
	tay
@test:	cpy a:bl_bands
	bcc @band
	lda #SCREEN_H + 1
	jsr shared_gap
	lda #0
	sta f:BWRAM,x
	; and which map
	lda 1,s
	clc
	adc #SHARED_BANDS
	tax
	stz <l_from
	ldy #0
	bra @test_2
@band_2:
	lda a:bl_band + BAND_TOP,y
	jsr shared_place
	lda a:bl_band + BAND_END,y
	sta <l_from
	sec
	sbc a:bl_band + BAND_TOP,y
	ora #L2_SCREEN << 8
	sta f:BWRAM,x
	inx
	inx
	tya
	clc
	adc #8
	tay
@test_2:
	cpy a:bl_bands
	bcc @band_2
	lda #SCREEN_H + 1
	jsr shared_place
	lda #0
	sta f:BWRAM,x
	lda 1,s
	clc
	adc #SHARED_BANDS + PKT_WINDOW
	ldx <pkt_base
	sta f:BWRAM + PKT_PLACES,x
	lda f:BWRAM + PKT_HDMA,x
	ora #HDMA_PLACES_BIT
	sta f:BWRAM + PKT_HDMA,x
	pla
	jmp table_there

; shared_gap: from l_from up to line A the room's picture, and nothing where the sprites behind the body are. In and out as picture_gap. Changes l_to
shared_gap:
	cmp <OVER_FROM
	bcc picture_gap
	beq picture_gap
	sta <l_to
	lda <l_from
	cmp <OVER_TO
	lda <l_to
	bcs picture_gap
	lda <OVER_FROM
	cmp <l_from
	bcc :+
	pha
	jsr picture_gap
	pla
	sta <l_from
:	jsr over_end
	beq :+
	sta f:BWRAM,x
	lda <l_line
	clc
	sbc <l_from			; line 1 is the first one shown
	sta f:BWRAM + 3,x
	lda #L2_EMPTY
	sta f:BWRAM + 1,x
	txa
	clc
	adc #5
	tax
:	jsr over_done
	; falls into picture_gap

; picture_gap: the room's picture from l_from up to line A. X = place in the table, goes on. Keeps Y. Changes l_from
picture_gap:
	sec
	sbc <l_from
	beq @done
	bcc @done
@part:	pha
	cmp #BAND_MOST + 1
	bcc :+
	lda #BAND_MOST
:	sta f:BWRAM,x
	lda <l_x
	sta f:BWRAM + 1,x
	lda <l_y
	sta f:BWRAM + 3,x
	txa
	clc
	adc #5
	tax
	pla
	sec
	sbc #BAND_MOST
	beq @done
	bcs @part
@done:	rts

; over_end: A = how many lines from l_from to the end of the sprites behind the body, at most up to l_to. over_done: l_from goes on behind these lines,
; and A = l_to. Keep X, Y
over_end:
	lda <OVER_TO
	cmp <l_to
	bcc :+
	lda <l_to
:	sec
	sbc <l_from
	rts
over_done:
	jsr over_end
	clc
	adc <l_from
	sta <l_from
	lda <l_to
	rts

; shared_place, picture_place: the same, and which map
shared_place:
	cmp <OVER_FROM
	bcc picture_place
	beq picture_place
	sta <l_to
	lda <l_from
	cmp <OVER_TO
	lda <l_to
	bcs picture_place
	lda <OVER_FROM
	cmp <l_from
	bcc :+
	pha
	jsr picture_place
	pla
	sta <l_from
:	jsr over_end
	beq :+
	ora #L2_SCREEN << 8
	sta f:BWRAM,x
	inx
	inx
:	jsr over_done
	; falls into picture_place
picture_place:
	sec
	sbc <l_from
	beq @done
	bcc @done
@part:	pha
	cmp #BAND_MOST + 1
	bcc :+
	lda #BAND_MOST
:	ora #PICTURE_SCREEN << 8
	sta f:BWRAM,x
	inx
	inx
	pla
	sec
	sbc #BAND_MOST
	beq @done
	bcs @part
@done:	rts

; gap: nothing from l_from up to line A. X = place in the table, goes on. Keeps Y
gap:
	sec
	sbc <l_from
	beq @done
	bcc @done
	cmp #BAND_MOST + 1
	bcs @more
	cmp <l_w
	bcs @more
	sta f:BWRAM,x			; one entry has room for all of it: the most frequent
	lda <l_line
	clc
	sbc <l_from
	sta f:BWRAM + 3,x
	lda #L2_EMPTY
	sta f:BWRAM + 1,x
	txa
	clc
	adc #5
	tax
	rts				; l_from stays: both callers set it anew or are done
@more:	phy
	tay				; lines that are left
@part:	lda <l_line
	clc
	sbc <l_from			; line 1 is the first one shown
	sta f:BWRAM + 3,x
	tya
	cmp #BAND_MOST + 1
	bcc :+
	lda #BAND_MOST
:	cmp <l_w
	bcc :+
	lda <l_w
:	sta f:BWRAM,x
	sta <l_a
	lda #L2_EMPTY
	sta f:BWRAM + 1,x
	lda <l_from
	clc
	adc <l_a
	sta <l_from
	txa
	clc
	adc #5
	tax
	tya
	sec
	sbc <l_a
	tay
	bne @part
	ply
@done:	rts

; layer_taken: he takes the layer from the room's picture: its registers go with this packet, and the picture stands on the text layer on his lines, in
; these colours. The backgrounds' two routines want DB = 0
layer_taken:
	phb
	pea 0
	plb
	plb
	lda #L2_SCREEN
	jsl back_boss
	lda f:BWRAM + $10000 + bl_layer
	tax
	lda f:T + LAYER_SHADES + 2,x
	sta f:behind_colours + 2
	lda f:T + LAYER_SHADES,x
	sta f:behind_colours
	plb
	rts
; layer_back: the room has its layer again, and its picture stands nowhere else
layer_back:
	phb
	pea 0
	plb
	plb
	lda #0
	sta f:behind_colours
	jsl back_boss_gone
	plb
	rts
