; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What the screens around the game share: opening and closing over a room that stands still, borrowed sprite memory, frames, numbers
; and pages of text.
;
; A screen that is open owns the frame: the host calls menu_frame first, and when it comes back with carry set the frame is done.
; The room's layers and sprites stay on the screen as they were, but nobody moves them.
;
; The life of a screen over a room, in the words of its own file:
;	opening		freeze notes the room's sprites; borrow chooses cells and palettes for the screen; borrow_send saves what is in them
;	each frame	NAME_step and NAME_after, both only in a frame with a step, then NAME_sprites and NAME_draw: the tables below menu_picture
;	leaving		give_back_start and give_back: the borrowed cells are the room's again; room_whole: is the room in this picture?
;	closing		menu_close: layer 3 is the game's again, and menu_on is 0
; The rule for all routines (registers, D, DB, "Changes") stands at the head of menu.inc.
.include "menu.inc"
.include "snes.inc"
.import items_slide : far
.import items_step, items_draw, items_sprites, items_regions, items_after
.import beside_water_off		; fade_water.s
.import water_here : far, behind_box : abs, behind_frame : abs	; behind.s
.import map_step, map_draw, map_sprites, map_regions
.import warp_step, warp_draw, warp_sprites, warp_regions, warp_after
.import title_step, title_draw, title_sprites, title_regions
.import files_step, files_draw, files_sprites
.import options_step, options_draw, options_sprites
.import credits_regions
.import sky_frame, sky_shown : far
.import status_again
.import items_open, map_open, warp_open, title_open, load_open, save_open, save_failed, options_open, credits_open, island_open, opening_frame
.import film_step, film_draw, film_sprites
.import map_items : far			; minimap.s

; SA-1 arithmetic unit, as in status.s
MCNT	= $2250
MA	= $2251
MB	= $2253
MR	= $2306
MR_HIGH	= $2308

.segment "UIRAM"
menu_on:	.res 2			; SCREEN_..., 0 = none
menu_next:	.res 2			; SCREEN_... that opens in the next frame, 0 = none

.segment "BWREST" : far
menu_vars:				; the pause keeps all from here to menu_vars_end
menu_pressed:	.res 2
menu_after_due:	.res 2			; this frame did a step
cover_x0:	.res 2			; what the open screen hides of the room, in points
cover_y0:	.res 2
cover_x1:	.res 2
cover_y1:	.res 2
frozen_end:	.res 2			; bytes used in MENU_SPRITES
block_tiles:	.res BLOCKS_MAX * 2	; first tile of each borrowed block
borrowed_palettes: .res 2 * 2
borrowed:	.res 2			; blocks that are borrowed ...
borrowed_colours: .res 2		; ... and palettes
menu_alone:	.res 2			; not 0: no room stands behind the screen. 1 = the title and what it opens: the sky, 2 = a film
moved:		.res 2			; how many of both are saved, or are back
page_fields:	.res 2			; the page's list
page_any:	.res 2			; not 0: something is due
page_due:	.res PAGE_FIELDS	; a byte for each field: not 0 = draw it
page_buffer:	.res 2			; free place in the text bitmap
colour_a:	.res 2			; the two changing colours, and what was sent last
colour_b:	.res 2
sent_a:		.res 2
sent_b:		.res 2
menu_vars_end:
MENU_VARS_BYTES	= menu_vars_end - menu_vars
.export menu_vars, MENU_VARS_BYTES : abs, page_fields, sent_a
.import over_closes : far, over_bars : far, over_stands : far, over_sprites : far
.export borrowed_colours : far
.export frozen_end, borrowed

.segment "BWREST1" : far
menu_leaving:	.res 2

.segment UI_CODE
.a16
.i16

; ---------------------------------------------------------------- the frame

; The entries for the game: from the next frame on the screen is open. This frame goes on as usual, so what the screen finds then is
; what the player sees.
.macro ENTRY name, number
.export name : far
name:
	lda #number
	sta menu_next
	rtl
.endmacro
	ENTRY menu_items_open, SCREEN_ITEMS
	ENTRY menu_warp_open, SCREEN_WARP
	ENTRY menu_title_open, SCREEN_TITLE
	ENTRY menu_load_open, SCREEN_FILES
	ENTRY menu_save_open, SCREEN_FILES_SAVE
	ENTRY menu_options_open, SCREEN_OPTIONS

; menu_frame: a whole frame of the open screen. The main program calls it first in the frame (src/main/modes.s). When a screen waits in menu_next, its
; opener runs first.
; Out:     carry set = the screen has had this frame, the game does nothing in it; clear = the frame is the game's: none is open, or the credits or the
;          opening run behind the game.
; Changes: everything that the open screen changes.
menu_frame:
	lda menu_on
	bne @open
	lda menu_next
	bne :+
	clc
	rtl
:
	tax
	stz menu_next
	jsr (openers - 2,x)
	lda menu_on
	beq @game			; the opening: the game's frame
@open:
	cmp #SCREEN_CREDITS
	bne :+
@game:
	clc				; the list runs behind the game
	rtl
:
	lda <step50
	sta menu_after_due
	beq @scripts			; no step in this frame
	; what was pressed since the last step, and in this frame: a press in a frame without a step is not lost
	lda ui_pressed
	ora <pad_pressed
	sta menu_pressed
	ldx menu_on
	jsr (steps - 2,x)
@scripts:
	lda menu_leaving
	bne :+				; it has been left: its last pictures stand
	jsl script_step
:
	; the screen's second half of a step, behind the script's (_after): only in a frame with a step, and only when it is still open
	lda menu_after_due
	beq :+
	ldx menu_on
	beq :+
	jsr (afters - 2,x)
:
	jsl menu_picture
	sec
	rtl

