; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The map of the room. The original's routines: loop 0x414640, one row of the map 0x4143C0. A black rectangle grows in nine steps, then two
; more rows of the map show in each step, one point for each block, and a dot blinks where the player stands. The room stands still behind.
;
; Layer 3 draws the map in three colours. The fourth and darkest one and the edges at the sides are sprites behind it, and so is the dot, which
; shows through a hole. The rectangle needs no tiles of its own: its lines are one black row of the map, shown again and again.
;
; The Outer Wall is so high that its map stands beside the status display's lines, and the display stays. A line of layer 3 has one place sideways, so there
; the display's cells and the rectangle's stand in the same rows: BESIDE_... below.
;
; A room wider than the screen (stages 2, 6 and 49) shows the part around the player, and left and right move it: see `pan`. That is ours, the
; original's screen is wide enough for them.
;
; Four routines are called by menu.s while menu_on is SCREEN_MAP, once per
; frame and in this order: map_step (only in a step), map_sprites, map_draw, map_regions. "The map" is in this file always the picture of the
; room; layer 3's own map is "the map's rows" where a row number or an entry is meant (ROW_..., UI_MAP).
; A row of blocks is a line of points; eight of them are a row of tiles.
; Rules for all routines: menu.inc and ui.inc.
.include "menu.inc"
.include "../main/clock.inc"
.export map_step, map_draw, map_sprites, map_regions
.export menu_map_open : far
.export map_open
.import behind_beside : far, behind_edge : far, behind_map_place : far	; behind.s
.import name_letters, name_text : far, name_narrow : far
.import items_leave, items_again		; items.s
.import pause_state : far		; pause.s
.import ui_tiles, ui_palettes, boss_frame_7

MAP_MAX		= 240			; columns that fit on the screen; a wider room shows the part around the player
PAN_SPEED	= 2			; points by which left and right move such a room's map in a frame
PAN_ROWS	= 24			; a wide room may be so high: three rows of tiles, each with its own part of UI_TEXT
PAN_BYTES	= MAP_MAX * 2		; bytes of a row of tiles
PAN_ROOM	= PAN_ROWS / 8 * (PAN_BYTES + JOB_COST) + 2 * (UI_MAP_ROW + JOB_COST)	; bytes of a packet for a move
FRESH_ROWS	= 4			; rows of the map that are drawn again in a frame before it can move
ARROW_ROWS	= 9			; lines of an arrow's black field
ARROWS_SENT	= $8000			; map_arrows: the arrows' tiles are sent; bit 0 = the left one shows, bit 1 = the right one
MIDDLE_X	= 128			; middle of the rectangle; the original's is (160, 120)
MIDDLE_Y	= 112
STEPS		= 8			; steps in which the rectangle grows
ROWS_FIRST	= 11			; rows of tiles that stand in the text box's rows of the map, before those of the display's bars (ROW_LEVEL_RIM) ...
ROW_FIRST	= ROW_BOX
ROW_HOLE	= UI_MAP_ROWS - 1	; ... behind those a row with a hole for the dot, ...
ROW_BLACK	= ROW_HOLE - 1		; ... and a black one
ROW_MORE	= 12			; the other rows of tiles, behind the rectangle: only in rooms higher than 88 blocks
ROWS_MORE	= 12
.assert ROW_FIRST + ROWS_FIRST <= ROW_LEVEL_RIM .and ROW_BOSS_LINE < ROW_BLACK - 1, error, "the map's rows"
; The map beside the status display
BESIDE_Y	= ROW_AMMO * 8		; the display's lines
BESIDE_X	= 104			; the map stands to the right of it, on whole cells both ways
BESIDE_TOP	= 24
BESIDE_COLS	= 10			; the display's columns, from 2 on
BESIDE_BLACK	= 6			; the display's four rows, then its bars' own two, with the rectangle in them: behind the rectangle as well
BESIDE_STEP	= 6			; from this size of the rectangle on it stands in the display's lines
ROW_BESIDE_A	= ROW_BLACK - 1		; the bars' own rows with the map in them. The display's rows with it are the map's first three
ROW_BESIDE_B	= ROW_MORE + ROWS_MORE
.assert (ROW_BESIDE_B + 1) * 8 <= BESIDE_TOP + 180, error, "this row stands behind the rectangle"
TILES_LOW	= TILE_HEALTH - TILE_FREE
TILES_BESIDE	= TILE_CLOCK		; a map beside the display keeps the counter's tiles, too
TILE_HOLE	= 511
CELL_LOW	= 4			; tiles in the borrowed block: 0 left edge, 2 inside, then the same for the lowest row, ...
CELL_EMPTY	= 10
CELL_POINTS	= 12			; ... and the points: four here, two in the row below
TILE_BAR	= TILE_HOLE		; the name's tiles end before it
TILE_ARROWS	= TILE_FREE + MAP_MAX / 8	; behind the first row of a wide map: the left arrow's two tiles, then the right one's
.assert TILE_ARROWS + 4 <= TILE_HEALTH, error, "the arrows' tiles"
.assert PAN_ROWS / 8 * PAN_BYTES <= 2 * UI_LINE_BYTES, error, "the rows of a wide map in UI_TEXT"
BAR_COL		= 7			; the name's bitmap in the black bar
BAR_MIDDLE	= 122 - BAR_COL * 8	; the original writes the name 6 points left of the middle
BAR_DOWN	= 2
BAR_ROOM	= 10 * UI_MAP_ROW + 3 * JOB_COST	; bytes of a packet for its two rows of the map, for hiding the status display, and for the boss bar's three
HUD_BOTTOM	= 48			; the status display ends above this line
PALETTE		= 1			; the text box's frame has it; the box is never open here. The boss bar's frame has it as well: boss_bar_yields

NOT_YET		= $FFFF

; map_state
GROWING		= 0
OPEN		= 1
SHRINKING	= 2
OVER		= 3

.segment "BWREST" : far
map_items:	.res 2			; not 0: opened from the list of items, which comes back afterwards

SCREEN_VARS MAP_VARS
SCREEN_VAR map_state, 2
SCREEN_VAR map_n, 2			; size of the rectangle in eighths, $FFFF = none
SCREEN_VAR map_count, 2			; steps since the map is open
SCREEN_VAR map_w, 2			; the map in points
SCREEN_VAR map_h, 2
SCREEN_VAR map_cols, 2			; tiles in a row
SCREEN_VAR map_low, 2			; rows of tiles that fit before the tiles of the status display's bars
SCREEN_VAR map_middle_x, 2		; middle of the rectangle
SCREEN_VAR map_middle_y, 2
SCREEN_VAR map_tile, 2			; beside the display: the first tile of this row of tiles ...
SCREEN_VAR map_tiles, 2			; ... and its tiles up to the last one with something in it
SCREEN_VAR map_x, 2			; its place on the screen
SCREEN_VAR map_y, 2
SCREEN_VAR map_from, 2			; first column of the room that shows
SCREEN_VAR map_dot_x, 2			; where the player stands in the map ...
SCREEN_VAR map_dot_y, 2			; ... $7FFF = not in it
SCREEN_VAR map_dot_kind, 2			; colour of the map there
SCREEN_VAR map_target, 2			; rows that are to be seen
SCREEN_VAR map_rows, 2			; rows whose tiles are sent
SCREEN_VAR map_at, 2			; the next row in MAP_BLOCKS
SCREEN_VAR map_bar, 2			; 0 = bar and colours are not sent yet, 1 = in this frame, 2 = before
SCREEN_VAR map_loaded, 2			; not 0: the sprites' pictures are sent
SCREEN_VAR map_name_col, 2			; the name's first column in UI_NAME ...
SCREEN_VAR map_name_cols, 2			; ... and how many there are. NOT_YET = the name is not drawn yet
SCREEN_VAR map_bytes, 2			; bytes of a row of tiles
SCREEN_VAR map_black, 2			; map_n of the black row in the map
SCREEN_VAR map_left, 2			; the rectangle on the screen
SCREEN_VAR map_top, 2
SCREEN_VAR minimap_right, 2
SCREEN_VAR minimap_bottom, 2
SCREEN_VAR map_buffer, 2			; where `line` draws: UI_TEXT, or a row of tiles' own part of it
SCREEN_VAR map_fresh, 2			; a wide room: rows that stand in their parts of UI_TEXT as the screen shows them
SCREEN_VAR map_frame, 2			; sh_frames when `pan` ran last
SCREEN_VAR map_arrows, 2
SCREEN_VAR map_move, 2			; points by which the map moves in this frame: pan_plan
.export map_x, map_y, map_h, map_middle_x, map_middle_y, map_rows, map_items

