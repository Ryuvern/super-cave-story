; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The pause over the list of items, the map or the teleporter: behind its window stands the room as in every other pause, and not what that screen has left of it.
; pause.s and menu.s call these routines far: they lie in the bank of tables and small pictures (MENU_BANK), and all but the
; inner ones end in RTL.
; The rule for all of them (registers, D, DB, "Changes") stands at the head of menu.inc.
;
; When layer 3 is saved, the screen closes as it always does (menu_close, from blank_draw in menu.s): menu_on is 0, and the display, a boss's bar, the Core's water and
; the picture behind a boss are the game's own frame's (ui.s). The room's sprites are those that the screen has noted (MENU_SPRITES), with the ones that it hides. Those
; whose cells or colours it has borrowed need a change of pictures: what the screen has there goes into work RAM, what the room had there comes back (KEEP_TILES), and on the way
; back to the screen it is the other way round.
.include "menu.inc"
.include "snes.inc"
.export over_opens, over_changes, over_saves, over_again, over_room, over_first, over_last, over_closes, over_stands, over_sprites, over_bars, bars_lines, over_line, bars_boss, boss_lines
.import pause_state : far, pause_screen : far, pause_first : far, pause_piece : far, pause_shown : far
.import borrowed : far, borrowed_colours : far, frozen_end : far, cells_lent : far, water_here : far
.import status_slide, lines_bars : abs, boss_frame_7, ui_tiles
.global rows_own, map_first

KEEP_OURS	= $7F6000		; work RAM: the open screen's own pictures, as KEEP_TILES has the room's
OURS_COLOURS	= $1800			; ... from here on 32 bytes for each palette, and behind them the weapons' icons
OURS_ICONS	= OURS_COLOURS + 3 * 32
.assert .loword(KEEP_TILES) = 0 .and .loword(KEEP_COLOURS) = OURS_COLOURS, error, "both places have one order"
KEEP_LAYER	= $7F2000		; pause.s's: tiles, map and colours of layer 3

; pause_cells: who has the borrowed cells
CELLS_SCREEN	= 0
CELLS_ROOM	= 1			; the room: all of its sprites can be seen
CELLS_GOES	= 2			; the screen's come back: from this picture on nobody of the room has them
CELLS_WHO	= 3
CELLS_TAKEN	= $8000			; at least one of the sprites needs them. Else they stay the screen's

.segment "BWREST2" : far
pause_cells:	.res 2
pause_cell:	.res 2			; number of the next one that is saved or sent
pause_bars:	.res 2			; what stands of the display while layer 3 comes back below it:
BARS_PLAIN	= 1			; the display in its rows
BARS_OWN	= $8000			; ... with the bars' own lines (lines_bars, ui.s)
BARS_BOSS	= 2			; a boss's bar
BARS_BOSS_OWN	= 6			; ... with its own line
BARS_ALL	= BARS_BOSS_OWN

.segment "CODE7"
.a16
.i16

; over_opens: a pause begins: nothing is saved yet, and the screen has the borrowed cells. Changes A.
over_opens:
	lda #0
	sta pause_cells
	sta pause_cell
	sta pause_bars
	rtl

; over_changes: until layer 3 is saved the screen below draws on: one that he has just left may close (then the pause stands over the game like every other), or the list come back behind
; the map. Out: carry set = it has, and the saving of layer 3 begins once more (pause_piece); over the game alone the pause goes on with its words
; (P_WORDS).
; Changes: A, X, pause_screen, pause_state, pause_piece, pause_cell.
over_changes:
	lda menu_on
	cmp pause_screen
	bne :+
	clc
	rtl
:
	sta pause_screen
	tax
	bne :+
	lda #P_WORDS
	sta pause_state
:
	lda pause_first
	sta pause_piece
	lda #0
	sta pause_cell
	sec
	rtl