; menu_picture: the open screen's picture without a step of it: all that menu_frame does behind the steps. The pause shows a screen that way.
; In:      menu_on; 0 = the screen has gone in this step, or a pause stands over it (pause_state).
; Changes: everything that ui_begin, the screen's sprites, host_room and ui_end change.
.export menu_picture : far
menu_picture:
	lda menu_alone
	beq @room
	dec
	bne :+				; a film
	jsr sky_frame
	bra :+
@room:
	lda menu_on			; the title has gone in this step: no room yet, and the screen is black
	beq @stands
	lda #0
	jsl host_room
:
	; its place in the frame is the game's: first what the interface shows, then the sprites, then what is queued (ui_end)
	jsl ui_begin
	ldx menu_on
	beq @end
	jsr (sprites - 2,x)
	bra @end
@stands:
	lda f:pause_state
	beq :-
	jsl over_stands			; a pause over a screen: behind its window is the room, with the game's display
@end:
	lda ui_sound
	beq :+
	jsl host_sounds
:
	jsl ui_end
	rtl

; What each screen has at each of these points of its frame. In: X = menu_on (openers: menu_next). The first screen, the list of items, has number 2,
; not 0: that is why everybody reads from the table's address less 2.
openers:	.addr items_open, map_open, warp_open, title_open, load_open, options_open, credits_open, save_open, island_open, opening_frame, save_failed
steps:		.addr items_step, map_step, warp_step, title_step, files_step, options_step, nothing, nothing, film_step
afters:		.addr items_after, nothing, warp_after, nothing, nothing, nothing, nothing, nothing, nothing
sprites:	.addr items_sprites, map_sprites, warp_sprites, title_sprites, files_sprites, options_sprites, nothing, blank_sprites, film_sprites
draws:		.addr items_draw, map_draw, warp_draw, title_draw, files_draw, options_draw, nothing, blank_draw, film_draw
region_lists:	.addr items_regions, map_regions, warp_regions, title_regions, nothing, nothing, credits_regions, nothing, nothing
nothing:
	rts

; blank_draw: the pause has put layer 3 aside: the screen below it closes as it always does, and from the next picture on the game's own display is there (over.s).
; over_closes and menu_close may each say "not yet"; then the next frame asks again.
blank_draw:
	jsl over_closes
	bcs nothing
	jsr menu_close
	bcs nothing
	jsl over_bars
	rts
blank_sprites:	; ... and the sprites that the closed screen had noted, as long as the pause stands over it (over.s)
	jsl over_sprites
	rts

.export menu_draw, menu_regions
; menu_draw: the open screen's part of drawing: ui_end calls it. Without a room behind the screen the packet shows only layer 3 and the sprites, and
; the moonlit sky when that is there.
; In:      X = menu_on.
; Changes: what the screen's _draw changes.
menu_draw:
	lda menu_alone
	beq @draw
	phx
	ldx <pkt_base
	ldy #LAYERS_FADED		; no room behind it: only layer 3 and sprites ...
	lda sky_shown
	cmp #SKY_MOON
	bne :+
	ldy #LAYERS_FADED | 2		; ... and the sky
:
	tya
	sta f:BWRAM + PKT_LAYERS,x
	plx
@draw:
	jmp (draws - 2,x)
; menu_regions: the open screen's lines in the list of regions (ui.s): which row of the map each line of the screen shows. In: X = menu_on. Changes what
; the screen's _regions changes.
menu_regions:
	jmp (region_lists - 2,x)

; menu_open: from now on this screen is open, still in this frame, with nothing borrowed, no page of text and no colours sent.
; In:      A = SCREEN_...
; Changes: u_c, u_d, where the Core's water stood beside a box (beside_water_off, fade_water.s).
menu_open:
	sta menu_on
	jsr beside_water_off
	lda #0
	sta borrowed
	sta borrowed_colours
	sta moved
	sta page_any
	sta page_fields
	sta frozen_end
	sta menu_after_due
	sta menu_leaving
	dec
	sta sent_a
	rts

CLOSE_BYTES	= 48 + SCREEN_MAP_ROWS * UI_MAP_ROW + 1000	; colours, the map, the status display's tiles
; menu_close: the room's own frame comes back. Everything of layer 3 that a screen may have written over is drawn again: the colours, the rows of the
; screen, the status display, the room's name if it still stands, and the frame of a text box that stays.
; Out:     carry clear = done, menu_on is 0; set = no room, nothing happened: try again in the next frame.
; Changes: u_a to u_g, u_ptr.
menu_close:
	ROOM_OR 8, CLOSE_BYTES, @done	; not one job more: beside the word "Saving" and the like a whole packet has 3,600 bytes for this, and a screen that asks for more never closes
	lda #.loword(ui_palettes) + 8
	sta <up_src
	lda #^ui_palettes
	sta <up_bank
	lda #4				; palettes 1 to 6: a text box over the list has had the last one for its frame
	sta <up_dest
	ldx #48
	lda f:water_here
	cmp #HERE_BEHIND
	bne :+
	ldx #40				; ... but 6 is the picture's behind a boss until behind_dress takes it back
:	stx <up_size
	lda #UP_CGRAM
	jsl fupload
	bcs @done
	stz menu_on
	lda box_on			; one that stays (warp.s) has its darker teeth elsewhere now. There is room: he has no controls, so the display is not there
	beq :+
	jsr frame_map
	jsr sides_map
:
	jsr rows_empty
	jsr status_again
	lda fade_state
	bne :+
	jsr name_draw			; the room's name, if it still stands: in the same picture, too
:
	lda f:water_here
	cmp #HERE_BEHIND
	bne :+
	jsr air_gives			; behind_box has had the bar's palette. If this packet is full, own_colours sends it (status.s)
:
	clc
	rts
@done:
	sec
	rts

; rows_empty: the rows of the screen are empty. Those that are so already are not sent: that leaves room for the name's letters. Changes A, X, Y.
rows_empty:
	jsr menu_rows_free
	lda #SCREEN_MAP_ROWS - 1