.segment UI_CODE
.a16
.i16

; menu_map_open: the map button, or the script command <MLP. From the list of items (the script of the Map System) that one closes first.
; Called far. The map stands there from the next frame on; when it is closed, host_answer tells the script.
; Changes: A, map_items, menu_next; from the list also what items_leave changes.
menu_map_open:
	lda menu_on
	cmp #SCREEN_ITEMS
	bne :+
	PUT 1, map_items
	jsr items_leave			; it calls map_open when it has closed
	rtl
:
	PUT SCREEN_MAP, menu_next
	rtl

; map_open: the first frame: size and place of the map, what it needs of the room's sprites (freeze, borrow), and every variable's first value.
; Nothing is drawn yet but the black bar for the room's name. From menu.s, and from items.s when the list has closed.
; Changes: A, X, Y, u_a to u_f, u_ptr, all map_..., cover_..., the rows of the map in the middle of the screen (empty). Queues nothing itself.
map_open:
	lda #SCREEN_MAP
	jsr menu_open
	; The size, and for a wide room the part around the player
	lda room_h
	sta map_h
	lda #0
	sta map_from
	lda room_w
	cmp #MAP_MAX + 1
	bcc @width
	; a wide room: the player in the middle of what shows, as far as the room goes on both sides
	sbc #MAP_MAX
	sta <u_a
	lda host_quote_x
	sec
	sbc #MAP_MAX / 2
	bcs :+
	lda #0
:
	cmp <u_a
	bcc :+
	lda <u_a
:
	sta map_from
	lda #MAP_MAX
@width:
	sta map_w
	clc
	adc #7
	lsr
	lsr
	lsr
	sta map_cols
	; map_low = TILES_LOW / map_cols: how many rows of tiles fit below the tiles of the display's bars
	eor #$FFFF
	inc
	sta <u_a
	ldy #0
	lda #TILES_LOW
:
	clc
	adc <u_a
	bcc :+
	iny
	bra :-
:
	tya
	sta map_low
	; In the middle of the screen
	PUT MIDDLE_X, map_middle_x
	PUT MIDDLE_Y, map_middle_y
	lda map_w
	lsr
	eor #$FFFF
	sec
	adc #MIDDLE_X
	sta map_x
	lda map_h
	lsr
	eor #$FFFF
	sec
	adc #MIDDLE_Y
	sta map_y
	jsl behind_map_place
	; A map that would reach into the display's lines stands beside the display
	lda map_y
	cmp #HUD_BOTTOM
	bcs :+
	PUT BESIDE_X, map_x
	PUT BESIDE_TOP, map_y
	lda map_w
	lsr
	adc #BESIDE_X
	sta map_middle_x
	lda map_h
	lsr
	clc
	adc #BESIDE_TOP
	sta map_middle_y
	PUT TILE_FREE, map_tile
	lda #0
	sta map_tiles
:
	; The dot
	lda #$7FFF
	sta map_dot_y
	lda host_quote_x
	sec
	sbc map_from
	sta map_dot_x
	cmp map_w
	bcs :+
	lda host_quote_y
	cmp map_h
	bcs :+
	sta map_dot_y
	jsr row_start
	clc
	adc map_dot_x
	tax
	jsr kind
	sta map_dot_kind
:
	lda #0
	jsr row_start
	sta map_at

	; What stands behind the rectangle when it is open. Beside a very wide one there is no room for more sprites in a line
	lda #0
	sta cover_x1
	jsr freeze
	lda map_w
	tax
	lda map_x
	dec
	cpx #200
	bcc :+
	lda #0
:
	sta cover_x0
	lda map_x
	sec
	adc map_w
	cpx #200
	bcc :+
	lda #SCREEN_W + 16
:
	sta cover_x1
	lda map_y
	dec
	sta cover_y0
	sec
	adc map_h
	inc
	sta cover_y1
	lda #1
	tax
	jsr borrow

	; The bar takes the first two rows, and the room's name in the middle of the screen makes way
	jsr menu_rows_free
	ldx #0
	lda #MAP_BLACK
:
	sta f:BWRAM + UI_MAP,x
	inx
	inx
	cpx #2 * UI_MAP_ROW
	bne :-
	lda #0
	jsr map_touch
	inc
	jsr map_touch
	lda map_y
	cmp #HUD_BOTTOM
	lda #NAME_ROW
	ldx #NAME_ROW + 2
	bcs :+
	lda #BESIDE_BLACK
	ldx #ROW_BESIDE_B + 1
:
	jsr menu_clear
	PUT NOT_YET, map_name_cols

	lda #0
	sta map_state
	sta map_count
	sta map_target
	sta map_rows
	sta map_bar
	sta map_loaded
	sta map_fresh
	sta map_arrows
	sta map_move
	dec
	sta map_n
	sta map_black
	PUT UI_TEXT, map_buffer
	rts

; row_start: offset of a row in MAP_BLOCKS: row * room_w + map_from.
; In:      A = row.
; Out:     A = offset of its first column that shows. Carry clear.
; Keeps:   X, Y.
row_start:
	stz $2250			; the arithmetic unit multiplies
	sta $2251
	lda room_w
	sta $2253
	nop
	lda map_from
	clc
	adc $2306
	rts

; kind: the colour of a block on the map.
; In:      X = offset in MAP_BLOCKS.
; Out:     A = 0 (the darkest: no point of its own) to 3.
; Changes: X, Y, u_ptr.
kind:
	lda room_attrs
	sta <u_ptr
	lda room_attrs + 1
	sta <u_ptr + 1
	lda f:MAP_BLOCKS,x
	and #$00FF
	tay
	lda [<u_ptr],y
	and #$00FF
	tax
	lda f:map_kind,x
	and #$00FF
	rts

; bar_text: the room's name on black, in UI_NAME, where otherwise the name that comes at a door is drawn (fade.s).
; Out:     map_name_col, map_name_cols: which columns of the bitmap have letters.
; Changes: A, X, Y, u_a to u_f, u_ptr.
; Cost:    37,000 cycles.
bar_text:
	lda name_text			; the name that a script may be showing stays the same
	pha
	lda name_text + 2
	pha
	lda host_stage
	jsl host_stage_name
	sta name_text + 2
	txa
	sta name_text
	lda name_narrow
	pha
	lda set_narrow
	sta name_narrow
	lda #UI_NAME - (GLYPH_Y - BAR_DOWN) * 2
	ldx #BAR_MIDDLE
	ldy #0				; on the bar's black the letters need no edge
	jsr name_letters
	; Which columns have letters: the text begins as far left of the middle as it ends right of it
	lda <u_f			; the last letter's last column is empty, so the column before the next letter is enough
	dec
	dec
	lsr
	lsr
	lsr
	sta <u_a
	lda #2 * BAR_MIDDLE
	sec
	sbc <u_f
	cmp <u_f
	beq @no_name
	lsr
	lsr
	lsr
	sta map_name_col
	eor #$FFFF
	sec
	adc <u_a
	inc
	bra :+
@no_name:
	lda #0
:
	sta map_name_cols
	pla
	sta name_narrow
	pla
	sta name_text + 2
	pla
	sta name_text
	ldx #0
:
	lda f:BWRAM + UI_NAME_FREE,x	; colour 3 behind the letters
	ora f:BWRAM + UI_NAME,x
	sta f:BWRAM + UI_NAME,x
	inx
	inx
	cpx #UI_NAME_BYTES
	bne :-
	rts

; ---------------------------------------------------------------- a step

; map_step: one step: the rectangle grows; then two more rows of the map in each step, until a button closes it; then it shrinks.
; Changes: A, X, Y, u_a, u_b, map_state, map_n, map_target, map_count; when it is left also menu_leaving, the room's hidden sprites and map rows.
map_step:
	lda map_state
	asl
	tax
	jmp (@states,x)
@states:	.addr @growing, @open, @shrinking, @over

@growing:
	lda map_n
	cmp #STEPS
	beq :+
	inc
	sta map_n
	rts
:
	lda map_loaded
	bne :+
@over:
	rts
:
	PUT OPEN, map_state		; and the sprites behind it need not be drawn any more
	lda #FROZEN_HIDDEN
	jsr frozen_cover
@open:
	lda menu_pressed
	bit #BUTTONS_GO_ON
	bne @leave
	lda map_target
	inc
	inc
	cmp map_h
	bcc :+
	lda map_h
:
	sta map_target
	MORE map_count
	rts