; ---------------------------------------------------------------- borrowed cells
; Numbers of pause_cell: the blocks, the palettes, the one that a picture of several jars has (lend.s), and the weapons' icons with what stands behind them, which the list of items
; has on its own ground
CELL_COLOURS	= BLOCKS_MAX
CELL_BESIDE	= CELL_COLOURS + 2
CELL_OWN	= CELL_BESIDE + 1
.macro ICONS_JOB dest, bytes, from, colours
	.word dest, bytes, OURS_ICONS + (from), colours
.endmacro
ICONS_BYTES	= HUD_WEAPONS_MAX * 64
icons_jobs:	; where they stand, bytes, place in KEEP_OURS, not 0 = colours
	ICONS_JOB VRAM_OBJ_CHR + CELL_ICONS * 16, ICONS_BYTES, 0, 0
	ICONS_JOB VRAM_OBJ_CHR + (CELL_ICONS + 16) * 16, ICONS_BYTES, ICONS_BYTES, 0
	ICONS_JOB VRAM_OBJ_CHR + CELL_FILL * 16, 64, 2 * ICONS_BYTES, 0
	ICONS_JOB VRAM_OBJ_CHR + (CELL_FILL + 16) * 16, 64, 2 * ICONS_BYTES + 64, 0
	ICONS_JOB 128 + PAL_ICONS * 16, 32, 2 * ICONS_BYTES + 128, 1
CELL_END	= CELL_OWN + (* - icons_jobs) / 8
.assert .loword(KEEP_OURS) + OURS_ICONS + 2 * ICONS_BYTES + 160 <= $A800, error, "work RAM: the pause's pictures reach into the sound's"

; cells: go through them from pause_cell on. In: A = CELLS_SCREEN: save what the screen has there; CELLS_ROOM: the room's come; CELLS_GOES: the screen's come back.
; Out: carry clear = all, and pause_cell is 0 again; set = not all yet: again in the next frame. Changes A, X, Y, u_a to u_d, pause_cell.
cells:
	sta <u_d
	lda #^KEEP_OURS
	.assert ^KEEP_OURS = KEEP_BANK, error
	sta <up_bank
@next:
	lda pause_cell
	cmp #CELL_END
	bcc :+
	lda #0
	sta pause_cell
	clc
	rts
:
	tay
	cmp #CELL_OWN
	bcs @icons
	lda pause_cells
	bmi :+
@none:
	jmp @skip			; nobody of the room needs them
:
	stz <u_c
	tya
	cmp #CELL_COLOURS
	bcs @colours
	cmp borrowed
	bcs @none
	xba
	asl
	asl
	sta <u_a			; offset in both places
	sta <u_b
	tya
	asl
	tax
	lda block_tiles,x
	asl
	asl
	asl
	asl
	adc #VRAM_OBJ_CHR
	ldx #1024
	bra @job
@colours:	; a palette: 32 bytes, their place behind the blocks'. u_c = 1 chooses the job's kind
	inc <u_c
	sbc #CELL_COLOURS		; carry is set
	tax
	xba				; * 32
	lsr
	lsr
	lsr
	adc #OURS_COLOURS
	sta <u_a
	sta <u_b
	txa
	cpy #CELL_BESIDE
	beq @beside
	cmp borrowed_colours
	bcs @none
	asl
	tax
	lda borrowed_palettes,x
@palette:
	asl
	asl
	asl
	asl
	adc #128
	ldx #32
	bra @job
@beside:	; what the room had there is not in KEEP_TILES: lend has saved it
	lda #KEEP_PICTURE + 384
	sta <u_b
	lda cells_lent
	lsr
	.assert LENT_PICTURE = 1, error
	bcc @skip
	lda #PAL_BESIDE
	clc
	bra @palette
@icons:
	lda pause_screen
	cmp #SCREEN_ITEMS
	bne @skip
	lda <u_d
	cmp #CELLS_ROOM
	beq @skip			; the display brings its own (menu_close)
	tya
	sec
	sbc #CELL_OWN
	asl
	asl
	asl
	tax
	lda f:icons_jobs + 4,x
	sta <u_a
	lda f:icons_jobs + 6,x
	sta <u_c
	lda f:icons_jobs + 2,x
	pha
	lda f:icons_jobs,x
	plx				; the bytes