@row:
	pha
	xba				; * 64
	lsr
	lsr
	adc #UI_MAP
	tax
	ldy #UI_MAP_ROW / 2
	lda #NOTHING
@look:
	cmp f:BWRAM,x
	bne @clear
	inx
	inx
	dey
	bne @look
	bra @next
@clear:
	sta f:BWRAM,x
	inx
	inx
	dey
	bne @clear
	lda 1,s
	jsr map_touch
@next:
	pla
	dec
	bpl @row
	rts

; room_whole: may the screen close? Out: carry clear = yes: what it had borrowed is back, and the room's sprites are all in this picture. When another
; screen follows, which notes them again from the picture before, they are in that one, too. Changes A.
room_whole:
	lda menu_leaving
	cmp #LEAVES_SEEN
	bcc @no
	bne @yes
	lda map_items
	beq @yes
	lda #LEAVES_NOTED
	sta menu_leaving
@no:
	sec
	rts
@yes:
	clc
	rts

; ---------------------------------------------------------------- the room's sprites

; freeze: note the sprites of the last frame (MENU_SPRITES), without those behind the rectangle cover_x0 ... cover_y1 and without the item box's
; picture, when that has the cells 12 to 14. Counts how many use each block of 8 cells and each palette (MENU_BLOCKS, MENU_PALETTES): borrow chooses by
; that. The interface's other sprites, a face for example, go in borrow_leave.
; In:      cover_x0 to cover_y1.
; Out:     frozen_end = the bytes that the list has.
; Changes: u_a to u_f, u_ptr.
freeze:
	ldx #(16 + 8) * 2 - 2
	lda #0
:
	sta f:MENU_BLOCKS,x
	dex
	dex
	bpl :-
	lda <pkt_base
	eor #PACKET_A ^ PACKET_B	; the packet that is on the screen
	sta <u_ptr
	clc
	adc #PKT_OAM_HIGH
	sta <u_e			; the bytes with x bit 8 and the size
	ldy #0				; place in the list
	lda #128
	sta <u_f
	stz <u_d			; the high table's current byte
	ldx <u_ptr
@sprite:
	; four sprites share a byte of the high table: a new one at each fourth
	lda <u_f
	and #3
	bne :+
	phx
	ldx <u_e
	lda f:BWRAM,x
	sta <u_d
	inc <u_e
	plx
:
	lda f:BWRAM + 1,x		; y, tile low
	and #$00FF
	cmp #SCREEN_H
	bcc :+
	cmp #241			; 240: hidden by the platform
	bcs :+
	jmp @next
:
	sta <u_b
	lda <u_d
	lsr				; carry = x bit 8
	lda f:BWRAM,x
	and #$00FF
	bcc :+
	ora #$FF00
:
	sta <u_a
	; 8 or 16 points
	lda <u_d
	and #2
	eor #2
	beq :+
	lda #$8000
:
	sta <u_c
	; behind the open screen?
	lda <u_a
	bpl :+
	lda cover_x0			; partly beyond the left edge: only a cover that begins there hides it
	bne @seen
:
	cmp cover_x0
	bcc @seen
	clc
	adc #15
	cmp cover_x1
	bcs @seen
	lda <u_b
	cmp cover_y0
	bcc @seen
	adc #14				; carry is set
	cmp cover_y1
	bcs @seen
	jmp @next
@seen:
	lda f:BWRAM + 2,x		; tile word
	pha
	lda f:cells_lent
	lsr
	.assert LENT_PICTURE = 1, error
	lda 1,s
	and #$01FF
	bcc @mine			; cells 12 to 14 are the shots'
	cmp #CELL_FACE_LAST - 6		; ... or the interface draws its own there again
	bcc @mine
	cmp #CELL_FACE_LAST
	bcs @mine
	pla
	bra @next
@mine:
	phx
	lsr				; block = tile / 32
	lsr
	lsr
	lsr
	and #$001E
	tax
	lda f:MENU_BLOCKS,x
	inc
	sta f:MENU_BLOCKS,x
	lda 3,s
	xba
	and #$000E
	tax
	lda f:MENU_PALETTES,x
	inc
	sta f:MENU_PALETTES,x
	tyx
	lda <u_a
	sta f:MENU_SPRITES,x
	lda 1,s
	tax
	lda f:BWRAM + PKT_LINES,x	; its class, for the frames to come
	and #WHO_CLASS | WHO_TURNS
	xba
	ora <u_b
	ora <u_c
	tyx
	sta f:MENU_SPRITES + 2,x
	lda 3,s
	sta f:MENU_SPRITES + 4,x
	txa
	clc
	adc #MENU_SPRITE_BYTES
	tay
	plx
	pla
@next:
	; the next sprite has the next two bits of the high table's byte
	lsr <u_d
	lsr <u_d
	inx
	inx
	inx
	inx
	dec <u_f
	beq :+
	jmp @sprite
:
	tya
	sta frozen_end
	rts

; borrow: choose blocks of 8 cells and palettes for the screen, those first that no visible sprite uses, and take them. The interface's own cells
; (blocks 1 and 2) and palette 7 are not in the choice. Sprites that need what is taken are not seen until they get it back.
; In:      A = blocks (BLOCKS_MAX at most), X = palettes (2 at most). freeze has counted before.
; Out:     block_tiles = first tile of each block, borrowed_palettes = numbers of the palettes; borrowed, borrowed_colours = how many.
; Changes: u_a to u_d, u_f, moved = 0.
borrow:
	jsr borrow_blocks
	jmp borrow_leave
; borrow_blocks: only the choice: until borrow_leave all sprites stay in the list, and until then nothing may be written into what is borrowed. In, Out,
; Changes: as borrow
borrow_blocks:
	sta borrowed
	stx <u_f
	txa
	sta borrowed_colours
	PUT 0, moved
	lda #$7FFF			; never again
	sta f:MENU_BLOCKS + 1 * 2
	sta f:MENU_BLOCKS + 2 * 2
	sta f:MENU_PALETTES + 7 * 2
	ldy #0
