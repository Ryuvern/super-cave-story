; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The Core's water (rooms 46 and 47) while the screen fades. Water and fade are both layer 3, and a line of a layer has one place: the fade's cells
; stand on the screen, the water moves with the room. So in a fade the water is made of the screen's cells, too. Its picture is a few points in 32x32:
;   - the two rows with its surface have 64 tiles of their own, new in each step: the diamonds of their cells, and the points between them;
;   - below, a cell that is open has one of 16 tiles with the water's sparse points. In a cell that is still opening they are missing.
; The tiles are the text's: with an open box there is no surface. Palette 4 has two colours of the water then, and the fade's instead of the third, which
; two points of the surface have. Both change in the same packet as the map.
; Further down: the water in the empty cells of the display's rows, when no fade runs (beside_water).
; The rule for all routines (registers, D, DB, "Changes") stands at the head of ui.inc.
.include "ui.inc"
.include "snes.inc"
.include "fade_water.inc"
.import back_water : abs
.import water_here : far, up_left
.export water_dark, water_place		; fade.s: a fade begins

WATER_PALETTE	= 4
WATER_ENTRY	= WATER_PALETTE << 10 | FRONT
THIRD		= WATER_PALETTE * 4 + 3	; the colour that the fade borrows
TILE_CREST	= TILE_TEXT
TILE_BODY	= TILE_CREST + 2 * 32
CREST_BYTES	= 2 * 32 * 16
BODY_BYTES	= 4 * 4 * 16
SCREEN_MAP	= SCREEN_MAP_ROWS * UI_MAP_ROW
NOWHERE		= $7FFF
.assert TILE_BODY + 16 <= 512, error, "the water's tiles"

.segment "BWREST1" : far
water_row:	.res 2			; the surface's first row on the screen, may be negative; NOWHERE: this step shows no water
water_place:	.res 2			; for this place of the water its 16 tiles are in video memory
water_dark:	.res 2			; not 0: palette 4 has the fade's colour

.segment UI_CODE
.a16
.i16

; water_tiles: the tiles of this step, before the fade's cells are drawn. In all other rooms 30 cycles. Out: carry set = no room for them and the map
; in this packet: the step can wait. Changes A, X, Y, all of u_... but u_ptr.
; Out also: water_row, for water_cells; water_place and water_dark as what has been sent.
water_tiles:
	lda #NOWHERE
	sta water_row
	lda water_here
	cmp #HERE_WATER			; not the room's picture behind a boss
	beq :+
@none:
	clc
	rts
:
	lda fade_state
	cmp #FADE_MOVING
	bne @none
	lda box_on
	bne @none
	lda fade_in_out			; the last step of a fade out covers all, in its own colours: the next room brings others for palette 4
	bne :+
	lda fade_count
	cmp #FADE_STEPS - 1
	bcs @none
:
	lda back_water
	sec
	sbc cam_y
	sta <u_g			; the surface's line on the screen
	bmi :+
	cmp #SCREEN_H - CREST_FIRST
	bcs @none
:
	lda #CREST_BYTES + SCREEN_MAP + 2 * JOB_COST
	ldx name_left
	beq :+
	jsr name_room
:
	sta <u_f
	lda <up_left
	sec
	sbc <u_f
	bcc @full
	sta <u_f			; what is left for the rest
	lda #CREST_BYTES
	jsl farena_take
	bcs @full
	stx <u_k
	lda fade_count			; since the last fade the text may have been here, and the loader with the water's colours
	cmp #2
	bcs :+
	lda #NOWHERE
	sta water_place
	lda #0
	sta water_dark
:
	jsr dark_send
	bcs @full
	lda cam_x
	and #31
	sta <u_j
	lda <u_f
	cmp #BODY_BYTES + JOB_COST
	bcc :+
	jsr body_tiles			; without room for them they stay a line behind the surface
:
	jsr crest_tiles
	lda <u_k
	sta <up_src
	lda #^BWRAM
	sta <up_bank
	lda #VRAM_BG3_CHR + TILE_CREST * 8
	sta <up_dest
	lda #CREST_BYTES
	sta <up_size
	lda #UP_VRAM
	jsl fupload
	bcs @full
	lda <u_h
	sta water_row
	rts
@full:
	sec
	rts