@leave:
	PUT SHRINKING, map_state
	lda #0
	jsr frozen_cover
	jsr give_back_start
	lda map_h			; the last row of tiles in the text box's rows of the map is the one that has to be empty above a question (ROW_PROMPT): nobody else empties it
	cmp #(ROWS_FIRST - 1) * 8 + 1
	bcc @done
	.assert ROW_FIRST + ROWS_FIRST = ROW_PROMPT, error, "the map's last row of tiles"
	lda #ROW_PROMPT - 1
	ldx #ROW_PROMPT
	jsr menu_clear
	lda map_h
	cmp #ROWS_FIRST * 8 + 1
	bcc @done
	lda #ROW_MORE			; these rows come out from behind the rectangle
	ldx #ROW_BESIDE_B + 1
	jmp menu_clear
@shrinking:
	lda map_n
	dec
	sta map_n
	cmp #$FFFE
	bne @done
	PUT OVER, map_state
@done:
	rts

; ---------------------------------------------------------------- drawing

; map_draw: once per frame, from ui_end. While it opens and stands: name and colours, the sprites' pictures, the black row, the rows of the map
; that are due, and a wide room's movement. While it closes: what was borrowed goes back, then the bars, and at last the room comes, or the list of
; items again. A part that finds no room in the packet is tried again in the next frame; while the map closes, those behind it wait for it.
; Changes: A, X, Y, the scratch, all map_.... Queues.
map_draw:
	jsr edges
	lda map_bar
	bne :+
	jsr bar_send
:
	lda map_state
	cmp #SHRINKING
	bcs @back
	lda map_loaded
	bne @loaded
	lda map_bar
	cmp #1
	bne @load
	inc
	sta map_bar
	lda <up_left			; the bar's rows of layer 3 follow at the end of this frame: their room is put aside
	sec
	sbc #BAR_ROOM
	bcc @loaded
	sta <up_left
	jsr load
	lda <up_left
	clc
	adc #BAR_ROOM
	sta <up_left
	bra @loaded
@load:
	jsr load
@loaded:
	jsr black_row
@rows:	; rows of the map that are due: two in each step
	lda map_rows
	cmp map_target
	bcs @all
	jmp rows
@all:
	jmp pan
@done:
	rts

@back:
	jsr black_row
	jsr give_back
	bcs @done
	lda map_state
	cmp #OVER
	bne @done
	; the rectangle has gone. In this order: the room's sprites are all there, the boss's bar has its palette again, the display is back
	jsr room_whole
	bcs @done
	jsr boss_bar_back
	bcs @done
	jsr menu_close
	bcs @done
	lda map_items
	bne :+
	lda #0				; whoever waits for an answer: none
	jsl host_answer
	rts
:
	jmp items_again

; edges: the rectangle on the screen in this frame, map_n eighths of the map's size round its middle. The divisions cut off, as in the original.
; Out:     map_left, map_top, and behind the last point and line minimap_right, minimap_bottom.
; Changes: A, u_a, u_b. Keeps X, Y.
edges:
	lda map_n
	bpl :+
	lda #0
:
	sta <u_b
	lda map_w
	jsr @part
	eor #$FFFF
	sec
	adc map_middle_x
	sta map_left
	lda <u_a
	clc
	adc map_middle_x
	sta minimap_right
	lda map_h
	jsr @part
	eor #$FFFF
	sec
	adc map_middle_y
	sta map_top
	lda <u_a
	clc
	adc map_middle_y
	sta minimap_bottom
	rts
@part:	; A, u_a = A * u_b / 16
	stz $2250
	sta $2251
	lda <u_b
	sta $2253
	nop
	bra :+
:
	lda $2306
	lsr
	lsr
	lsr
	lsr
	sta <u_a
	rts

; bar_send: the name's tiles, only those with letters, their cells in the black bar, and the map's three colours.
; Out:     map_bar = 1 when all of it is in the packet, else it stays 0.
; Changes: A, X, Y, u_a to u_f, u_ptr. Queues.
bar_waits:
	rts
bar_send:
	lda map_name_cols
	bpl :+
	UNLESS_LATE CLOCK_LINE, bar_waits	; the name takes 37,000 cycles, and in a great fight the map's first frame has not got them any more: then it comes in the next one
	jsr bar_text
:
	ROOM_OR 3, UI_NAME_BYTES + 8 + FRAME_TILES * 16, @full
	UPLOAD map_palette, UP_CGRAM, PALETTE * 4, 8
	jsr boss_bar_yields
	PUT 1, map_bar
	lda map_name_cols
	beq @full
	asl
	pha
	eor #$FFFF
	sec
	adc #TILE_BAR | 6 << 10 | FRONT
	sta <u_e			; map entry of the first tile
	pla
	asl
	asl
	asl
	asl
	sta <up_size
	lda map_name_col
	asl
	pha
	asl
	asl
	asl
	asl
	adc #UI_NAME
	sta <up_src
	lda #^BWRAM
	sta <up_bank
	lda <u_e
	and #$01FF
	asl
	asl
	asl
	adc #VRAM_BG3_CHR
	sta <up_dest
	lda #UP_VRAM
	jsl fupload
	pla
	clc
	adc #UI_MAP + BAR_COL * 2
	; their cells in the bar's two rows: a column of the name is two tiles, one below the other
	tax
	lda map_name_cols
	tay
	lda <u_e
@cell:
	sta f:BWRAM,x
	inc
	sta f:BWRAM + UI_MAP_ROW,x
	inc
	inx
	inx
	dey
	bne @cell
	lda #0
	jsr map_touch
	inc
	jsr map_touch
@full:
	rts

; boss_bar_yields: a boss bar stands on the screen, and the map takes the palette of its frame. The frame has the bar's own from now on, with tiles for it.
; boss_bar_back ends that. Without a boss's bar neither does anything.
; Changes: A, X, the bar's three rows of the map. Queues.
MAP_BOSS	= BWRAM + UI_MAP + BOSS_ROW * UI_MAP_ROW
BAR_PALETTE	= 7 << 10
boss_bar_yields:
	lda f:MAP_BOSS + 2
	cmp #NOTHING
	beq bar_done
	jsr menu_rows_free
	ldx #3 * UI_MAP_ROW - 2
@cell:
	lda f:MAP_BOSS,x
	and #BAR_PALETTE
	cmp #PALETTE << 10
	bne @next
	lda f:MAP_BOSS,x
	ora #BAR_PALETTE
	sta f:MAP_BOSS,x
@next:
	dex
	dex
	bpl @cell
	UPLOAD boss_frame_7, UP_VRAM, VRAM_BG3_CHR + FRAME_TILE * 8, FRAME_TILES * 16
; bar_rows: the three rows of the boss's bar have changed: map_send sends them. Changes A.
bar_rows:
	.repeat 3, K
	lda #BOSS_ROW + K
	jsr map_touch
	.endrepeat
bar_done:
	rts
; boss_bar_back: the map is closed, only the name above is still there. It goes, and the frame has its palette again, all in one picture; the room comes back in the
; next one.
; Out:     carry set = that is not possible yet, or has just happened: ask again in the next frame. Carry clear = there is nothing to do any more.
; Changes: A, X, Y, u_b, the rows of the map. Queues.
boss_bar_back:
	lda f:MAP_BOSS + 2
	and #BAR_PALETTE
	cmp #BAR_PALETTE
	beq :+
	clc
	rts
:
	ROOM_OR 8, FRAME_TILES * 16 + 8 + 5 * UI_MAP_ROW, @wait
	lda #0
	ldx #2
	jsr menu_clear
	ldx #3 * UI_MAP_ROW - 2
	; the cells that show the frame's tiles get its palette again, but for the tile FRAME_HEART
@cell:
	lda f:MAP_BOSS,x
	and #BAR_PALETTE | $03FF
	sec
	sbc #BAR_PALETTE | FRAME_TILE
	cmp #FRAME_TILES
	bcs @next
	cmp #FRAME_HEART - FRAME_TILE
	beq @next
	lda f:MAP_BOSS,x
	and #.loword(~BAR_PALETTE)
	ora #PALETTE << 10
	sta f:MAP_BOSS,x
@next:
	dex
	dex
	bpl @cell
	UPLOAD ui_tiles + FRAME_TILE * 16, UP_VRAM, VRAM_BG3_CHR + FRAME_TILE * 8, FRAME_TILES * 16
	UPLOAD ui_palettes + PALETTE * 8, UP_CGRAM, PALETTE * 4, 8
	jsr bar_rows
@wait:
	sec
	rts