@block:
	tya
	lsr
	cmp borrowed
	beq @palettes
	ldx #15 * 2
	lda #MENU_BLOCKS & $FFFF
	jsr least
	txa				; * 32 tiles
	asl
	asl
	asl
	asl
	tyx
	sta block_tiles,x
	iny
	iny
	bra @block
@palettes:
	; as many palettes as are wanted, those that the fewest sprites use
	ldy #0
@palette:
	cpy <u_f
	beq @chosen
	ldx #7 * 2
	lda #MENU_PALETTES & $FFFF
	jsr least
	txa
	lsr
	pha
	tya
	asl
	tax
	pla
	sta borrowed_palettes,x
	iny
	bra @palette

@chosen:
	rts
; borrow_leave: a sprite whose block or palette is taken is not seen until they are back. One with the interface's own goes for good, and so do
; shots in its cells 12 to 14, into which the screen may write. Then the list is shorter (frozen_end). Changes u_a to u_d.
borrow_leave:
	ldy #0
	ldx #0
@sprite:
	txa
	cmp frozen_end
	bne :+
	jmp @done
:
	stz <u_c
	phx
	lda f:MENU_SPRITES + 4,x
	sta <u_d
	and #$01E0
	lsr
	lsr
	lsr
	lsr
	tax
	cpx #1 * 2
	beq @ours
	cpx #2 * 2
	beq @ours
	; `least` has marked what is taken with $7FFF in the lists of counts: its block, or its palette?
	lda f:MENU_BLOCKS,x
	sta <u_a
	lda <u_d
	xba
	and #$000E
	cmp #7 * 2
	beq @ours
	tax
	lda f:MENU_PALETTES,x
	ora <u_a
	plx
	cmp #$7FFF
	bne @keep
	lda #FROZEN_TAKEN
	sta <u_c
	bra @keep
@ours:
	plx
	lda <u_d			; the status display's icons are no sprites of the room, but they stay
	cmp #CELL_ICONS | PAL_ICONS << 9 | 3 << 12
	bcc @drop
	cmp #CELL_ICONS + 10 | PAL_ICONS << 9 | 3 << 12
	bcs @drop
@keep:	; move it down to place Y
	phx
	lda f:MENU_SPRITES,x
	sta <u_a
	lda f:MENU_SPRITES + 2,x
	ora <u_c
	sta <u_b
	lda f:MENU_SPRITES + 4,x
	tyx
	sta f:MENU_SPRITES + 4,x
	lda <u_a
	sta f:MENU_SPRITES,x
	lda <u_b
	sta f:MENU_SPRITES + 2,x
	txa
	clc
	adc #MENU_SPRITE_BYTES
	tay
	plx
@drop:
	txa
	clc
	adc #MENU_SPRITE_BYTES
	tax
	jmp @sprite
@done:
	tya
	sta frozen_end
	rts

; least: the smallest of a list of counts in bank $41, the last one of equals; then it is marked as taken.
; In: A = address, X = offset of the last. Out: X = offset of the smallest. Keeps Y. Changes A, u_a to u_d.
least:
	sta <u_b
	lda #^MENU_BLOCKS
	sta <u_b + 2			; u_b, u_c: long pointer
	phy
	txy
	lda #$7FFF
	sta <u_a
	stz <u_d
@next:
	lda [<u_b],y
	cmp <u_a
	bcs :+
	sta <u_a
	sty <u_d
:
	dey
	dey
	bpl @next
	ldy <u_d
	lda #$7FFF
	sta [<u_b],y
	tyx
	ply
	rts

; kept: the next ones of the borrowed things as jobs, from number `moved` on, as many as the packet takes: first the blocks, then the palettes.
; Saving and giving back differ only in the kind of the job.
; In:      Y = kind for a block, X = kind for a palette.
; Out:     carry clear = all are done; set = no room for the next one: again in the next frame.
; Changes: A, X, u_a, u_b, moved.
kept:
	stx <u_b
	sty <u_a
	lda #^KEEP_TILES
	sta <up_bank
@next:
	lda moved
	cmp borrowed
	bcs @palette
	ldx <up_left
	cpx #1024 + JOB_COST + SAVE_COST
	bcc @full
	xba				; * 1024
	asl
	asl
	adc #.loword(KEEP_TILES)
	sta <up_src
	lda moved
	asl
	tax
	lda block_tiles,x
	asl
	asl
	asl
	asl
	adc #VRAM_OBJ_CHR
	sta <up_dest
	lda #1024
	sta <up_size
	lda <u_a
	bra @send
@palette:
	sbc borrowed			; carry is set
	cmp borrowed_colours
	bcs @done
	ldx <up_left
	cpx #32 + JOB_COST + SAVE_COST
	bcc @full
	pha
	xba				; * 32
	lsr
	lsr
	lsr
	adc #.loword(KEEP_COLOURS)
	sta <up_src
	pla
	asl
	tax
	lda borrowed_palettes,x
	asl
	asl
	asl
	asl
	adc #128
	sta <up_dest
	lda #32
	sta <up_size
	lda <u_b
@send:
	jsl fupload
	bcs @full
	lda <up_left			; saving takes the main CPU longer. Giving back does not, but it may pay the same
	sbc #SAVE_COST - 1		; carry is clear
	sta <up_left
	MORE moved
	bra @next
@full:
	sec
	rts
@done:
	clc
	rts

; borrow_send: queue the savings: what the room has in the borrowed cells goes into work RAM (KEEP_TILES, KEEP_COLOURS). Nothing may be written into
; them before.
; Out:     carry clear = all of it is on its way, set = not all yet: again in the next frame.
; Changes: u_a, u_b, moved.
borrow_send:
	ldy #UP_SAVE_VRAM
	ldx #UP_SAVE_CGRAM
	jmp kept