@job:	; A = where they stand, X = bytes
	sta <up_dest
	stx <up_size
	txa
	clc
	adc #JOB_COST + SAVE_COST
	cmp <up_left
	beq :+
	bcs @full
:
	lda <u_a
	clc
	adc #.loword(KEEP_OURS)
	ldx <u_d
	cpx #CELLS_ROOM
	bne :+
	lda <u_b
:
	sta <up_src
	lda <u_c
	asl
	asl
	ora <u_d
	tax
	lda f:@kinds,x
	and #$00FF
	jsl fupload
	bcs @full
	lda <u_d
	bne @skip
	lda <up_left			; saving takes the main CPU longer
	sbc #SAVE_COST - 1		; carry is clear
	sta <up_left
@skip:
	lda pause_cell
	inc
	sta pause_cell
	jmp @next
@full:
	sec
	rts
@kinds:	; u_d + 4 for colours
	.byte UP_SAVE_VRAM, UP_VRAM, UP_VRAM, 0, UP_SAVE_CGRAM, UP_CGRAM, UP_CGRAM, 0

; over_saves: layer 3 has been saved, and the screen is still there: now what it has in sprite memory. Out: carry set = not all yet: again in the next
; frame.
; Changes: A, X, Y, u_a to u_d, pause_cell, pause_cells.
; over_again: over_saves begins from the beginning: the screen has just sent something more. Keeps X, Y.
over_again:
	lda #0
	sta pause_cell
	rtl
over_saves:
	jsr of_room
	bcs @none
	lda pause_cell
	bne @go
	; Does anybody need them? A picture whose sprites have all kept theirs changes nothing
	sta pause_cells
	ldx #0
@sprite:
	txa
	cmp frozen_end
	beq @go
	lda f:MENU_SPRITES + 2,x
	and #FROZEN_TAKEN
	bne @taken
	txa
	clc
	adc #MENU_SPRITE_BYTES
	tax
	bra @sprite
@taken:
	lda #CELLS_TAKEN
	sta pause_cells
@go:
	lda #CELLS_SCREEN
	jsr cells
	rtl
@none:
	clc
	rtl

; of_room: does the pause stand over a screen that has a room behind it? Out: carry clear = yes; set = over the game alone, the credits, or a screen of
; the title. Changes A.
of_room:
	lda pause_screen
	beq @no
	cmp #SCREEN_CREDITS
	beq @no
	lda menu_alone
	bne @no
	clc
	rts
@no:
	sec
	rts

; over_room: in each frame with the window: when somebody needs his cells back, they come now, and in the picture after that he is there.
; Changes: A, X, Y, u_a to u_d, pause_cell, pause_cells.
over_room:
	lda pause_cells
	cmp #CELLS_TAKEN | CELLS_SCREEN
	bne @done
	lda menu_on
	bne @done			; the options
	lda #CELLS_ROOM
	jsr cells
	bcs @done
	lda #CELLS_TAKEN | CELLS_ROOM
	sta pause_cells
@done:
	rtl

; ---------------------------------------------------------------- the way back to the screen
; Layer 3 comes back in two parts: first all that nobody sees, in as many packets as it takes, and then in a single one what the window and the display stand on, with the
; colours. The tiles from WORDS_WATER on are the window's in the rooms with the Core's water (pause.s), so they belong to the second part.
.macro PIECE from, dest, bytes
	.word KEEP_LAYER & $FFFF + (from), dest, bytes
.endmacro
.macro TILES first, last
	PIECE (first) * 16, VRAM_BG3_CHR + (first) * 8, ((last) + 1 - (first)) * 16
.endmacro
.macro ROWS first, last
	PIECE 512 * 16 + (first) * UI_MAP_ROW, VRAM_BG3_MAP + (first) * 32, ((last) + 1 - (first)) * UI_MAP_ROW
.endmacro
PIECE_BYTES	= 6
first_pieces:
	TILES 256, 319
	TILES 320, 383
	TILES 384, WORDS_WATER - 1
	TILES WORDS_WATER + WORDS_WATER_TILES, 479
	TILES 480, 511
	ROWS DISPLAY_ROWS, BOSS_ROW - 1
	ROWS BOSS_ROW + 3, ROW_LEVEL_RIM - 1