; name_room: the stage name, which has the fade behind its letters, is sent anew in this step, too. In, out: A = bytes that are wanted. Changes X.
name_room:
	pha
	lda #NAME_COLS / 2
	sec
	sbc name_from
	asl
	xba				; two columns: 64 bytes
	lsr
	lsr
	lsr
	clc
	adc 1,s
	plx
	adc #JOB_COST
	rts

; water_dark_again: the water's colours have been sent once more: in the middle of a fade the third is the fade's again. Changes A, X.
water_dark_again:
	lda water_dark
	bne dark_now
	rts
; dark_send: palette 4 gets the fade's colour, in the first step. Out: carry set = no room. Changes A, X.
dark_send:
	lda water_dark
	clc
	bne :+
dark_now:
	ldx #.loword(water_dark_blue)
	jsr third_send
	bcs :+
	lda #1
	sta water_dark
:
	rts
; water_light_back: ... and the water's own again. Called far (behind.s). Out: carry set = no room. Changes A, X.
water_light_back:
	lda water_dark
	bne :+
	clc
	rtl
:
	ldx #.loword(water_third)
	jsr third_send
	bcs :+
	lda #0
	sta water_dark
:
	rtl

; third_send: the colour THIRD. In: X = its place in the bank of water_third. Out: carry set = no room. Changes A, X.
third_send:
	stx <up_src
	lda #^water_third
	sta <up_bank
	lda #THIRD
	sta <up_dest
	lda #2
	sta <up_size
	lda #UP_CGRAM
	jsl fupload
	rts

; body_tiles: the 16 tiles of the water without its surface, when it stands at another place than before. In: u_g, u_j. Changes A, X, Y, u_a to u_e.
body_tiles:
	lda <u_j
	xba
	sta <u_a
	lda <u_g
	and #31
	ora <u_a
	cmp water_place
	bne :+
	rts
@full:
	pla
	rts
:
	pha
	lda #BODY_BYTES
	jsl farena_take
	bcs @full
	stx <up_src
	ldy #BODY_BYTES / 16
	lda #0
@clear:
	.repeat 8, n
	sta f:BWRAM + 2 * n,x
	.endrepeat
	pha
	txa
	clc
	adc #16
	tax
	pla
	dey
	bne @clear
	phb
	phk
	plb
	; the points, each in its tile
	ldy #BODY_DOTS * 2 - 2
@dot:
	lda a:body_dots,y
	sta <u_a
	xba
	and #$00FF
	clc
	adc <u_g
	and #31
	jsr dot_place
	lda <u_c
	and #24				; row of tiles: 64 bytes
	asl
	asl
	asl
	adc <u_e
	adc <up_src
	tax
	lda <u_b
	ora f:BWRAM,x
	sta f:BWRAM,x
	dey
	dey
	bpl @dot
	plb
	lda #^BWRAM
	sta <up_bank
	lda #VRAM_BG3_CHR + TILE_BODY * 8
	sta <up_dest
	lda #BODY_BYTES
	sta <up_size
	lda #UP_VRAM
	jsl fupload
	pla
	bcs :+
	sta water_place
:
	rts

; dot_place: In: A = line 0 to 31, u_a = the point: bits 0 to 4 its column in the picture, bit 5 = colour 2 instead of 1; u_j = the water's place on the
; screen. DB = the bank of our tables. Out: u_c = the line, u_e = offset of its word in a row of four tiles, u_b = its bit. Changes A, X, u_d.
dot_place:
	sta <u_c
	and #7
	asl
	sta <u_e
	lda <u_a
	sec
	sbc <u_j
	and #31
	sta <u_d
	and #24				; column of tiles: 16 bytes
	asl
	ora <u_e
	sta <u_e
	lda <u_d
	and #7
	sta <u_d
	lda <u_a
	and #32
	lsr
	lsr
	ora <u_d
	asl
	tax
	lda a:dot_bits,x
	sta <u_b
	rts
dot_bits:
	.repeat 8, n
	.word $0080 >> n
	.endrepeat
	.repeat 8, n
	.word ($0080 >> n) << 8
	.endrepeat

; crest_tiles: two rows of tiles, the first one with the first line of the surface that has a point. In: u_g, u_j, u_k = the place for them. Out: u_h = its
; row on the screen. Changes A, X, Y, u_a to u_f, u_i.
crest_tiles:
	lda <u_g
	clc
	adc #CREST_FIRST
	.repeat 3
	cmp #$8000
	ror
	.endrepeat
	sta <u_h
	asl
	asl
	asl
	eor #$FFFF
	sec
	adc <u_g
	sta <u_i			; the surface's line in the two rows: -CREST_FIRST to 7 - CREST_FIRST
	ldx <u_k
	lda <u_h
	jsr crest_masks
	lda <u_k
	clc
	adc #CREST_BYTES / 2
	tax
	lda <u_h
	inc
	jsr crest_masks

	phb
	phk
	plb
	ldy #CREST_DOTS * 2 - 2