; give_back: queue the way back, after give_back_start. When all is on its way, menu_leaving goes on to LEAVES_GIVEN: frozen_draw then shows all sprites
; again.
; Out:     as borrow_send.
; Changes: u_a, u_b, moved.
give_back:
	ldy #UP_VRAM
	ldx #UP_CGRAM
	jsr kept
	bcs @full
	lda menu_leaving
	cmp #LEAVES_GIVES
	bne :+
	inc
	sta menu_leaving
:
	clc
@full:
	rts

; give_back_start: the screen is about to close. What was not saved yet was not written over either, so then nothing has to come back.
; Changes: A, moved = 0, menu_leaving, and in that case borrowed, borrowed_colours.
give_back_start:
	PUT LEAVES_GIVES, menu_leaving
	lda borrowed
	clc
	adc borrowed_colours
	cmp moved
	beq :+
	lda #0
	sta borrowed
	sta borrowed_colours
:
	PUT 0, moved
	rts

; frozen_cover: hide the noted sprites behind the rectangle cover_..., or show them again. In: A = FROZEN_HIDDEN or 0. Changes A, X, u_a.
frozen_cover:
	sta <u_a
	ldx #0
@sprite:
	txa
	cmp frozen_end
	beq @done
	lda f:MENU_SPRITES,x
	bpl :+
	lda cover_x0
	bne @next
:
	cmp cover_x0
	bcc @next
	clc
	adc #15
	cmp cover_x1
	bcs @next
	lda f:MENU_SPRITES + 2,x
	and #$00FF
	cmp cover_y0
	bcc @next
	adc #14				; carry is set
	cmp cover_y1
	bcs @next
	lda f:MENU_SPRITES + 2,x
	and #$FFFF & ~FROZEN_HIDDEN
	ora <u_a
	sta f:MENU_SPRITES + 2,x
@next:
	txa
	clc
	adc #MENU_SPRITE_BYTES
	tax
	bra @sprite
@done:
	rts

; frozen_back: the screen has given back what it had borrowed: from this picture on all of the noted sprites are seen again.
; In: A = menu_leaving, which is LEAVES_GIVEN; it goes on to LEAVES_SEEN. Changes A, X.
frozen_back:
	inc
	sta menu_leaving
	ldx #0
@sprite:
	txa
	cmp frozen_end
	beq @done
	lda f:MENU_SPRITES + 2,x
	and #$FFFF & ~(FROZEN_HIDDEN | FROZEN_TAKEN)
	sta f:MENU_SPRITES + 2,x
	txa
	clc
	adc #MENU_SPRITE_BYTES
	tax
	bra @sprite
@done:
	rts

; frozen_draw: the noted sprites, each in its class (spr_who), but not those that are hidden or whose cells or palette are taken. The screen calls it
; behind its own sprites, which so stand in front. In the first picture after give_back it lets all of them be seen again.
; frozen_all: the same as Quote's (WHO_PLAYER), so the line manager leaves none out; without the look at menu_leaving.
; Changes: u_a, spr_who; frozen_draw also menu_leaving.
frozen_all:
	lda #WHO_PLAYER
	bra frozen_classes
frozen_draw:
	lda menu_leaving
	cmp #LEAVES_GIVEN
	bne :+
	jsr frozen_back
:
	lda #0
frozen_classes:
	sta <u_a
	ldx #0
@sprite:
	txa
	cmp frozen_end
	beq @done
	lda f:MENU_SPRITES + 2,x
	bit #FROZEN_HIDDEN | FROZEN_TAKEN
	bne @hidden
	phx
	pha
	lda <u_a
	bne :+
	lda 1,s
	xba
	and #WHO_CLASS | WHO_TURNS
:
	sta <spr_who
	lda 1,s
	and #$00FF
	cmp #240			; from 240 on it reaches in from above the screen
	bcc :+
	ora #$FF00
:
	tay
	lda f:MENU_SPRITES + 4,x
	pha
	lda f:MENU_SPRITES,x
	tax
	lda 3,s
	bmi @small
	pla
	jsl fsprite16
	bra @next
@small:
	pla
	jsl fsprite8
@next:
	pla
	plx
@hidden:
	txa
	clc
	adc #MENU_SPRITE_BYTES
	tax
	bra @sprite
@done:
	rts

; ---------------------------------------------------------------- layer 3

; menu_row: 32 entries of a table into a row of the map. In: X = address in MENU_BANK, A = row. The caller has waited (menu_rows_free).
menu_row:
	jsr map_touch
	xba				; * 64
	lsr
	lsr
	adc #UI_MAP
	tay
	lda #UI_MAP_ROW - 1
	phb
	mvn #MENU_BANK, #^BWRAM
	plb
	rts

; menu_rows_free: until the last packet's uploads have read the rows of the map, as in ui_end. For everybody who writes into them before that. Changes A.
menu_rows_free:
	lda sh_frames
	cmp sh_shown
	bne menu_rows_free
	rts

; menu_clear: empty rows of the map; they are sent with the others that are new. In: A = first, X = the one behind the last. Changes u_b.
menu_clear:
	stx <u_b
	pha
	jsr menu_rows_free
	pla
@row:
	cmp <u_b
	bcs @done
	jsr map_touch
	pha
	xba
	lsr
	lsr
	adc #UI_MAP
	tax
	ldy #32
	lda #NOTHING
@cell:
	sta f:BWRAM,x
	inx
	inx
	dey
	bne @cell
	pla
	inc
	bra @row
@done:
	rts

; menu_frame_rows: the frame of 244 points, with its ground, into the rows of the map. In: A = its first row, X = the row of its lower edge.
; Changes: u_c; with the options open also u_a, u_b, u_ptr (behind_frame, behind.s).
menu_frame_rows:
	stx <u_c
	pha
	ldx #.loword(menu_top)
	jsr menu_row
	pla
@side:
	inc
	cmp <u_c
	beq @bottom
	pha
	ldx #.loword(menu_side)
	jsr menu_row
	pla
	bra @side