PICTURE_PIECE:
	ROWS ROW_EMPTY, 52		; the picture behind a boss is among them. What lies between it and the window nobody changes
last_pieces:	; what may come a picture sooner than the rest stands first
	TILES WORDS_WATER, WORDS_WATER + WORDS_WATER_TILES - 1
	ROWS ROW_LEVEL_RIM, ROW_EMPTY - 1
	ROWS BOSS_ROW, BOSS_ROW + 2
	ROWS 0, DISPLAY_ROWS - 1
	ROWS PAUSE_MAP_ROW, 63
	TILES 192, 255
	PIECE 512 * 16 + 64 * UI_MAP_ROW, 0, 64	; the colours
pieces_end:
DISPLAY_ROWS	= 6			; the display's
.assert ROW_HEALTH = DISPLAY_ROWS - 1 .and ROW_BOSS_LINE < ROW_EMPTY, error
LAST_JOBS	= (pieces_end - last_pieces) / PIECE_BYTES
LAST_BYTES	= (64 + WORDS_WATER_TILES) * 16 + (DISPLAY_ROWS + 3 + ROW_EMPTY - ROW_LEVEL_RIM + PAUSE_ROWS) * UI_MAP_ROW + 64

; over_first: what does not show comes back, piece by piece, and behind it the screen's sprite cells.
; Out:     carry set = not all yet: again in the next frame. Clear: with the next picture the screen itself comes (over_last).
; Changes: A, X, Y, u_a to u_d, pause_piece, pause_cell, pause_cells.
over_first:
	lda pause_cells
	and #CELLS_WHO
	cmp #CELLS_GOES
	beq @cells
	lda map_first			; what the last picture has changed in the rows of the map goes first, or it would come over ours
	cmp #UI_MAP_ROWS
	bcc @wait
@next:
	lda pause_piece
	cmp #(last_pieces - first_pieces) / PIECE_BYTES
	bcs @there
	cmp #(PICTURE_PIECE - first_pieces) / PIECE_BYTES
	bne :+
	lda water_here
	cmp #HERE_BEHIND
	beq @passed			; the picture is there, and may have other palettes now (behind.s)
	lda pause_piece
:	asl
	sta <u_a
	asl
	adc <u_a
	tax
	lda f:first_pieces + 4,x
	adc #JOB_COST			; carry is clear
	cmp <up_left
	bcs @wait
	jsr piece
	bcs @wait
@passed:
	lda pause_piece
	inc
	sta pause_piece
	bra @next
@there:
	jsr of_room
	bcs @over
	lda pause_cells
	bmi @change			; (it may be in the middle of them: all once more)
	lda pause_screen
	cmp #SCREEN_ITEMS
	bne @over
@change:	; the picture of this frame still shows the room's sprites and the display's icons: the next one is without them
	lda pause_cells
	and #CELLS_TAKEN
	ora #CELLS_GOES
	sta pause_cells
	lda #0
	sta pause_cell
@wait:
	sec
	rtl
@cells:
	lda #CELLS_GOES
	jsr cells
	rtl
@over:
	clc
	rtl

; piece: one piece of layer 3 as a job. In: X = its place in the table (first_pieces). Out: carry set = refused. Changes A, X.
piece:
	lda f:first_pieces,x
	sta <up_src
	lda f:first_pieces + 2,x
	sta <up_dest
	lda f:first_pieces + 4,x
	sta <up_size
	lda #^KEEP_LAYER
	sta <up_bank
	lda #UP_VRAM
	cpx #pieces_end - first_pieces - PIECE_BYTES
	bne :+
	lda #UP_CGRAM
:
	jsl fupload
	rts