@dot:
	lda a:crest_dots,y
	sta <u_a
	xba
	and #$00FF
	clc
	adc <u_i
	cmp #16
	bcs @next			; in the row below
	jsr dot_place
	lda <u_c
	and #8				; row of tiles: 512 bytes
	xba
	lsr
	lsr
	ora <u_e
	adc <u_k			; (carry is clear)
	tax
	.repeat 8, n			; at every 32nd point of the screen
	lda f:BWRAM + 64 * n,x
	ora <u_b
	sta f:BWRAM + 64 * n,x
	.endrepeat
@next:
	dey
	dey
	bpl @dot
	plb
	rts

; crest_masks: a row of 32 tiles with the fade's diamonds in colour 3, two tiles for each of its cells. In: A = row of the screen, X = place.
; Changes A, X, Y, u_a, u_c, u_d, u_e, u_f.
crest_masks:
	cmp #SCREEN_MAP_ROWS
	bcc :+
	rts				; not on the screen: nobody shows these tiles
:
	stz <u_d
	lsr
	bcc :+
	ldy #32				; the lower half of the cells
	sty <u_d
:
	jsr fade_row
	stx <u_f
	ldx fade_shape
	lda #16
	sta <u_a
	phb
	phk
	plb
@cell:	; the fade's picture in this cell, kept between 0 and 15: 64 bytes, half of them in this row
	lda f:fade_columns,x
	inx
	inx
	stx <u_e
	clc
	adc <u_c
	bpl :+
	lda #0
:
	cmp #16
	bcc :+
	lda #15
:
	xba				; * 64
	lsr
	lsr
	ora <u_d
	tay
	ldx <u_f
	.repeat 16, n
	lda a:water_masks + 2 * n,y
	sta f:BWRAM + 2 * n,x
	.endrepeat
	txa
	clc
	adc #32
	sta <u_f
	ldx <u_e
	dec <u_a
	beq :+
	jmp @cell
:
	plb
	rts

; water_cells: the map's entries for them, when the fade's cells are drawn: the two rows with the surface, and below them the cells that are open. The
; end of fade_draw. In: water_row, NOWHERE = nothing is done. Changes A, X, Y, u_a, u_c, u_d, u_h.
water_cells:
	lda water_row
	cmp #NOWHERE
	bne :+
	rts
:
	sta <u_h
	ldy #TILE_CREST | WATER_ENTRY
	jsr @crest
	ldy #(TILE_CREST + 32) | WATER_ENTRY
	inc <u_h
	jsr @crest
	lda water_place
	cmp #NOWHERE
	beq @done			; they have not been sent yet
	inc <u_h
	bpl @below
	stz <u_h
@below:	; the rows below the surface
	lda <u_h
	cmp #SCREEN_MAP_ROWS
	bcs @done
	xba				; * 64
	lsr
	lsr
	adc #UI_MAP
	tay
	lda <u_h
	and #3				; four tiles
	asl
	asl
	ora #TILE_BODY | WATER_ENTRY
	sta <u_d
	lda <u_h
	lsr
	jsr fade_row
	ldx fade_shape
	lda #16
	sta <u_a
	phb
	pea ^BWRAM << 8 | ^BWRAM
	plb
	plb
@cell:
	lda f:fade_columns,x
	clc
	adc <u_c
	beq :+
	bpl @closed
:
	lda <u_d
	sta a:0,y
	inc
	sta a:2,y
@closed:
	lda <u_d
	eor #2
	sta <u_d
	tya
	clc
	adc #4
	tay
	inx
	inx
	dec <u_a
	bne @cell
	plb
	inc <u_h
	jmp @below
@done:
	rts
@crest:	; Y = entry of the first of its 32 tiles
	lda <u_h
	cmp #SCREEN_MAP_ROWS
	bcs @done
	xba
	lsr
	lsr
	adc #UI_MAP
	tax
	tya
	ldy #32
:
	sta f:BWRAM,x
	inc
	inx
	inx
	dey
	bne :-
	rts