@bottom:
	ldx #.loword(menu_bottom)
	jsr menu_row
	jsl behind_frame		; beside the options, with a boss's room behind them
	rts

; menu_colours: the two colours that change, when they have. In: A = weapon selector, X = item selector. While a screen is open,
; palette 2 is the frame's colour and these two; palette 4 is the first of them, white and the letters' shadow. The options have the explanations' letters in palette 3.
; When the packet has no room for the bytes nothing is sent, and the next call finds them changed still.
; Changes: u_a, u_ptr, colour_a, colour_b, sent_a, sent_b.
MENU_COLOURS	= 9			; first colour that is sent, of base_colours
COLOUR_BYTES	= 11 * 2
COLOUR_BYTES_BOX = 19 * 2		; with palette 5, the question's, and 6, the text box's darker teeth (frame_colours): so the list and a box that is there come with one transfer
menu_colours:
	sta colour_a
	txa
	sta colour_b
	cmp sent_b
	bne @send
	lda colour_a
	cmp sent_a
	bne @send
@done:
	rts
@send:
	ROOM_OR 2, COLOUR_BYTES_BOX + 6, @done
	; a framed box over the list of items has two palettes more
	ldy #COLOUR_BYTES
	lda menu_on
	cmp #SCREEN_ITEMS
	bne :+
	lda box_border
	beq :+
	ldy #COLOUR_BYTES_BOX
:
	sty <u_a
	tya
	jsl farena_take
	bcs @done
	phx
	stx <u_ptr
	cpy #COLOUR_BYTES_BOX
	bne :+
	jsr @box
	lda f:water_here
	cmp #HERE_BEHIND
	bne :+
	jsl behind_box			; the room's picture has palette 6 behind the list
:
	ldy #COLOUR_BYTES
	ldx #0
@copy:
	lda f:base_colours,x
	phx
	ldx <u_ptr
	sta f:BWRAM,x
	inx
	inx
	stx <u_ptr
	plx
	inx
	inx
	dey
	dey
	bne @copy
	; the two that change, over their places in the copy
	lda 1,s
	tax
	lda colour_a
	sta f:BWRAM + (10 - MENU_COLOURS) * 2,x
	sta f:BWRAM + (17 - MENU_COLOURS) * 2,x
	lda colour_b
	sta f:BWRAM + (11 - MENU_COLOURS) * 2,x
	lda menu_on			; as long as its labels move, palette 3 is this colour, white and the shadow for the list of items: nobody asks yet
	cmp #SCREEN_OPTIONS
	beq @options
	cmp #SCREEN_ITEMS
	bne @packet
	lda f:items_slide
	cmp #SLIDE_TO
	beq @packet
	lda colour_b
	sta f:BWRAM + (13 - MENU_COLOURS) * 2,x
	lda f:base_colours + (18 - MENU_COLOURS) * 2
	sta f:BWRAM + (14 - MENU_COLOURS) * 2,x
	bra @shadow
@options:	; nobody asks there: palette 3 has the letters of the explanations
	lda f:base_colours
	sta f:BWRAM + (13 - MENU_COLOURS) * 2,x
	lda #PAGE_LIGHT
	sta f:BWRAM + (14 - MENU_COLOURS) * 2,x
@shadow:
	lda f:base_colours + (19 - MENU_COLOURS) * 2
	sta f:BWRAM + (15 - MENU_COLOURS) * 2,x
@packet:
	pla
	sta <up_src
	lda #^BWRAM
	sta <up_bank
	lda #MENU_COLOURS
	sta <up_dest
	lda <u_a
	sta <up_size
	lda #UP_CGRAM
	jsl fupload
	lda colour_a
	sta sent_a
	lda colour_b
	sta sent_b
	rts
@box:	; X = where: palettes 5 and 6
	lda f:question_colours + 6
	sta f:BWRAM + (21 - MENU_COLOURS) * 2,x
	lda f:question_colours + 8
	sta f:BWRAM + (22 - MENU_COLOURS) * 2,x
	lda f:question_colours + 10
	sta f:BWRAM + (23 - MENU_COLOURS) * 2,x
	lda f:question_colours + 12
	sta f:BWRAM + (25 - MENU_COLOURS) * 2,x
	lda f:question_colours + 14
	sta f:BWRAM + (26 - MENU_COLOURS) * 2,x
	lda f:question_colours + 16
	sta f:BWRAM + (27 - MENU_COLOURS) * 2,x
	lda #0
	sta f:BWRAM + (20 - MENU_COLOURS) * 2,x
	sta f:BWRAM + (24 - MENU_COLOURS) * 2,x
	rts
.import ui_palettes, question_colours

; menu_number: digits from right to left, without leading zeroes, at most four. In: A = number, X = place of the last digit in bank $40,
; Y = table of digits (map entries) in MENU_BANK. It neither waits (menu_rows_free) nor says that the row is new (map_touch): the caller does both.
; Changes u_a, u_b, u_ptr.
menu_number:
	cmp #10000
	bcc :+
	lda #9999
:
	sty <u_ptr
	ldy #MENU_BANK
	sty <u_ptr + 2
	stx <u_b
@digit:
	ldx #1
	stx MCNT
	sta MA
	ldx #10
	stx MB
	nop
	bra :+				; the divider takes five cycles
:
	lda MR
	sta <u_a
	lda MR_HIGH			; the remainder
	asl
	tay
	lda [<u_ptr],y
	ldx <u_b
	sta f:BWRAM,x
	dex
	dex
	stx <u_b
	lda <u_a
	bne @digit
	stz MCNT			; the engine and Quote multiply without setting the unit: it is always left at 0 (src/engine/memory.inc)
	rts