; over_last: all of them in one packet. When it has no room for that in LAST_TRIES frames, because something else is sent in each of them, they come one after the other: never a pause that
; does not end. In: pause_piece = LAST_BEGINS the first time. Out: carry set = not all yet. Changes A, X, Y, u_a, pause_piece, pause_cell (it counts the
; tries here).
LAST_TRIES	= 4
LAST_NEED	= LAST_BYTES + (LAST_JOBS - 1) * VRAM_COST + JOB_COST		; the last job is the colours
LAST_BEGINS	= (last_pieces - first_pieces) / PIECE_BYTES
.export LAST_BEGINS : abs
over_last:
	lda pause_piece
	cmp #LAST_BEGINS
	bne @next
	ldy #LAST_NEED
	lda pause_screen
	cmp #SCREEN_MAP
	bne @enough
	ldy #LAST_NEED + FRAME_TILES * 16 + VRAM_COST
	.assert LAST_NEED + FRAME_TILES * 16 + VRAM_COST <= VBLANK_BYTES - OAM_BYTES - COLOUR_COST, error, "the last packet"
@enough:
	cpy <up_left
	bcc @next
	beq @next
	lda pause_cell
	cmp #LAST_TRIES
	bcs @next
	inc
	sta pause_cell
	sec
	rtl
@next:
	; piece after piece; without room for the next one it goes on there in the next frame
	lda pause_piece
	cmp #(pieces_end - first_pieces) / PIECE_BYTES
	bcs @frame
	asl
	sta <u_a
	asl
	adc <u_a
	tax
	jsr piece
	bcs @none
	lda pause_piece
	inc
	sta pause_piece
	bra @next
@frame:
	lda pause_screen
	cmp #SCREEN_MAP
	bne @all
	lda f:BWRAM + UI_MAP + BOSS_ROW * UI_MAP_ROW + 2
	cmp #NOTHING
	beq @all			; no boss's bar: boss_bar_back would not give the tiles back, and the next boss's frame would be dark
	UPLOAD boss_frame_7, UP_VRAM, VRAM_BG3_CHR + FRAME_TILE * 8, FRAME_TILES * 16	; the frame of a boss's bar without the palette that the map has (boss_bar_yields)
	bcs @none
@all:
	lda #0
	sta pause_cell
	clc
	rtl
@none:
	sec
	rtl

; ---------------------------------------------------------------- the picture
; over_stands: the picture of a pause over a screen, up to its sprites. The display has no icons of the weapons while their cells become the list's, and cells 12 to 18 stay lent:
; the list's pictures are in them, and nobody of the room needs them (borrow_leave has let the shots go).
; Changes: everything that host_room and ui_begin change, u_a, spr_who. Afterwards hud_weapons is as it was, and so is cells_lent, unless a text box is
; open: that may have borrowed cells itself.
over_stands:
	lda #0
	jsl host_room
	lda hud_weapons
	pha
	lda cells_lent
	pha
	lda pause_cells
	and #CELLS_WHO
	cmp #CELLS_GOES
	bne :+
	lda pause_screen
	cmp #SCREEN_ITEMS
	bne :+
	stz hud_weapons
:
	lda box_on			; a box may want cells for its own pictures
	bne :+
	lda #0
	sta cells_lent
:
	jsl ui_begin
	pla
	ldx box_on
	bne :+
	sta cells_lent
:
	pla
	sta hud_weapons
	; falls through

; over_sprites: what the screen has noted of the room's sprites, each in its class, also those that it hides (frozen_draw, menu.s). Those whose cells
; the screen has are there only when the room's pictures have come back (CELLS_ROOM). Changes A, X, Y, u_a, spr_who.
over_sprites:
	lda #0
	sta <u_a
	lda pause_cells
	and #CELLS_WHO
	cmp #CELLS_ROOM
	beq :+
	lda #FROZEN_TAKEN
	sta <u_a
:
	ldx #0
@sprite:
	txa
	cmp frozen_end
	bne :+
	rtl
:
	lda f:MENU_SPRITES + 2,x
	bit <u_a
	bne @hidden
	pha
	lda f:MENU_SPRITES + 4,x
	ldy menu_on			; the display has its icons itself, but for the picture in which it comes
	bne :+
	cmp #CELL_ICONS | PAL_ICONS << 9 | 3 << 12
	bcc :+
	cmp #CELL_ICONS + 10 | PAL_ICONS << 9 | 3 << 12
	bcc @icon