; load: the room's sprite pictures that are in the way are saved, then ours come: palette, edges, empty cell, points, and the lowest row of
; sprites, whose picture depends on how many lines the map has in it.
; Out:     map_loaded = 1 when all of it is in the packet.
; Changes: A, X, Y, u_a, u_b. Queues.
load:
	jsr borrow_send
	bcc @saved
	jmp @full
@saved:
	ROOM_OR 7, 256 + 192 + 128 + 256 + 32, @full
	lda borrowed_palettes
	asl
	asl
	asl
	asl
	adc #128
	sta <u_a
	lda #.loword(map_sprite_palette)
	sta <up_src
	lda #^map_sprite_palette
	sta <up_bank
	lda <u_a
	sta <up_dest
	lda #32
	sta <up_size
	lda #UP_CGRAM
	jsl fupload
	lda #.loword(map_back)
	sta <up_src
	lda #0				; left edge and inside
	ldx #128
	jsr @tiles
	lda #16
	ldx #128
	jsr @tiles
	lda #CELL_EMPTY			; the empty cell and the points
	ldx #192
	jsr @tiles
	lda #CELL_EMPTY + 16
	ldx #128
	jsr @tiles
	lda map_h			; the lowest row of sprites: how many lines
	and #$000F
	xba				; * 256
	clc
	adc #.loword(map_back_low)
	sta <up_src
	lda #CELL_LOW
	ldx #128
	jsr @tiles
	lda #CELL_LOW + 16
	ldx #128
	jsr @tiles
	.assert ^map_back = ^map_sprite_palette .and ^map_back = ^map_back_low, lderror, "the map's data must be in one bank"
	PUT 1, map_loaded
@full:
	rts
@tiles:	; A = first tile in the borrowed block, X = bytes. The next ones follow in ROM
	clc
	adc block_tiles
	asl
	asl
	asl
	asl
	adc #VRAM_OBJ_CHR
	sta <up_dest
	stx <up_size
	phx
	lda #UP_VRAM
	jsl fupload
	pla
	clc
	adc <up_src
	sta <up_src
	rts