; hand: the hand that points at a line of a list: 2 by 2 cells of the map, and both rows are sent. In: A = row, X = column. Changes A, X, u_a.
hand:
	pha
	jsr map_touch
	inc
	jsr map_touch
	pla
	xba				; * 64
	lsr
	lsr
	sta <u_a
	txa
	asl
	adc <u_a
	adc #UI_MAP
	tax
	lda f:menu_hand
	sta f:BWRAM,x
	lda f:menu_hand + 2
	sta f:BWRAM + 2,x
	lda f:menu_hand + 4
	sta f:BWRAM + UI_MAP_ROW,x
	lda f:menu_hand + 6
	sta f:BWRAM + UI_MAP_ROW + 2,x
	rts

; no_hand: takes it away again, and leaves the frame's ground there. In, Changes: as hand.
no_hand:
	pha
	jsr map_touch
	inc
	jsr map_touch
	pla
	xba
	lsr
	lsr
	sta <u_a
	txa
	asl
	adc <u_a
	adc #UI_MAP
	tax
	lda #MENU_FILL
	sta f:BWRAM,x
	sta f:BWRAM + 2,x
	sta f:BWRAM + UI_MAP_ROW,x
	sta f:BWRAM + UI_MAP_ROW + 2,x
	rts

; ---------------------------------------------------------------- icons and items

; item_colours: the colours of icons and items, and the cell in the colour of the frame. The two borrowed palettes get the items' colours.
; Out:     carry clear = all are on their way; set = none is, for want of room: again in the next frame. The shots' cells may be saved already (lend).
; Changes: u_a, u_b, cells_lent.
item_colours:
	lda #LENT_PICTURE		; for the cell in the frame's colour
	jsr lend
	bcc :+
	lda f:cells_lent		; saved in this packet: then the new ones may follow in the same
	lsr
	bcc @full
:
	.assert LENT_PICTURE = 1, error
	ROOM_OR 5, 64 + 3 * 32 + 64, @full
	UPLOAD menu_icon_palette, UP_CGRAM, 128 + PAL_ICONS * 16, 32
	UPLOAD fill_cell, UP_VRAM, VRAM_OBJ_CHR + CELL_FILL * 16, 64
	UPLOAD fill_cell, UP_VRAM, VRAM_OBJ_CHR + (CELL_FILL + 16) * 16, 64
	lda borrowed_palettes
	jsr @palette
	lda #.loword(item_palettes)
	jsr @from
	lda borrowed_palettes + 2
	jsr @palette
	lda #.loword(item_palettes) + 32
	jsr @from
	clc
	rts
@full:
	sec
	rts
@palette:	; A = number of a sprite palette
	asl
	asl
	asl
	asl
	adc #128
	sta <up_dest
	rts
@from:
	sta <up_src
	lda #^item_palettes
	sta <up_bank
	lda #32
	sta <up_size
	lda #UP_CGRAM
	jsl fupload
	rts

; icon_send: a weapon's icon into one of the five cells. In: A = weapon, X = cell, 0-4. Out: carry set = no room, nothing happened. Changes A, X.
icon_send:
	xba				; * 128
	lsr
	clc
	adc #.loword(menu_icons)
	sta <up_src
	ROOM_OR 2, 128, no_room
	lda #^menu_icons
	sta <up_bank
	txa
	xba				; * 32: two tiles
	lsr
	lsr
	lsr
	clc
	adc #VRAM_OBJ_CHR + CELL_ICONS * 16
	sta <up_dest
	lda #64
	bra send_pair
; item_send: an item's picture into two cells side by side. In: A = item, X = first tile. Out, Changes: as icon_send.
item_send:
	xba				; * 256
	clc
	adc #.loword(menu_items)
	sta <up_src
	ROOM_OR 2, 256, no_room
	lda #^menu_items
	sta <up_bank
	txa
	asl
	asl
	asl
	asl
	adc #VRAM_OBJ_CHR
	sta <up_dest
	lda #128
.export send_pair
; send_pair: the two halves of a picture of 16 points' height: the second one follows the first in the ROM, and lies one row of tiles (256 words) lower
; in video memory.
; In:      A = bytes of each half, up_src, up_bank, up_dest = the upper one. The caller has looked for room for two jobs.
; Out:     carry set = refused.
; Changes: A, X.
send_pair:
	sta <up_size
	lda #UP_VRAM
	jsl fupload
	bcs no_room
	lda <up_src
	adc <up_size
	sta <up_src
	lda <up_dest
	adc #256
	sta <up_dest
	lda #UP_VRAM
	jsl fupload
	rts
no_room:
	sec
	rts

; item_attr: the palette of an item's picture, as sprites want it. In: A = item. Out: A = palette and priority. Changes X.
item_attr:
	tax
	lda f:item_palette,x
	and #$00FF
	cmp #ITEM_PALETTES
	bcs @jars
	asl
	tax
	lda borrowed_palettes,x
@palette:
	xba
	asl
	ora #3 << 12
	rts
@jars:	; a picture with a number of jars
	lda #PAL_BESIDE
	bra @palette

; ---------------------------------------------------------------- pages of text

; A page is a list of fields in MENU_BANK, see PAGE_FIELD in menu.inc. Each field that is due is drawn when this frame's buffer
; and packet have room for it, so a page appears within two or three frames.

; page_start: a new page of text: all of its fields are due. In: X = its list (PAGE ... PAGE_END) in MENU_BANK. Changes A, X.
page_start:
	txa
	sta page_fields
	ldx #PAGE_FIELDS - 2
	lda #$0101
:
	sta page_due,x
	dex
	dex
	bpl :-
	sta page_any
	rts

; page_touch: a field has changed: draw it again. In: A = its number in the list. Changes A, X.
page_touch:
	tax
	sep #$20
	.a8
	lda #1
	sta page_due,x
	rep #$20
	.a16
	sta page_any
	rts

; page_draw: draws the fields that are due, as many as fit into this frame. Once per frame, in the drawing part.
; Out:     carry clear = all are there; set = there is more to do.
; Changes: u_a to u_f, u_ptr, page_buffer, letter_base, letter_table, and what files_text or options_text writes for a text of the screen's own.
page_draw:
	lda page_any
	beq @done
	PUT UI_TEXT, page_buffer
	stz <u_f			; number of the field