:
	; its class and place, as in frozen_draw (menu.s)
	phx
	pha
	lda 5,s
	xba
	and #WHO_CLASS | WHO_TURNS
	sta <spr_who
	lda 5,s
	and #$00FF
	cmp #240
	bcc :+
	ora #$FF00
:
	tay
	lda f:MENU_SPRITES,x
	tax
	lda 5,s
	bmi @small
	pla
	jsl fsprite16
	bra :+
@small:
	pla
	jsl fsprite8
:
	plx
@icon:
	pla
@hidden:
	txa
	clc
	adc #MENU_SPRITE_BYTES
	tax
	bra @sprite

; over_closes: may the screen below the pause close now? Out: carry clear = yes; set = no, or not in this frame. The map first gives the frame of a
; boss's bar its own tiles back, and that takes a packet. Changes A, X, pause_bars.
over_closes:
	lda pause_state
	cmp #P_WORDS
	bne @no
	jsr of_room
	bcs @no
	lda pause_screen
	cmp #SCREEN_MAP
	bne @yes
	lda pause_bars
	bne @yes			; they are there. Closing takes a packet of its own
	ROOM_OR 1, FRAME_TILES * 16, @no
	UPLOAD ui_tiles + FRAME_TILE * 16, UP_VRAM, VRAM_BG3_CHR + FRAME_TILE * 8, FRAME_TILES * 16	; for a boss's bar (boss_bar_back)
	lda #BARS_PLAIN			; (over_bars says it right)
	sta pause_bars
	bra @no
@yes:
	clc
	rtl
@no:
	sec
	rtl

; over_bars: the display stands there: note how (pause_bars), for the way back. Keeps X, Y.
over_bars:
	lda status_shown
	beq @no
	lda rows_own
	beq @plain
	lda hud_hurt			; as bars_show (ui.s)
	bne @plain
	lda #BARS_OWN
	bra @no
@plain:
	lda #BARS_PLAIN
@no:
	sta pause_bars
	lda hud_boss_max
	beq @end
	lda f:BWRAM + UI_MAP + BOSS_ROW * UI_MAP_ROW + 2
	cmp #NOTHING
	beq @end			; not drawn
	lda rows_own
	beq :+
	lda #BARS_BOSS_OWN - BARS_BOSS
:
	ora #BARS_BOSS
	ora pause_bars
	sta pause_bars
@end:
	rtl

; DISPLAY_ENTRY: an entry of the table: lines that show the map's rows so much further down, in their place (slides = 0) or as far beside it as the
; weapons (u_b).
; In, out: X = its place in bank $40. Changes A.
.macro DISPLAY_ENTRY lines, further, slides
	lda #(lines)
	sta f:BWRAM,x
.if slides
	lda <u_b
.else
	lda #0
.endif
	sta f:BWRAM + 1,x
	lda #.loword((further) * 8 - 1)
	sta f:BWRAM + 3,x
	txa
	clc
	adc #5
	tax
.endmacro
; bars_lines: the display's lines at the head of a table for layer 3 whose other lines show nothing of ours. An entry has 5 bytes: lines, and the two
; scroll values.
; In, out: X = place of the next entry in bank $40.
; Out:     u_a = lines that have one, 0 = the display is not there.
; Changes: A, Y, u_b.
bars_lines:
	stz <u_a
	lda pause_shown		; START in the options: their rows are still there, and no display
	beq @done
	lda pause_bars
	and #.loword(~BARS_ALL)
	beq @done
	ldy #DISPLAY_ROWS * 8
	sty <u_a
	ldy status_slide
	bne @slides
	cmp #BARS_OWN
	beq @bars
	; no rows of its own: one entry for all lines, which are at their natural place
	lda #DISPLAY_ROWS * 8
	sta f:BWRAM,x
	lda #0
	sta f:BWRAM + 1,x
	dec
	sta f:BWRAM + 3,x
	txa
	clc
	adc #5
	tax
	rtl