.assert (TILE_BODY & 15) = 0, error, "the tile's number is made with or"

; ---------------------------------------------------------------- the water between the display's cells
; Where the status display, AIR and the boss's bar stand, layer 3 shows the screen's own rows and not the water's (region_screen). The empty cells of these rows
; get the water, too: 16 tiles with its scattered points and 12 with the surface, three rows of cells high. The cells do not move with the room, so the
; tiles do: their pictures are cut out of the water's at the place where it stands now. The converter has them for each of eight places sideways, as columns of
; lines one below the other, and so any line can be the first. What stands in a cell with something of ours has no water: a cell has one palette.
; The tiles are the name's. While a name stands, and in a fade, these cells are empty.
TILE_CELLS	= TILE_NAME		; 4 columns of 4 with the points, then 4 columns of 3 with the surface
CELLS_TILES	= 16 + 12
CELLS_BYTES	= CELLS_TILES * 16
CELLS_ENTRY	= WATER_ENTRY | TILE_CELLS
SURFACE_ENTRY	= CELLS_ENTRY + 16
CELLS_ROOM	= CELLS_BYTES + 8 * UI_MAP_ROW + 5 * JOB_COST	; and for the rows of the map that change
ICON_ROWS	= 2			; the weapon's picture in the display
ICON_COLUMN	= 2
OTHERS_COLUMN	= WEAPONS_X / 8		; ... and those of the others, two columns each
.import water_strips, surface_strips
.global rows_own
.import rows_ours : far, water_shown : far, over_line : far
.import status_shown, name_visible
.export beside_water, beside_water_off, cells_place

.segment "UIRAM"
cells_place:	.res 2			; 0 = there is no water in such cells. Else what they show: bit 15, the room's column (bits 9 to 13), the surface's line + CELLS_ABOVE (bits 0 to 8)
CELLS_ON	= $8000
ITEM_HOLES	= 5			; item_rows, src/ui/convert/convert.py
CELLS_ABOVE	= 64			; a surface so far above the screen is not seen: only the pattern's 32 lines count then

.segment UI_CODE
; beside_water: once per frame behind water_rows, when the display and everything else is drawn. In all other rooms and in a fade: beside_water_off.
; Without room in the packet all stays as it was, for this picture. Changes A, X, Y, all of u_... but u_ptr.
beside_water:
	lda water_shown
	cmp #HERE_WATER
	bne @off
	lda name_left
	ora name_visible
	beq :+
@off:	jmp beside_water_off
:
	lda back_water
	sec
	sbc cam_y
	bpl :+
	cmp #.loword(-CELLS_ABOVE)
	bcs :+
	and #31
	ora #.loword(-CELLS_ABOVE)
:
	sta <u_g			; the surface's line on the screen
	clc
	adc #CELLS_ABOVE
	sta <u_h
	lda cam_x
	and #31
	xba
	asl
	ora <u_h
	ora #CELLS_ON
	sta <u_h
	lda cells_place
	sta <u_k			; what the cells show so far
	cmp <u_h
	beq @rows			; the tiles are right
	lda #CELLS_ROOM
	cmp <up_left
	bcc :+
	rts				; no room: water and cells are where they were, for one picture
:
	lda #CELLS_BYTES
	jsl farena_take
	bcc :+
	rts
:
	jsr cells_tiles
	bcc @rows
	rts
@rows:	; Which rows need new cells? Those whose part of the water is another one than before, and those that somebody has drawn
	lda <u_g
	cmp #$8000
	ror
	cmp #$8000
	ror
	cmp #$8000
	ror
	sta <u_e			; the surface's first row
	stz <u_f
	lda <u_k			; the first time: all
	bne :+
	dec <u_f
:
	and #$01FF
	lsr
	lsr
	lsr
	sec
	sbc #CELLS_ABOVE / 8
	sta <u_k			; the surface's first row in the last picture
	ldy #0
@row:
	tyx
	lda rows_ours,x
	and #$00FF
	beq @next
	lda map_dirty,y
	and #$00FF
	ora <u_f
	bne @draw
	tya				; has its part changed?
	sec
	sbc <u_k
	jsr part
	pha
	tya
	sec
	sbc <u_e
	jsr part
	cmp 1,s
	beq @same_part
	pla
@draw:
	tya
	jsr cells_draw
	cpy #BOSS_ROW + 1
	bne @next
	jsl over_line			; the bar's red has one more row
	bcs @next
	jsr map_touch
	bra @next