@field:
	lda <u_f
	asl
	asl
	asl
	.assert FIELD_BYTES = 8, error
	adc page_fields
	tax
	lda f:MENU_LONG,x
	cmp #PAGE_LAST
	beq @end
	phx
	; only the fields that have changed
	ldx <u_f
	lda page_due,x
	plx
	and #$00FF
	beq @next
	lda <u_f
	pha
	jsr field_draw
	pla
	sta <u_f
	bcs @more
	tax
	; it is drawn
	sep #$20
	.a8
	lda #0
	sta page_due,x
	rep #$20
	.a16
@next:
	inc <u_f
	bra @field
@end:
	lda #0
	sta page_any
@done:
	clc
@more:
	rts

; page_map: the map entries of all fields that are there, after something else was drawn over them. A field that is still due gets its entries together
; with its letters. Changes u_c, u_d, u_f.
page_map:
	lda page_fields
	beq @done
	tax
	ldy #0
@field:
	lda f:MENU_LONG,x
	cmp #PAGE_LAST
	beq @done
	stx <u_c
	tyx
	lda page_due,x
	and #$00FF
	bne :+
	phy
	jsr field_map
	ply
:
	iny
	lda <u_c
	clc
	adc #FIELD_BYTES
	tax
	bra @field
@done:
	rts

; field_map: the map entries of a field: its tiles stand in pairs, the upper one and the lower one. In: u_c = field, its place in MENU_BANK. Changes
; u_d, u_f.
field_map:
	ldx <u_c
	lda f:MENU_LONG + FIELD_COLUMNS,x
	and #$00FF
	sta <u_d
	lda f:MENU_LONG + FIELD_TILES,x
	and #$00FF
	asl
	adc #TILE_FREE | FRONT
	sta <u_f
	lda f:MENU_LONG + FIELD_X,x
	and #$FF00
	bpl :+
	.assert FIELD_REPRISE = $8000, error
	jsr reprise_plays
	lda #0
	bcs :+
	lda #FIELD_GREY
:
	clc
	adc <u_f
	sta <u_f
	lda f:MENU_LONG + FIELD_PLACE,x
	pha
	asl				; row
	asl
	xba
	and #$003F
	jsr map_touch
	inc
	jsr map_touch
	pla
	clc
	adc #UI_MAP
	tax
	lda <u_f
	ldy <u_d
@cell:
	sta f:BWRAM,x
	inc
	sta f:BWRAM + UI_MAP_ROW,x
	inc
	inx
	inx
	dey
	bne @cell
	rts

; field_draw: one field into the bitmap, its tiles into the packet, its entries into the map. A text of 0 bytes makes an empty field.
; In:      X = field, its place in MENU_BANK; page_buffer = the free place in the bitmap.
; Out:     carry clear = done; set = no room, then nothing has happened. Only the packet's bytes are asked for, not its list: fupload's answer is not
;          looked at.
; Changes: as page_draw.
PAGE_COLUMNS	= 64			; most in one frame, about 85 letters: half of the SA-1's time
field_draw:
	stx <u_c
	lda f:MENU_LONG + FIELD_COLUMNS,x
	and #$00FF
	sta <u_d
	xba				; * 32
	lsr
	lsr
	lsr
	sta <u_e			; bytes
	lda pause_state
	bne @arena			; the bitmaps belong to the text box or the credits behind the pause
	lda <u_e
	adc page_buffer
	cmp #UI_TEXT + PAGE_COLUMNS * 32 + 1
	bcs @full
	lda <u_e
	adc #JOB_COST
	cmp <up_left
	bcc @bitmap
@full:
	sec
	rts
@arena:
	lda <u_e
	adc #JOB_COST
	cmp <up_left
	bcs @full
	lda <u_e
	jsl farena_take
	bcs @full
	txa
	sta page_buffer
@bitmap:
	; An empty line in the colour of the frame
	lda page_buffer
	tax
	ldy <u_e
	lda #$00FF
:
	sta f:BWRAM,x
	inx
	inx
	dey
	dey
	bne :-
	; Its tiles
	lda page_buffer
	sta <up_src
	lda #^BWRAM
	sta <up_bank
	ldx <u_c
	lda f:MENU_LONG + FIELD_TILES,x
	and #$00FF
	asl
	adc #TILE_FREE
	asl
	asl
	asl
	adc #VRAM_BG3_CHR
	sta <up_dest
	lda <u_e
	sta <up_size
	lda #UP_VRAM
	jsl fupload
	jsr field_map
	; Its letters: where they go, and behind them the place for the next field
	lda page_buffer
	sta letter_base
	stz letter_table
	clc
	adc <u_e
	sta page_buffer
	ldx <u_c
	lda f:MENU_LONG + FIELD_X,x
	and #$00FF
	pha				; a text of the host's, a room's name, may use the scratch page
	lda f:MENU_LONG + FIELD_TEXT,x
	cmp #TEXT_OWN
	bcc :+
	and #$00FF
	jsr @changing			; X = address, A = bank
	stx <u_c
	sta <u_d
	bra @letters
:
	sta <u_c
	lda #MENU_BANK
	sta <u_d
@letters:				; u_c, u_d: long pointer to the text
	pla
	sta <u_f
	ldy #0
@letter:
	lda [<u_c],y
	and #$00FF
	cmp #CODES
	bcc @done
	phy
	ldx <u_f
	jsr letter_put
	lda <u_f
	clc
	adc #6
	sta <u_f
	ply
	iny
	bra @letter
@done:
	clc
	rts
@changing:	; a text that the open screen makes. In: A = number. It may change u_a, u_b, u_ptr
	ldx menu_on
	cpx #SCREEN_OPTIONS
	beq :+
	jmp files_text
:
	jmp options_text
.import files_text, options_text