@bars:
	; the bars' lines from the ready table
	ldy #.loword(lines_bars)
	lda #BARS_ENTRIES * 5 / 2
@word:
	pha
	lda a:0,y
	sta f:BWRAM,x
	iny
	iny
	inx
	inx
	pla
	dec
	bne @word
@done:
	rtl
@slides:	; the weapons were just changing: what belongs to the current one stands beside its place (status_regions, ui.s)
	pha
	tya
	eor #$FFFF
	inc
	sta <u_b
	DISPLAY_ENTRY ROW_AMMO * 8, 0, 0
	pla
	cmp #BARS_OWN
	beq :+
	DISPLAY_ENTRY (ROW_LEVEL + 1 - ROW_AMMO) * 8, 0, 1
	DISPLAY_ENTRY (DISPLAY_ROWS - ROW_LEVEL - 1) * 8, 0, 0
	rtl
:
	DISPLAY_ENTRY (ROW_LEVEL - ROW_AMMO) * 8, 0, 1
	DISPLAY_ENTRY 1, ROW_LEVEL_RIM - ROW_LEVEL, 1
	DISPLAY_ENTRY 5, 0, 1
	DISPLAY_ENTRY 2, ROW_LEVEL_RIM - ROW_LEVEL, 1
	DISPLAY_ENTRY 1, ROW_LEVEL_RIM - ROW_LEVEL, 0
	DISPLAY_ENTRY 5, 0, 0
	DISPLAY_ENTRY 2, ROW_LEVEL_RIM - ROW_LEVEL, 0
	rtl
BARS_ENTRIES	= 6
.assert BARS_ENTRIES & 1 = 0, error, "copied in words"

; bars_boss: does a boss's bar stand there? Out: carry clear = yes. Keeps X, Y.
bars_boss:
	lda pause_shown
	beq @no
	lda pause_bars
	and #BARS_BOSS
	beq @no
	clc
	rtl
@no:
	sec
	rtl
.macro BOSS_ENTRY line, row		; A = how many lines
	sta f:BWRAM,x
	lda #0
	sta f:BWRAM + 1,x
	lda #.loword((row) - (line) - 1)
	sta f:BWRAM + 3,x
	txa
	clc
	adc #5
	tax
.endmacro
; boss_lines: the lines of the boss's bar in the same table, behind those of bars_lines, from line u_a of the screen up to line A.
; In:      A = the line where they end, u_a = the line where they begin.
; In, out: X = place of the next entry in bank $40. Out: u_a = that A. Changes: A, u_b.
boss_lines:
	sta <u_b
	lda pause_bars
	and #BARS_BOSS_OWN - BARS_BOSS
	bne :+
	lda <u_b
	bra @last
:
	lda #BOSS_LINE
	sec
	sbc <u_a
	BOSS_ENTRY 0, 0
	lda #1
	BOSS_ENTRY BOSS_LINE, ROW_BOSS_LINE * 8 + (BOSS_LINE & 7)
	lda #BOSS_LINE + 1
	sta <u_a
	lda <u_b
@last:
	sec
	sbc <u_a
	BOSS_ENTRY 0, 0
	lda <u_b
	sta <u_a
	rtl
BOSS_LINE	= BOSS_ROW * 8 + 9	; ui.s

; over_line: beside a boss's bar in a room with the Core's water: the first line of the red has a map row of its own (boss_line, status.s), and left of the bar is one cell of the water.
; Out: A = the row when it has changed, else carry set. Keeps X, Y.
over_line:
	lda rows_own
	beq @same
	lda f:BWRAM + UI_MAP + (BOSS_ROW + 1) * UI_MAP_ROW
	cmp f:BWRAM + UI_MAP + ROW_BOSS_LINE * UI_MAP_ROW
	beq @same
	sta f:BWRAM + UI_MAP + ROW_BOSS_LINE * UI_MAP_ROW
	lda #ROW_BOSS_LINE
	clc
	rtl
@same:
	sec
	rtl