@same_part:
	pla
@next:
	iny
	cpy #SCREEN_MAP_ROWS
	bne @row
	lda prompt_on			; a question or an item's picture has rows of its own
	ora picture_on
	bne @asks
	lda rows_own			; the bars' own rows go with those that they stand for
	beq @done
	ldy #ROW_LEVEL_RIM
	lda #ROW_LEVEL
	jsr cells_draw
	ldy #ROW_HEALTH_RIM
	lda #ROW_HEALTH
	jsr cells_draw
@done:
	rts
@asks:	; they stand two lines above the grid of tiles, and the water in them, too
	.assert (PROMPT_Y + 2) & 7 = 0, error
	ldy #ROW_PROMPT
:
	tya
	clc
	adc #.loword((PROMPT_Y + 2) / 8 - ROW_PROMPT)
	jsr cells_draw
	iny
	cpy #ROW_PROMPT + PROMPT_ROWS
	bne :-
	lda picture_on
	beq @done
	ldx #(ITEM_HOLES - 1) * 2	; the item is a sprite and shows through five cells of two rows
	lda #NOTHING
:
	sta f:BWRAM + UI_MAP + (ROW_PROMPT + 1) * UI_MAP_ROW + (ITEM_COL + 2) * 2,x
	sta f:BWRAM + UI_MAP + (ROW_PROMPT + 2) * UI_MAP_ROW + (ITEM_COL + 2) * 2,x
	dex
	dex
	bpl :-
	rts

; part: which part of the water stands in a row? In: A = row, less the surface's first. Out: A = 0 none, 1 to 3 the surface, 4 below it. Changes A.
part:
	inc
	bmi @none
	cmp #4
	bcc :+
	lda #4
:
	rts
@none:
	lda #0
	rts

; cells_draw: the row Y of the map, which stands in row A of the screen: its empty cells and those with water get what is due there. Keeps Y, u_e to u_g.
; In also: u_e = the surface's first row. Changes A, X, u_a to u_d.
cells_draw:
	sta <u_c
	sec
	sbc <u_e
	jsr part
	asl
	tax
	lda f:part_entries,x
	sta <u_a			; the cell in the first column, 0 = empty
	lda f:part_steps,x
	sta <u_b
	cpx #8
	bne :+
	lda <u_c			; below the surface the pattern's four rows stand still on the screen
	and #3
	adc <u_a			; carry is set: the comparison
	dec
	sta <u_a
:
	stz <u_d			; not 0: something has changed
	tya
	xba				; * 64
	lsr
	lsr
	tax
	phy
	ldy #0
@cell:
	lda f:BWRAM + UI_MAP,x
	and #$1FFF
	beq @ours
	bit #$03FF			; the tile 0 is empty in any palette
	beq @ours
	cmp #CELLS_ENTRY & $1FFF
	bcc @next
	cmp #(CELLS_ENTRY & $1FFF) + CELLS_TILES
	bcs @next
@ours:
	lda <u_a
	cmp f:BWRAM + UI_MAP,x
	beq @next
	sta f:BWRAM + UI_MAP,x
	inc <u_d
@next:
	inx
	inx
	lda <u_a
	clc
	adc <u_b
	iny
	cpy #4				; after four columns from the beginning
	bne @within_four
	ldy <u_b
	beq @wrapped
	sec
	sbc <u_b
	sbc <u_b
	sbc <u_b
	sbc <u_b
@wrapped:
	ldy #0
@within_four:
	sta <u_a
	txa
	and #UI_MAP_ROW - 1
	bne @cell
	ply
	lda <u_d
	beq @done
	lda status_shown		; the weapons' pictures are sprites and show through their cells: the display lies in front of the water
	beq @touch
	lda <u_c
	cmp #ROW_AMMO
	bcc @touch
	cmp #ROW_AMMO + ICON_ROWS
	bcs @touch
	lda #NOTHING
	sta f:BWRAM + UI_MAP - UI_MAP_ROW + ICON_COLUMN * 2,x	; X = the row behind
	sta f:BWRAM + UI_MAP - UI_MAP_ROW + ICON_COLUMN * 2 + 2,x
	lda hud_weapons
	dec
	beq @touch
	bmi @touch
	asl
	sta <u_a