; black_row: the rectangle's row of the map, as wide as it is in this frame; and once more with the hole when the map opens. Beside the display
; also the rows of beside_black.
; Changes: A, X, Y, u_a to u_e, u_ptr, map_black (NOT_YET when the hole's tile has found no room: once more in the next frame). Queues (that tile).
black_row:
	lda map_state
	cmp #OPEN
	bne :+
	lda #STEPS + 1
	bra @size
:
	lda map_n
@size:	; what the row was made for: nothing to do when it is the same
	cmp map_black
	bne :+
	rts
:
	sta map_black
	lda map_y
	cmp #HUD_BOTTOM
	bcs :+
	jsr beside_black
:
	lda map_black
	cmp #STEPS + 1
	beq :+
	lda minimap_right
	sec
	sbc map_left
	bra @width
:
	lda map_w
	inc
	inc
@width:
	pha
	lda #ROW_BLACK
	jsr map_touch
	pla
	sta <u_a			; points
	lsr
	lsr
	lsr
	tay				; whole cells
	ldx #UI_MAP + ROW_BLACK * UI_MAP_ROW
	lda #NOTHING
	sta f:BWRAM,x
	tya
	beq @part
	lda #MAP_BLACK
@whole:
	inx
	inx
	sta f:BWRAM,x
	dey
	bne @whole
@part:
	phx
	lda <u_a
	and #7
	asl
	tax
	lda f:map_half,x		; nothing for 0
	plx
@rest:
	inx
	inx
	cpx #UI_MAP + (ROW_BLACK + 1) * UI_MAP_ROW
	bcs @hole
	sta f:BWRAM,x
	lda #NOTHING
	bra @rest

@hole:
	lda #ROW_BLACK
	jsl behind_edge			; beside it, with a boss's room behind it
	lda map_dot_y
	bpl @has_dot
	jmp @done
@has_dot:
	lda map_state
	cmp #OPEN
	beq @is_open
	jmp @done
@is_open:
	ROOM_OR 1, 16, @later
	lda #16
	jsl farena_take
	bcc @tile
	jmp @later
@tile:
	; The tile: black, but for the dot's column and what lies beyond the map
	stx <u_c
	lda map_dot_x
	inc				; the row begins with the edge
	jsr point
	tax
	lda f:holes,x
	sta <u_a
	lda map_w
	inc
	inc
	sta <u_b
	lda map_dot_x
	inc
	eor <u_b
	and #$FFF8
	bne :+				; the dot is not in the last cell
	lda <u_b
	jsr point
	tax
	lda f:parts,x
	and <u_a
	sta <u_a
:
	ldx <u_c
	ldy #8
	lda <u_a
:
	sta f:BWRAM,x
	inx
	inx
	dey
	bne :-
	lda <u_c
	sta <up_src
	lda #^BWRAM
	sta <up_bank
	lda #VRAM_BG3_CHR + TILE_HOLE * 8
	sta <up_dest
	lda #16
	sta <up_size
	lda #UP_VRAM
	jsl fupload
	; Its row: the black one with that tile
	lda #ROW_HOLE
	jsr map_touch
	ldx #UI_MAP + ROW_BLACK * UI_MAP_ROW
	ldy #UI_MAP + ROW_HOLE * UI_MAP_ROW
	lda #UI_MAP_ROW - 1
	phb
	mvn #^BWRAM, #^BWRAM
	plb
	lda map_dot_x
	inc
	lsr
	lsr
	lsr
	inc
	asl
	tax
	lda #TILE_HOLE | 6 << 10 | FRONT
	sta f:BWRAM + UI_MAP + ROW_HOLE * UI_MAP_ROW,x
@done:
	rts
@later:
	PUT NOT_YET, map_black
	rts

; point: In: A = column. Out: A = offset in holes and in parts, (A & 7) * 2. Keeps X, Y.
point:
	and #7
	asl
	rts

; Words for both bit planes of a row of a tile
holes:	.word $7F7F, $BFBF, $DFDF, $EFEF, $F7F7, $FBFB, $FDFD, $FEFE	; all but one point
parts:	.word $FFFF, $8080, $C0C0, $E0E0, $F0F0, $F8F8, $FCFC, $FEFE	; the first points; all for 0

; rows: the next two rows of the map: their points, their tiles and, when they begin a row of tiles, its cells. The tiles of the whole row of tiles
; are sent each time.
; Changes: A, X, Y, u_a to u_f, u_ptr, map_rows, map_at, map_bytes, map_tile, map_tiles. Without room in the packet nothing happens. Queues.
rows:
	lda map_cols
	asl
	asl
	asl
	asl
	sta map_bytes
	clc
	adc #4 * JOB_COST + 4 * UI_MAP_ROW
	cmp <up_left
	bcc :+
	rts
:
	lda map_rows
	and #7
	bne @lines
	lda map_y
	cmp #HUD_BOTTOM
	bcs :+
	jsr beside_tiles
:
	lda map_bytes
	tax
	lda #0
:
	dex
	dex
	sta f:BWRAM + UI_TEXT,x
	cpx #0
	bne :-
	jsr cells
	; two rows of blocks, unless only one is due
@lines:
	lda map_rows
	pha
	jsr line
	lda map_rows
	inc
	cmp map_target
	bcs :+
	sta map_rows
	jsr line
:
	MORE map_rows
	pla
	jsr first_tile
	asl
	asl
	asl
	adc #VRAM_BG3_CHR
	sta <up_dest
	lda #UI_TEXT
	sta <up_src
	lda #^BWRAM
	sta <up_bank
	lda map_y
	cmp #HUD_BOTTOM
	lda map_bytes
	bcs :+
	lda map_tiles			; the empty ones at the end of the row have none
	beq @none
	asl
	asl
	asl
	asl
:
	sta <up_size
	lda #UP_VRAM
	jsl fupload
@none:
	rts

; first_tile: the bars of the status display keep their tiles: rows of tiles that do not fit below them (map_low) go on at TILE_NAME.
; In:      A = row of the map.
; Out:     A = first tile of its row of tiles.
; Changes: X, u_a. Keeps Y.
first_tile:
	sta <u_a
	lda map_y
	cmp #HUD_BOTTOM
	bcs :+
	lda map_tile
	rts
:
	lda <u_a
	lsr
	lsr
	lsr
	stz $2250
	cmp map_low
	bcc @low
	sbc map_low
	ldx #TILE_NAME
	bra :+
@low:
	ldx #TILE_FREE
:
	sta $2251
	lda map_cols
	sta $2253
	txa
	clc
	adc $2306
	rts

; cells: the map entries of the row of tiles that begins with row map_rows, and what lies beside them: the display or the room's picture.
; Changes: A, X, Y, u_a to u_d, u_ptr.
cells:
	lda map_rows
	lsr
	lsr
	lsr
	cmp #ROWS_FIRST
	bcc :+
	sbc #ROWS_FIRST
	clc
	adc #.loword(ROW_MORE - ROW_FIRST)
:
	clc
	adc #ROW_FIRST
	sta <u_d
	jsr map_touch
	xba				; * 64
	lsr
	lsr
	adc #UI_MAP
	tax
	; the row empty, then the map's tiles from the second cell on
	ldy #32
	lda #NOTHING
	phx
:
	sta f:BWRAM,x
	inx
	inx
	dey
	bne :-
	lda map_y
	cmp #HUD_BOTTOM
	lda map_cols
	bcs :+
	lda map_tiles
:
	tay
	lda map_rows
	jsr first_tile
	ora #PALETTE << 10 | FRONT
	plx
	cpy #0
	beq @end
:
	inx
	inx
	sta f:BWRAM,x
	inc
	dey
	bne :-
@end:
	lda <u_d
	jsl behind_beside		; and on both sides the room's picture behind a boss
	lda map_y
	cmp #HUD_BOTTOM
	bcs :+
	lda map_rows
	cmp #HUD_BOTTOM - BESIDE_TOP
	bcs :+
	jmp beside_cells
:
	rts

; ---------------------------------------------------------------- the map beside the status display

; beside_tiles: a map beside the display: how many tiles of the next row of tiles have something in them, and the first one. There are not enough
; tiles for all of a map this high.
; In:      map_rows, map_at = the row of blocks with which it begins.
; Out:     map_tile, map_tiles.
; Changes: A, X, Y, u_b to u_e, u_ptr.
beside_tiles:
	lda room_attrs
	sta <u_ptr
	lda room_attrs + 1
	sta <u_ptr + 1
	lda map_h			; the rows of blocks in it
	sec
	sbc map_rows
	cmp #8
	bcc :+
	lda #8
:
	sta <u_b
	lda map_tile
	clc
	adc map_tiles
	sta map_tile
	lda map_w
	sta <u_c			; columns up to the last one that is not empty
	clc
	adc map_at
	tax
@column:
	dex
	stx <u_d
	ldy <u_b
	sty <u_e
@block:
	lda f:MAP_BLOCKS,x
	and #$00FF
	tay
	lda [<u_ptr],y
	and #$00FF			; attribute 0 is the darkest colour, which has no point
	bne @found
	txa
	clc
	adc room_w
	tax
	dec <u_e
	bne @block
	ldx <u_d
	dec <u_c
	bne @column
@found:
	lda <u_c
	clc
	adc #7
	lsr
	lsr
	lsr
	sta map_tiles
	adc map_tile			; carry is clear
	cmp #TILES_BESIDE + 1
	bcc :+
	lda map_tile
	cmp #TILE_NAME
	bcs :+
	PUT TILE_NAME, map_tile
:
	rts

; beside_cells: a row of tiles of the map has got its cells: the display's cells beside them, on the other side of the row's end, and the same for the row that
; the bars have for some of their lines.
; In:      A = map_rows, below 24: 0, 8 or 16.
; Changes: A, X, Y, u_a, u_b, u_c.
beside_cells:
	lsr
	lsr
	lsr
	sta <u_a			; 0 to 2
	adc #ROW_AMMO + (BESIDE_TOP - BESIDE_Y) / 8
	pha
	jsr row_offset
	sta <u_b
	lda <u_a
	adc #ROW_FIRST
	jsr row_offset
	sta <u_c
	jsr @display
	lda 1,s
	sec
	sbc #ROW_LEVEL
	bcc @done
	; the row for the bars
	pha
	adc #ROW_LEVEL_RIM - 1		; carry is set
	jsr row_offset
	sta <u_b
	pla
	beq :+
	lda #.loword(ROW_BESIDE_B - ROW_BESIDE_A)
:
	clc
	adc #ROW_BESIDE_A
	jsr map_touch
	jsr row_offset
	tay
	pha
	ldx <u_c
	lda #UI_MAP_ROW - 1
	phb
	mvn #^BWRAM, #^BWRAM
	plb
	pla
	sta <u_c
	jsr @display
@done:
	pla
	rts
@display:	; the display's cells of the row at u_b to the row at u_c
	lda <u_b
	clc
	adc #2 * 2
	tax
	lda <u_c
	clc
	adc #((2 * 8 + 8 - BESIDE_X) & 255) / 8 * 2
	tay
	lda #BESIDE_COLS * 2 - 1
	phb
	mvn #^BWRAM, #^BWRAM
	plb
	rts

; row_offset: In: A = row of layer 3's map. Out: A = its offset in bank BWRAM, carry clear. Keeps X, Y.
row_offset:
	xba				; * 64
	lsr
	lsr
	adc #UI_MAP
	rts

; beside_black: the display's rows once more, with the rectangle of this step in them. They stand in the rows BESIDE_BLACK, which the rectangle covers whenever it
; reaches the display's lines; before that they are empty.
; Changes: A, X, Y, u_b to u_e.
beside_black:
	lda map_state
	cmp #OPEN
	beq @black_too
	lda map_n
	bmi @none
	cmp #BESIDE_STEP
	bcs @black_too
	cmp #BESIDE_STEP - 1
	bne @none
	lda map_state
	cmp #SHRINKING
	bne @none
	lda #BESIDE_BLACK
	ldx #BESIDE_BLACK + 6
	jmp menu_clear
@none:
	rts
@black_too:
	lda minimap_right		; the point behind the last one ...
	sta <u_d
	lda map_left			; ... and the first one
	sta <u_e
	lda map_state
	cmp #OPEN
	bne :+
	inc <u_d			; with the edge around the map
	dec <u_e
:
	lda #0
@row:
	pha
	clc
	adc #ROW_AMMO
	cmp #ROW_AMMO + 4
	bcc :+
	adc #ROW_LEVEL_RIM - ROW_AMMO - 4 - 1	; carry is set
:
	jsr row_offset
	tax
	lda 1,s
	adc #BESIDE_BLACK
	jsr map_touch
	jsr row_offset
	tay
	phy
	lda #UI_MAP_ROW - 1
	phb
	mvn #^BWRAM, #^BWRAM
	plb
	pla
	clc
	adc #(2 + BESIDE_COLS) * 2
	tax
	lda #(2 + BESIDE_COLS) * 8	; the cell's first point
@cell:
	; each cell to the right of the display: black, empty, or with one edge of the rectangle in it
	sta <u_c
	phx
	clc
	adc #8
	sec
	sbc <u_e			; so many of its last columns are black
	beq @empty
	bcc @empty
	cmp #8
	bcs @right
	asl
	tax
	lda f:map_half,x
	eor #$4000			; mirrored
	bra @write
@right:
	lda <u_d
	sec
	sbc <u_c			; so many of its first columns
	beq @empty
	bcc @empty
	cmp #8
	bcs @black
	asl
	tax
	lda f:map_half,x
	bra @write
@black:
	lda #MAP_BLACK
	bra @write
@empty:
	lda #NOTHING
@write:
	plx
	sta f:BWRAM,x
	inx
	inx
	lda <u_c
	clc
	adc #8
	cmp #SCREEN_W
	bne @cell
	pla
	inc
	cmp #6
	beq :+
	jmp @row
:
	rts

; beside_regions: the display's lines, each from the row that has the right things beside the display: its own, the one with black or the map's.
; Line by line; neighbours with the same place in layer 3's map become one region.
; Changes: A, X, Y, u_a to u_i, region_y (HUD_BOTTOM afterwards), region_next, region_stop.
beside_regions:
	lda #BESIDE_Y
	jsr region_screen
	jsr bars_show
	lda #0
	rol
	sta <u_e			; not 0: the bars have rows of their own
	lda #0
	sta <u_f			; lines that are waiting, ...
	lda #BESIDE_Y
@line:
	sta <u_c
	ldx #0				; 0 = the display's row, 2 = with black, 4 = with the map
	cmp map_top
	bcs :+
	inc				; the edge above the open map
	cmp map_top
	bne @have
	lda map_state
	cmp #OPEN
	bne @have
	bra @black
:
	lda map_state
	cmp #OPEN
	bne :+
	lda <u_c
	sbc #BESIDE_TOP			; carry is set
	bcc :+
	cmp map_rows
	bcs :+
	ldx #4
	bra @have
:
	lda map_n
	bmi @have
@black:
	ldx #2
@have:
	lda <u_c
	lsr
	lsr
	lsr
	asl
	asl
	asl
	stx <u_a
	adc <u_a			; row * 8 + kind
	tax
	lda <u_e
	beq @plain
	lda <u_c
	and #7
	beq @rim
	cmp #6
	bcc @plain
@rim:
	lda f:beside_rims - BESIDE_Y,x
	bra :+
@plain:
	lda f:beside_rows - BESIDE_Y,x
:
	sta <u_g
	lda <u_c
	and #7
	ora <u_g
	sec
	sbc <u_c
	sta <u_g			; the line of the map, less that of the screen
	ldy <u_a
	lda #0
	cpy #4
	bne :+
	lda #.loword(8 - BESIDE_X)
:
	sta <u_d
	lda <u_f
	beq @first
	lda <u_g
	cmp <u_h
	bne @flush
	lda <u_d
	cmp <u_i
	beq @more
@flush:
	jsr @send
@first:
	stz <u_f
	lda <u_g
	sta <u_h			; ... from there ...
	lda <u_d
	sta <u_i			; ... with this place sideways
@more:
	inc <u_f
	lda <u_c
	inc
	cmp #HUD_BOTTOM
	beq @send
	jmp @line
@send:
	lda <u_h
	clc
	adc region_y
	tay
	ldx <u_i
	lda <u_f
	jmp region
.segment MENU_DATA
beside_rows:	; for each of the display's rows: the first line of its own row in the map, of that with black, of that with the map
	.word ROW_AMMO * 8, BESIDE_BLACK * 8, 0, 0
	.word (ROW_AMMO + 1) * 8, (BESIDE_BLACK + 1) * 8, ROW_FIRST * 8, 0
	.word ROW_LEVEL * 8, (BESIDE_BLACK + 2) * 8, (ROW_FIRST + 1) * 8, 0
	.word ROW_HEALTH * 8, (BESIDE_BLACK + 3) * 8, (ROW_FIRST + 2) * 8, 0
beside_rims:	; ... and those for the bars' first and last two lines
	.word ROW_AMMO * 8, BESIDE_BLACK * 8, 0, 0
	.word (ROW_AMMO + 1) * 8, (BESIDE_BLACK + 1) * 8, ROW_FIRST * 8, 0
	.word ROW_LEVEL_RIM * 8, (BESIDE_BLACK + 4) * 8, ROW_BESIDE_A * 8, 0
	.word ROW_HEALTH_RIM * 8, (BESIDE_BLACK + 5) * 8, ROW_BESIDE_B * 8, 0
.segment UI_CODE

; line: row map_rows of the map into its tiles in map_buffer: for each block its colour as a point, two bits.
; In:      map_at = its first block. It goes on to the next row.
; Changes: A, X, Y, u_a to u_f, u_ptr.
line:
	lda room_attrs
	sta <u_ptr
	lda room_attrs + 1
	sta <u_ptr + 1
	lda #.loword(map_kind)
	sta <u_e
	lda #^map_kind
	sta <u_f
	lda map_rows
	and #7
	asl
	adc map_buffer
	sta <u_c			; the row's word in the next tile
	lda map_cols
	sta <u_d
	lda map_at
	tax
@tile:
	lda #0				; the upper half of A stays 0
	sep #$20
	.a8
	lda #8
	sta <u_b
	; the two bits of each block's colour go into the two planes; the first block is the leftmost point
@point:
	lda f:MAP_BLOCKS,x
	tay
	lda [<u_ptr],y
	tay
	lda [<u_e],y
	lsr
	rol <u_a
	lsr
	rol <u_a + 1
	inx
	dec <u_b
	bne @point
	rep #$20
	.a16
	phx
	ldx <u_c
	lda <u_a
	sta f:BWRAM,x
	txa
	clc
	adc #16
	sta <u_c
	plx
	dec <u_d
	bne @tile
	lda map_at
	clc
	adc room_w
	sta map_at
	; The last tile may be wider than the map
	lda map_w
	jsr point
	tax
	lda f:parts,x
	pha
	lda <u_c
	sec
	sbc #16
	tax
	pla
	and f:BWRAM,x
	sta f:BWRAM,x
	; The dot shows through a hole
	lda map_rows
	cmp map_dot_y
	bne @done
	lda map_dot_x
	jsr point
	tax
	lda f:holes,x
	pha
	lda map_dot_x			; / 8 * 16
	and #$FFF8
	asl
	sta <u_a
	lda map_rows
	and #7
	asl
	adc <u_a
	adc map_buffer
	tax
	pla
	and f:BWRAM,x
	sta f:BWRAM,x
@done:
	rts

; ---------------------------------------------------------------- a room wider than the screen

; pan: left and right move the map of a wide room, PAN_SPEED points in each frame, as far as the room goes. An arrow stands at each side where
; more of it is. Not before the whole map is drawn, and not in a frame that the pause shows. pan_plan has said how far.
;
; The map's rows of tiles stand side by side in UI_TEXT. A move pushes every row of points one place on, puts the room's next column at its
; end and sends all rows of tiles in the same frame. They are drawn into UI_TEXT anew (`fresh`) after the map has opened, and whenever
; somebody else may have written there: the pause has its words in UI_TEXT, and so each frame since the last call must have been the map's own.
; In:      map_move.
; Changes: A, X, Y, the scratch, map_from, map_at, map_dot_x, map_dot_y, map_fresh, map_arrows, map_buffer. Queues.
pan:
	jsr pan_can
	bcs @no
	lda pause_state
	bne @no
	lda map_fresh
	cmp map_h
	bcs :+
	jmp fresh
:
	lda map_arrows
	bmi :+
	jsr arrow_tiles
	bcs @no
:
	lda map_move
	beq @stands
	ldx #1
	cmp #$8000
	bcc :+
	ldx #$FFFF
	eor #$FFFF
	inc
:
	stx <u_g
	tay
	ROOM_OR 0, PAN_ROOM, @full
	; point by point, each through all rows of the map
@point:
	phy
	jsr shift
	ply
	dey
	bne @point
	jsr send_rows
@stands:
	jmp arrows
@full:	; the packet has no room for the rows any more: the map stays, and Quote's point with it from the next frame on
	jsr dot_place
	bra @stands
@no:
	rts

; pan_can: Out: carry clear = this room's map can move, and all of it is drawn. Changes A.
pan_can:
	lda map_state
	cmp #OPEN
	bne @no
	lda room_w
	cmp #MAP_MAX + 1
	bcc @no
	lda map_h
	cmp #PAN_ROWS + 1
	bcs @no
	lda map_rows
	cmp map_h
	bcc @no
	clc
	rts
@no:
	sec
	rts

; pan_plan: how far the map moves in this frame, map_move, and Quote's point at its new place. Before the frame's sprites are drawn, so that
; the point and the map's tiles move in the same picture.
; Out:     map_move, below 0 to the left; 0 also when the packet has no room for a move.
; Changes: A, X, map_frame, map_fresh (0 when another picture was there meanwhile), map_dot_x, map_dot_y.
pan_plan:
	lda #0
	sta map_move
	jsr pan_can
	bcs @no
	lda sh_frames			; was the last frame the map's?
	tax
	dec
	cmp map_frame
	beq :+
	lda #0
	sta map_fresh
:
	txa
	sta map_frame
	lda pause_state
	beq :+
	lda #0
	sta map_fresh
@no:
	rts
:
	lda map_fresh
	cmp map_h
	bcc @no
	lda map_arrows
	bpl @no
	ROOM_OR 0, PAN_ROOM, @no
	lda <pad_held
	and #PAD_LEFT | PAD_RIGHT
	cmp #PAD_RIGHT
	beq @right
	cmp #PAD_LEFT
	bne @no
	lda map_from			; so far is the room's left end
	beq @no
	cmp #PAN_SPEED
	bcc :+
	lda #PAN_SPEED
:
	eor #$FFFF
	inc
	bra @move
@right:
	lda room_w
	sec
	sbc #MAP_MAX
	sec
	sbc map_from			; ... and so far its right one
	beq @no
	cmp #PAN_SPEED
	bcc @move
	lda #PAN_SPEED
@move:
	sta map_move
	lda map_from
	pha
	clc
	adc map_move
	sta map_from
	jsr dot_place
	pla
	sta map_from
	rts

; fresh: the next rows of the map once more, each row of tiles in its own part of UI_TEXT. Nothing is sent: the screen has them already.
; Changes: A, X, Y, u_a to u_f, u_ptr, map_fresh, map_buffer, map_at.
fresh:
	ldy #FRESH_ROWS
@row:
	lda map_fresh
	cmp map_h
	bcs @done
	phy
	and #7
	bne @line
	lda map_fresh			; a new row of tiles: its part, empty
	lsr
	lsr
	lsr
	stz $2250			; the arithmetic unit multiplies
	sta $2251
	lda #PAN_BYTES
	sta $2253
	nop
	lda #UI_TEXT
	clc
	adc $2306
	sta map_buffer
	tax
	ldy #PAN_BYTES / 2
	lda #0
:
	sta f:BWRAM,x
	inx
	inx
	dey
	bne :-
@line:
	lda map_rows
	pha
	lda map_fresh
	sta map_rows
	jsr row_start
	sta map_at
	jsr line
	pla
	sta map_rows
	MORE map_fresh
	ply
	dey
	bne @row
@done:
	rts

; shift: the map moves by one point. In: u_g = 1: the room's next column comes in at the right, $FFFF: at the left. Changes A, X, Y, u_a, u_h to
; u_k, u_ptr, map_from.
shift:
	lda map_from
	clc
	adc <u_g
	sta map_from
	ldx <u_g
	bmi :+
	clc
	adc #MAP_MAX - 1
:
	sta <u_h			; the column that comes in ...
	sta <u_j			; ... and its block in MAP_BLOCKS, row by row
	lda #0
	sta <u_i			; the row
	lda #UI_TEXT
	sta <u_k			; its word in the first tile
@row:
	ldx <u_j
	jsr kind
	tay
	lda <u_i			; the dot shows through a hole
	cmp host_quote_y
	bne :+
	lda <u_h
	cmp host_quote_x
	bne :+
	ldy #0
:
	sty <u_a
	; the two bits of the new point go into the two planes, and push all points of the row one place on
	ldx <u_k
	phb
	sep #$20
	.a8
	lda #^BWRAM
	pha
	plb
	lsr <u_a
	jsr @plane
	inx
	lsr <u_a
	jsr @plane
	rep #$20
	.a16
	plb
	lda <u_j
	clc
	adc room_w
	sta <u_j
	lda <u_k
	inc
	inc
	sta <u_k
	lda <u_i
	inc
	sta <u_i
	cmp map_h
	bcs @done
	and #7
	bne @row
	lda <u_k			; the next row of tiles
	clc
	adc #PAN_BYTES - 16
	sta <u_k
	jmp @row
@done:
	rts
@plane:	; One bit plane of a row of points, through all its tiles. In: carry = the point that comes in, X = its byte in the first tile; A8, DB = BW-RAM
	bit <u_g + 1			; keeps the carry
	bmi @left
	.repeat MAP_MAX / 8, i
	rol a:16 * (MAP_MAX / 8 - 1 - i),x
	.endrepeat
	rts
@left:
	.repeat MAP_MAX / 8, i
	ror a:16 * i,x
	.endrepeat
	rts

; dot_place: where the player stands in the part that shows: map_dot_x, map_dot_y ($7FFF = not in it). In: map_from. Changes A. Keeps X, Y.
dot_place:
	lda #$7FFF
	sta map_dot_y
	lda host_quote_x
	sec
	sbc map_from
	sta map_dot_x
	cmp map_w
	bcs :+
	lda host_quote_y
	cmp map_h
	bcs :+
	sta map_dot_y
:
	rts

; send_rows: all rows of tiles of a wide map, from their parts of UI_TEXT. The caller has seen that there is room (PAN_ROOM).
; Changes: A, X, u_a, u_i, u_k. Queues.
send_rows:
	lda #0
	sta <u_i			; row of the map
	lda #UI_TEXT
	sta <u_k
@row:
	lda <u_i
	jsr first_tile
	asl
	asl
	asl
	adc #VRAM_BG3_CHR
	sta <up_dest
	lda <u_k
	sta <up_src
	lda #^BWRAM
	sta <up_bank
	lda #PAN_BYTES
	sta <up_size
	lda #UP_VRAM
	jsl fupload
	lda <u_k
	clc
	adc #PAN_BYTES
	sta <u_k
	lda <u_i
	clc
	adc #8
	sta <u_i
	cmp map_h
	bcc @row
	rts

; The arrows: white on a black field of 8 x ARROW_ROWS points, in the name's palette, outside the rectangle at the middle of its height. The field
; lies in two rows of tiles, so each arrow has two tiles. Words for both bit planes of a line: black where the first one is set.
arrow_lines:
	.word $FFFF, $FFFB, $FFF3, $FFE3, $FFC3, $FFE3, $FFF3, $FFFB, $FFFF	; left
	.word $FFFF, $FFDF, $FFCF, $FFC7, $FFC3, $FFC7, $FFCF, $FFDF, $FFFF	; right
.assert (* - arrow_lines) = 4 * ARROW_ROWS, error, "the arrows' lines"

; arrow_top: Out: A, u_h = the first line of the arrows' field in the map. Keeps X, Y.
arrow_top:
	lda map_h
	sec
	sbc #ARROW_ROWS
	bcs :+
	lda #0
:
	lsr
	sta <u_h
	rts

; arrow_tiles: make the arrows' four tiles and send them.
; Out:     carry set = not in this frame. Carry clear: map_arrows = ARROWS_SENT.
; Changes: A, X, Y, u_e, u_f, u_h, u_k. Queues.
arrow_tiles:
	ROOM_OR 1, 64, @full
	lda #64
	jsl farena_take
	bcs @full
	stx <u_k
	ldy #32
	lda #0
:
	sta f:BWRAM,x
	inx
	inx
	dey
	bne :-
	lda #.loword(arrow_lines)
	sta <u_e
	lda #^arrow_lines
	sta <u_f
	jsr arrow_top
	and #7
	asl
	adc <u_k
	tax				; the first line's word in the left arrow's tiles
	ldy #0
	; both arrows at once: the right one's lines stand behind the left one's
@line:
	lda [<u_e],y
	sta f:BWRAM,x
	phy
	tya
	clc
	adc #2 * ARROW_ROWS
	tay
	lda [<u_e],y
	sta f:BWRAM + 32,x
	ply
	inx
	inx
	iny
	iny
	cpy #2 * ARROW_ROWS
	bne @line
	lda <u_k
	sta <up_src
	lda #^BWRAM
	sta <up_bank
	lda #VRAM_BG3_CHR + TILE_ARROWS * 8
	sta <up_dest
	lda #64
	sta <up_size
	lda #UP_VRAM
	jsl fupload
	lda #ARROWS_SENT
	sta map_arrows
	clc
	rts
@full:
	sec
	rts

; arrows: an arrow at each side where more of the room is. Their cells are the first and the last one of the map's rows, which are empty.
; Changes: A, X, Y, u_a, u_h, map_arrows.
arrows:
	ldy #ARROWS_SENT
	lda map_from
	beq :+
	iny
:
	clc
	adc #MAP_MAX
	cmp room_w
	bcs :+
	iny
	iny
:
	tya
	cmp map_arrows
	beq @done
	sta map_arrows
	jsr arrow_top
	lsr
	lsr
	lsr
	clc
	adc #ROW_FIRST
	jsr map_touch
	inc
	jsr map_touch
	dec
	xba				; * 64
	lsr
	lsr
	adc #UI_MAP
	tax
	lda #TILE_ARROWS | 6 << 10 | FRONT
	jsr @row
	txa
	clc
	adc #UI_MAP_ROW
	tax
	lda #(TILE_ARROWS + 1) | 6 << 10 | FRONT
@row:	; In: A = the left arrow's cell, X = the row in UI_MAP
	sta <u_a
	lda map_arrows
	lsr
	lda #NOTHING
	bcc :+
	lda <u_a
:
	sta f:BWRAM,x
	lda map_arrows
	and #2
	beq :+
	lda <u_a
	inc
	inc
	bra @right
:
	lda #NOTHING
@right:
	sta f:BWRAM + 31 * 2,x
@done:
	rts

; ---------------------------------------------------------------- lines of the screen

; map_regions: the screen's lines while the map is open (called by regions, ui.s, for its table): the display's, then the rectangle or the map.
; Changes: A, X, Y, u_a to u_i, region_y, region_next, region_stop.
map_regions:
	lda map_y
	cmp #HUD_BOTTOM
	bcs :+
	jsr beside_regions
	bra @rectangle
:
	jsr status_regions		; the weapons stand still in the middle of their way
@rectangle:
	lda map_state
	cmp #OPEN
	beq @open
	lda map_n
	bmi @none
	lda map_left
	cmp minimap_right
	beq @none
	lda map_top
	cmp region_y
	bcs :+
	lda region_y			; beside the display: its lines are done
:
	pha
	jsr region_screen		; (changes u_f)
	lda #8				; the black row begins at point 8 of the map
	sec
	sbc map_left
	sta <u_f
	pla
	eor #$FFFF
	sec
	adc minimap_bottom
	jmp black
@none:
	rts
@open:	; The black row has the edge at both sides, so it begins one point to the left of the map's own rows
	lda map_y
	cmp #HUD_BOTTOM
	bcc :+
	dec
	jsr region_screen		; (changes u_f)
:
	lda #9
	sec
	sbc map_x
	sta <u_f
	lda map_y
	cmp #HUD_BOTTOM
	bcc :+				; beside the display: its lines are done
	lda #1
	jsr black
:
	dec <u_f
	lda region_y
	sec
	sbc map_y
	sta <u_e			; the first row of the map that is still to come
	lda map_rows
	cmp #ROWS_FIRST * 8
	bcc :+
	lda #ROWS_FIRST * 8
:
	sec
	sbc <u_e
	bcs :+
	lda #0
:
	pha
	lda <u_e
	clc
	adc #ROW_FIRST * 8
	tay
	pla
	ldx <u_f
	jsr region
	lda map_rows
	sec
	sbc #ROWS_FIRST * 8
	bcc :+
	ldx <u_f
	ldy #ROW_MORE * 8
	jsr region
:
	inc <u_f
	lda map_dot_y
	cmp map_h
	bcs @all
	cmp map_rows
	bcc @all
	sec				; beside the display the dot waits for its row of the map
	adc map_y
	sbc region_y			; carry is clear: the lines before the dot's
	bcc @all
	jsr black
	lda #1
	ldx <u_f
	ldy #ROW_HOLE * 8
	jsr region
@all:	; and the lower edge
	lda map_y
	sec
	adc map_h
	sec
	sbc region_y
; black: lines of the black row. In: A = how many (0 = none), u_f = place sideways. Changes A, X, Y, u_a, u_b, u_e, region_y, region_next.
black:
	sta <u_e
@part:
	lda <u_e
	beq @done
	sec
	sbc #8
	bcs :+
	lda #0
:
	tay
	eor #$FFFF
	sec
	adc <u_e			; these lines: 8, or the last ones
	sty <u_e
	ldx <u_f
	ldy #ROW_BLACK * 8
	jsr region
	bra @part
@done:
	rts

; ---------------------------------------------------------------- sprites

; A line shows 32 sprites and 34 tiles of 8 points, and when there are more, those that come first are lost. A map of the full width takes 32 or
; 33 tiles. Then the room's sprites come first: so they are lost in the map's lines, which is where the map hides them. An
; empty sprite in each row takes the tiles that are left. This is the picture chip's own rule, so the line manager must keep all. A smaller map
; leaves room, and its sprites come first as they should.
;
; The lowest row of sprites reaches below the map, and there the room's sprites must be seen. In the wide rooms at most 7 lines are left for it: they get
; sprites of 8 points, which end with the lower edge (stage 6). In stage 10 the last LOW_FULL rows have no point of the darkest colour: only the two edges.
; These come before the room's: 31 of the 32 sprites of a line, and they lie in front.
LOW_FULL	= 2
; map_sprites: once per frame, from menu_picture, before map_draw: the dot, the darkest colour and the edges, the room's sprites, in the order that
; the text above gives.
; Changes: A, X, Y, u_a to u_f, the list of sprites; in a wide room also what pan_plan changes.
map_sprites:
	lda map_state
	cmp #OPEN
	bne @room
	lda map_w
	cmp #MAP_MAX
	bcs @wide
	jsr dot
	jsr back
@room:
	jmp frozen_draw
@wide:
	jsr pan_plan
	jsr low_rows
	beq :+
	jsr dot_low
	jsr low
:
	jsr frozen_all
	lda map_y
	tay
:
	lda #CELL_EMPTY
	jsr back_tile
	ldx #MIDDLE_X
	jsl fsprite16
	tya
	clc
	adc #16
	tay
	sbc map_y			; carry is clear: one more
	cmp map_h
	bcc :-
	jsr low_rows
	beq :+
	jsr dot_low
	bcs :++				; it was there before
:
	jsr dot
:
	jmp back

; low_rows: Out: A = lines of the map that have the small sprites, 0 = none (then the zero flag is set). Keeps X, Y.
low_rows:
	lda map_w
	cmp #MAP_MAX
	bcc @none
	lda map_h
	and #$000F
	cmp #9
	bcs @none
	cmp #0
	rts
@none:
	lda #0
	rts

; dot_low: is the dot in these lines? Then it is drawn now, in front of the small sprites.
; Out:     carry set = yes, and it is drawn.
; Changes: A, u_a; when it is drawn also X, Y.
dot_low:
	lda map_h
	and #$FFF0
	sta <u_a
	lda map_dot_y
	cmp map_h
	bcs @no
	cmp <u_a
	bcc @no
	jsr dot
	sec
	rts
@no:
	clc
	rts

; low: the small sprites of these lines: the two edges, and between them the darkest colour, unless these rows have no point of it.
; In:      A = lines (low_rows).
; Changes: A, X, Y, u_a, u_b, u_c, u_e.
low:
	pha
	lda map_h
	and #$FFF0
	clc
	adc map_y
	tay
	lda #CELL_LOW
	jsr back_tile
	sta <u_b
	lda map_x
	dec
	tax
	lda <u_b
	jsl fsprite8
	lda map_x
	clc
	adc map_w
	sec
	sbc #7
	sta <u_c
	tax
	lda <u_b
	ora #SPR_HFLIP
	jsl fsprite8
	pla
	cmp #LOW_FULL
	beq @done
	inc <u_b
	lda map_x
	clc
	adc #7
@column:
	sta <u_e
	tax
	lda <u_b
	jsl fsprite8
	lda <u_e
	clc
	adc #8
	cmp <u_c
	bcc @column
@done:
	rts

; dot: the player's place: white in every second group of eight steps, otherwise the point of the map that its hole hides.
; Changes: A, X, Y, u_a.
dot:
	lda map_dot_y
	cmp map_h
	bcs @none
	ldy #2				; tiles with one point: 0 black, 1 darkest, 2 white, then the three colours of the map
	lda map_count
	and #8
	bne @draw
	ldy #0
	lda map_dot_y
	cmp map_target
	bcs @draw
	lda map_dot_kind
	beq @none
	inc
	inc
	tay
@draw:
	tya
	cmp #4
	bcc :+
	adc #16 - 4 - 1			; the last two are in the lower row of tiles; carry is set
:
	clc
	adc #CELL_POINTS
	jsr back_tile
	pha
	lda map_y
	clc
	adc map_dot_y
	tay
	lda map_x
	clc
	adc map_dot_x
	tax
	pla
	jsl fsprite8
@none:
	rts

; back_tile: In: A = tile in the borrowed block. Out: A = the sprite's word: tile, borrowed palette, in front of all layers. Changes u_a.
back_tile:
	clc
	adc block_tiles
	sta <u_a
	lda borrowed_palettes
	xba
	asl
	ora #3 << 12
	ora <u_a
	rts

; back: the darkest colour and the edges at the sides, in rows that do not overlap. The right end of a row comes first: it lies over the one
; before it.
; Changes: A, X, Y, u_a, u_b, u_c, u_e, u_f.
back:
	lda map_y
	tay
	clc
	adc map_h
	sta <u_f			; the line after the map
@down:
	tya
	clc
	adc #16
	cmp <u_f
	beq :+
	bcs @low
:
	lda #0
	jsr @row
	tya
	clc
	adc #16
	tay
	bra @down
@low:	; the last lines
	sbc <u_f
	cmp #16
	beq @done
	jsr low_rows
	bne @done
	lda #CELL_LOW
@row:	; In: Y = line, A = tile of the left cell
	jsr back_tile
	sta <u_b
	lda map_x
	clc
	adc map_w
	sec
	sbc #15
	sta <u_c			; the last one
	tax
	lda <u_b
	ora #SPR_HFLIP
	jsl fsprite16
	lda map_x
	dec
	tax
	lda <u_b
@column:
	stx <u_e
	jsl fsprite16
	lda <u_e
	clc
	adc #16
	tax
	lda <u_b
	inc
	inc
	cpx <u_c
	bcc @column
@done:
	rts