@other:	; (digits stand here while they change)
	lda f:BWRAM + UI_MAP - UI_MAP_ROW + OTHERS_COLUMN * 2,x
	and #$1FFF
	sec
	sbc #CELLS_ENTRY & $1FFF
	cmp #CELLS_TILES
	bcs :+
	lda #NOTHING
	sta f:BWRAM + UI_MAP - UI_MAP_ROW + OTHERS_COLUMN * 2,x
:
	inx
	inx
	dec <u_a
	bne @other
@touch:
	tya
	jmp map_touch
@done:
	rts

.segment "RODATA"
part_entries:	.word NOTHING, SURFACE_ENTRY, SURFACE_ENTRY + 1, SURFACE_ENTRY + 2, CELLS_ENTRY
part_steps:	.word 0, 3, 3, 3, 4
.segment UI_CODE

; beside_water_off: the cells are empty again, before somebody else needs the tiles or the rows. In all other rooms 14 cycles.
; Changes A, X, Y, u_c, u_d.
beside_water_off:
	lda cells_place
	bne :+
	rts
:
	stz cells_place
	ldy #ROW_PROMPT + PROMPT_ROWS - 1	; the bars' own two are among them
	.assert ROW_LEVEL_RIM = ROW_PROMPT .and ROW_HEALTH_RIM = ROW_PROMPT + 1, error
:
	jsr @row
	dey
	cpy #ROW_PROMPT - 1
	bne :-
	ldy #SCREEN_MAP_ROWS - 1	; no other rows have them (beside_water)
:
	jsr @row
	dey
	bpl :-
	rts
@row:
	tya
	xba				; * 64
	lsr
	lsr
	tax
	stz <u_d			; not 0: something has changed
	lda #UI_MAP_ROW / 2
	sta <u_c
	sec
@cell:	; carry is set
	lda f:BWRAM + UI_MAP,x
	sbc #CELLS_ENTRY
	cmp #CELLS_TILES
	bcs :+
	lda #NOTHING
	sta f:BWRAM + UI_MAP,x
	inc <u_d
	sec
:
	inx
	inx
	dec <u_c
	bne @cell
	lda <u_d
	beq :+
	tya
	jmp map_touch
:
	rts

; cells_tiles: the 28 tiles for the place where the water stands now, cut out of the ready strips and sent. In: X = CELLS_BYTES in the arena, u_g = the
; surface's line on the screen, u_h = place. Out: carry set = no room, else cells_place = u_h. Changes A, X, Y, u_a, u_c, u_d, u_i, u_j.
cells_tiles:
	stx <up_src
	stx <u_a
	; the points: 4 columns of 4 tiles. A column has the pattern's 32 lines twice, 128 bytes
	lda <u_g			; the first line of row 0 is the pattern's line -u_g
	eor #$FFFF
	inc
	and #31
	asl
	sta <u_c
	lda #.loword(water_strips)
	ldx #128
	ldy #64
	jsr @columns
	lda <u_g			; the surface: a column has eight empty lines and then 24
	and #7
	eor #$FFFF
	sec
	adc #8
	asl
	sta <u_c
	lda #.loword(surface_strips)
	ldx #64
	ldy #48
	jsr @columns
	lda #^BWRAM
	sta <up_bank
	lda #VRAM_BG3_CHR + TILE_CELLS * 8
	sta <up_dest
	lda #CELLS_BYTES
	sta <up_size
	lda #UP_VRAM
	jsl fupload
	bcs :+
	lda <u_h
	sta cells_place
:
	rts
@columns:	; four columns. In: A = the strips, X = bytes of one, Y = bytes that are wanted, u_a = where to, u_c = offset of the first line
	stx <u_d
	dey
	sty <u_i
	clc
	adc <u_c
	sta <u_c
	lda cam_x			; the first column: point of the pattern, 0 to 31 -> eight places sideways with four columns each
	and #7
	asl
	asl
	sta <u_j			; * 4 + column
	lda cam_x
	and #$001F
	lsr
	lsr
	lsr
	ldy #4
@column:
	pha
	phy
	and #3
	clc
	adc <u_j
	stz $2250			; the arithmetic unit multiplies
	sta $2251
	lda <u_d
	sta $2253
	nop
	lda <u_c
	clc
	adc $2306
	tax
	ldy <u_a
	lda <u_i
	phb
	mvn #^water_strips, #^BWRAM
	plb
	sty <u_a
	ply
	pla
	inc
	dey
	bne @column
	rts
.assert ^water_strips = ^surface_strips, lderror, "one bank for both"
