; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; SUPER over the name on the title: a word of sprites behind the title's letters, in 16 looks. convert/super.py has the letters, four pictures and eight palettes.
; And the part of the options' page "Title Screen" that shows it: its boxes, its grey lines and the window with the word.
; The rule for all routines (registers, D, DB, "Changes") stands at the head of menu.inc.
; Here the routines of others are called far, and those that others call end in RTL: the code lies in the bank of the tables (MENU_DATA).
.include "menu.inc"
.import set_block : far
.export super_is, super_kept, super_open

; Where it lies and stands. Offsets in place_...
ON_TITLE	= 0			; cells and palette that nobody has there
OVER_ROOM	= 2			; cells 8 to 18, the upper halves of 19 to 23, and palette 7. The shots use some of them, so they are lent
ROOM_TILE	= 32
ROOM_PALETTE	= 7

ROW_WINDOW	= 18			; the page's window: rows of layer 3, and
COL_WINDOW	= 5
ROW_WORD	= ROW_WINDOW + 1	; ... the word's cells in it, in the middle
COL_WORD	= 7
.assert (COL_WORD - COL_WINDOW) * 2 + SUPER_COLS = WINDOW_COLS && 2 + SUPER_ROWS = WINDOW_ROWS, error, "the word is not in the middle"
ROW_SUPER	= 6			; rows of the page: options.s
.import options_super : far, options_step_rows : far
.assert options_super = ROW_SUPER .and options_step_rows = 2, lderror, "super.s and options.s: the row of SUPER on the page, and its boxes in every second row below"
COL_BOX		= 8
BOXES		= 3
.assert FREE_SUPER + SUPER_BYTES <= FREE_MEMORY_END, error, "SUPER's unpacked picture"
COLS_GREY	= 20			; so many columns from COL_BOX - 2 on can be grey
PALETTE_BITS	= 7 << 10
GREY		= FIELD_GREY		; palette 2 while the page is open

.segment UI_CODE
.a16
.i16
; fmap_touch: map_touch for the rest of this file, which stands in the bank of the tables. In: A = row. Keeps A, X, Y.
fmap_touch:
	jsr map_touch
	rtl

.segment MENU_DATA
.a16
.i16

; super_look: how does the title show SUPER? Keeps X, Y. Out: A = 0, zero flag set: it is not shown; else 1 + bit 0 gradient, 1 red, 2 outline, 3
; shadow. The first three are its palette, the last two its picture.
super_look:
	lda set_title_plain
	bne @none			; the original's title stays as it is
	lda set_super
	cmp #SUPER_OFF
	bcs @none
	lda set_super_shadow
	asl
	ora set_super_outline
	asl
	ora set_super
	asl
	ora set_super_gradient
	inc
	rtl
@none:
	lda #0
	rtl

place_tiles:	.word VRAM_OBJ_CHR + SUPER_TILE * 16, VRAM_OBJ_CHR + ROOM_TILE * 16
place_colours:	.word 128 + SUPER_PALETTE * 16, 128 + ROOM_PALETTE * 16
filled_at:	.word .loword(super_pictures_filled), .loword(super_pictures_filled) + SUPER_BYTES, .loword(super_pictures_filled) + SUPER_BYTES * 2, .loword(super_pictures_filled) + SUPER_BYTES * 3
place_sprite:	.word SUPER_TILE | SUPER_PALETTE << 9 | 3 << 12, ROOM_TILE | ROOM_PALETTE << 9 | 3 << 12

; send: picture and colours, both in one packet. In: A = look (super_look), X = ON_TITLE or OVER_ROOM. Out: carry set = no room, nothing happened.
; Changes u_a, u_j, u_k.
; The title's pictures are packed (unpack.s). The others are not: over a room only the packet itself would have a place for them, and it can be full when the page "Title Screen" opens.
send:
	dec
	sta <u_a
	ROOM_OR 2, SUPER_BYTES + 32, @full
	phx
	lda <u_a
	lsr
	and #3 << 1
	cpx #ON_TITLE
	bne @over_room
	tax
	lda f:super_pictures_at,x
	tax
	ldy #.loword(FREE_SUPER)
	jsl unpack_free
	lda #.loword(FREE_SUPER)
	ldy #^FREE_SUPER
	bra @there
@over_room:				; without the sky the clear points have the frame's colour
	tax
	lda f:filled_at,x
	ldy #^super_pictures_filled
@there:
	sta <up_src
	sty <up_bank
	; the tiles, then the palette: the lower three bits of u_a are its number
	lda 1,s
	tax
	lda f:place_tiles,x
	sta <up_dest
	lda #SUPER_BYTES
	sta <up_size
	lda #UP_VRAM
	jsl fupload
	plx
	lda f:place_colours,x
	sta <up_dest
	lda <u_a
	and #7
	asl
	asl
	asl
	asl
	asl
	adc #.loword(super_colours)
	sta <up_src
	lda #MENU_BANK
	sta <up_bank
	lda #32
	sta <up_size
	lda #UP_CGRAM
	jsl fupload
	clc
	rts
@full:
	sec
	rts

; sprites: the word itself, all of its sprites. In: X = ON_TITLE or OVER_ROOM, A, Y = its corner. Changes u_a to u_e.
sprites:
	sta <u_c
	sty <u_d
	lda f:place_sprite,x
	sta <u_a
	ldx #.loword(super_places_end - super_places) - 4
@sprite:
	phx
	lda f:super_places + 2,x
	sta <u_e			; tile, size
	and #$00FF
	clc
	adc <u_a
	pha
	lda f:super_places,x
	sta <u_b
	xba
	and #$00FF
	clc
	adc <u_d
	tay
	lda <u_b
	and #$00FF
	clc
	adc <u_c
	tax
	lda <u_e
	cmp #1 << 8
	pla
	bcs @small
	jsl fsprite16
	bra @next
@small:
	jsl fsprite8
@next:
	plx
	dex
	dex
	dex
	dex
	bpl @sprite
	rts

; ---------------------------------------------------------------- the title

; super_send: whenever the title opens or comes back: the other screens have written over it. Out: carry set = no room, try again. Changes u_a, u_j,
; u_k.
super_send:
	jsl super_look
	beq @off
	ldx #ON_TITLE
	jsr send
	rtl
@off:
	clc
	rtl

; super_sprites: the word over the title's name, in each frame that shows it. Changes u_a to u_e.
super_sprites:
	jsl super_look
	beq @off
	ldx #ON_TITLE
	lda #SUPER_X
	ldy #SUPER_Y
	jsr sprites
@off:
	rtl

; ---------------------------------------------------------------- the options' page. Behind the title the word stands in a hole of the frame, before the sky. Over a room it has the
; frame's colour around it, in holes of its own size, and its cells and colours are the room's again when the page closes.

; super_page: the page opens: its window and tiles, in the packet that brings the rest of its frame. The word itself comes with super_page_draw. Changes
; u_a.
super_page:
	UPLOAD page_tiles, UP_VRAM, VRAM_BG3_CHR + PAGE_TILE * 8, PAGE_TILES * 16
	ldy #0
	jsr behind
	bcs :+
	ldy #.loword(page_window_filled - page_window)
:
	; the window's cells into the map: with points without colour for the sky, or filled
	lda #ROW_WINDOW
@row:
	jsl fmap_touch
	pha
	jsr row_place
	lda #WINDOW_COLS
	sta <u_a
@cell:
	phx
	tyx
	lda f:page_window,x
	plx
	sta f:BWRAM + COL_WINDOW * 2,x
	inx
	inx
	iny
	iny
	dec <u_a
	bne @cell
	pla
	inc
	cmp #ROW_WINDOW + WINDOW_ROWS
	bne @row
	lda #0
	sta super_is
	sta super_kept
	sta super_open
	rtl

; behind: what is behind the page? Out: carry set = the title's sky, clear = a room. Changes A.
behind:
	lda menu_alone
	dec
	beq :+
	clc
	rts
:
	sec
	rts

; row_place: In: A = row of the map. Out: X = its place in bank $40. Changes A. Keeps Y.
row_place:
	xba				; * 64
	lsr
	lsr
	clc
	adc #UI_MAP
	tax
	rts

; super_page_draw: once in each frame of the open page, after its texts are drawn. In: carry set = some of them were: they are white then.
; A look that has changed is sent. Over a room each frame does one thing: first the room's cells are saved, then the word is sent, and when its sprites
; are in the picture its holes open. The way back is the same the other way round (super_page_close).
; Changes: u_a to u_d, u_j, u_k, super_is, super_kept, super_open.
super_page_draw:
	bcc :+
	jsr lines
:
	jsl super_look
	pha
	jsr behind
	ldx #ON_TITLE
	bcs @place
	ldx #OVER_ROOM
	lda super_kept
	bne @place
	lda 1,s				; nothing to show: then nothing is lent
	beq @done
	jsr keep
	bra @done
@place:
	lda 1,s
	cmp super_is
	beq @same
	cmp #0
	bne @new
	sta super_is
	jsr close
	bra @done
@new:
	jsr send			; without room the old one stays for one more frame
	bcs @done
	lda 1,s
	sta super_is
	bra @done
@same:	; its sprites are in this picture
	jsr behind
	bcs @done
	lda super_is
	beq @done
	jsr open
@done:
	pla
	jsr others
	rtl

; super_page_close: before the page goes: the holes close, then the room gets its cells back. Out: carry set = not yet, again in the next frame. Changes
; u_a.
super_page_close:
	lda super_kept
	beq @gone
	lda super_open
	beq @back
	lda #0
	sta super_is
	jsr close
	jsr others
@wait:
	sec
	rtl
@back:
	ROOM_OR 2, SUPER_BYTES + 32, @wait
	ldy #0
	jsr lent
	lda f:cells_lent
	and #.loword(~LENT_WORD)
	sta f:cells_lent
	lda #0
	sta super_kept
@gone:
	lda #0
	sta super_is
	clc
	rtl

; super_page_sprites: the word in its window, in each frame of the open page once it is sent. Changes u_a to u_e.
super_page_sprites:
	lda super_is
	beq @none
	jsr behind
	ldx #ON_TITLE
	bcs :+
	ldx #OVER_ROOM
:
	lda #COL_WORD * 8
	ldy #ROW_WORD * 8
	jsr sprites
@none:
	rtl

; keep: save what the room has there, in the cells from 8 on and in palette 7. Without room in the packet nothing happens, and the next frame tries
; again. Changes super_kept and cells_lent when it is done.
keep:
	ROOM_OR 2, SUPER_BYTES + 32 + 2 * SAVE_COST, @full
	ldy #2
	jsr lent
	lda <up_left			; saving takes the main CPU longer
	sec
	sbc #2 * SAVE_COST
	sta <up_left
	PUT 1, super_kept
	lda f:cells_lent		; the shots' loader leaves its cells alone meanwhile, also when the word makes more than 128 sprites of a full room's
	ora #LENT_WORD
	sta f:cells_lent
@full:
	rts

; lent: its two jobs, the picture's and the colours'; the packet has room. In: Y = 0 back, 2 save. Changes A, X.
lent:
	phy
	lda #.loword(KEEP_SUPER)
	sta <up_src
	lda #^KEEP_SUPER
	sta <up_bank
	lda #VRAM_OBJ_CHR + ROOM_TILE * 16
	sta <up_dest
	lda #SUPER_BYTES
	sta <up_size
	tyx
	lda f:@tiles,x
	jsl fupload
	lda #.loword(KEEP_SUPER) + SUPER_BYTES
	sta <up_src
	lda #^KEEP_SUPER
	sta <up_bank
	lda #128 + ROOM_PALETTE * 16
	sta <up_dest
	lda #32
	sta <up_size
	plx
	lda f:@colours,x
	jsl fupload
	rts
@tiles:		.word UP_VRAM, UP_SAVE_VRAM
@colours:	.word UP_CGRAM, UP_SAVE_CGRAM

; open, close: the holes for the word over a room: cells of layer 3 in which nothing stands, or the frame's ground again. Both do nothing when it is so
; already. They change u_a, super_open.
open:
	lda super_open
	bne holes_done
	PUT 1, super_open
	lda #NOTHING
	bra holes
close:
	lda super_open
	beq holes_done
	lda #0
	sta super_open
	lda #MENU_FILL
holes:
	sta <u_a
	lda #ROW_WORD
@row:
	jsl fmap_touch
	pha
	jsr row_place
	ldy #SUPER_COLS
	lda <u_a
:
	sta f:BWRAM + COL_WORD * 2,x
	inx
	inx
	dey
	bne :-
	pla
	inc
	cmp #ROW_WORD + SUPER_ROWS
	bne @row
holes_done:
	rts

; others: a sprite of the room whose picture is lent does not show meanwhile. Nearly all of them stand behind the frame anyway. The packet has its sprites already.
FIRST_LENT	= ROOM_TILE
LAST_LENT	= ROOM_TILE + 63		; a cell has two rows of tiles
others:
	lda super_kept
	beq @done
	ldx <pkt_base
	ldy #128
@sprite:
	lda f:BWRAM + 2,x
	and #$0FFF
	cmp #ROOM_PALETTE << 9		; the word: nothing else has this palette while a screen is open
	bcs @next
	and #$01FF
	cmp #FIRST_LENT
	bcc @next
	cmp #LAST_LENT + 1
	bcs @next
	lda f:BWRAM,x
	and #$00FF
	ora #(SCREEN_H + 16) << 8		; below the picture
	sta f:BWRAM,x
@next:
	inx
	inx
	inx
	inx
	dey
	bne @sprite
@done:
	rts

; lines: the boxes, and which lines are grey: with the original's background all from SUPER on, with SUPER Off the boxes.
; Changes u_a to u_d.
lines:
	lda #ROW_SUPER + 2
	sta <u_c
	ldx #0
@box:
	phx
	lda f:@ticks,x
	tax
	lda set_block,x
	beq :+
	lda #8
:
	tay				; the ticked one follows the empty one
	lda <u_c
	jsl fmap_touch
	inc
	jsl fmap_touch
	dec
	jsr row_place
	phx
	tyx
	; the box is two by two cells
	lda f:page_boxes,x
	sta <u_a
	lda f:page_boxes + 2,x
	sta <u_b
	lda f:page_boxes + 4,x
	sta <u_d
	lda f:page_boxes + 6,x
	plx
	sta f:BWRAM + UI_MAP_ROW + COL_BOX * 2 + 2,x
	lda <u_d
	sta f:BWRAM + UI_MAP_ROW + COL_BOX * 2,x
	lda <u_b
	sta f:BWRAM + COL_BOX * 2 + 2,x
	lda <u_a
	sta f:BWRAM + COL_BOX * 2,x
	inc <u_c
	inc <u_c
	plx
	inx
	inx
	cpx #BOXES * 2
	bne @box
	lda set_title_plain
	tax				; not 0: grey
	lda #ROW_SUPER
	jsr grey_rows
	jsl super_look
	ldx #0
	cmp #1
	bcs :+
	inx
:
	lda #ROW_SUPER + 2
	jsr grey_rows
	lda #ROW_SUPER + 4
	jsr grey_rows
	lda #ROW_SUPER + 6
	jsr grey_rows
	rts
@ticks:	.word .loword(set_super_gradient - set_block), .loword(set_super_shadow - set_block), .loword(set_super_outline - set_block)

; grey_rows: a line of a page, white or grey. In: A = the first of its two rows; X = 0: white. Keeps X. Changes u_a.
.export fgrey_rows : far
fgrey_rows:
	jsr grey_rows
	rtl
grey_rows:
	stz <u_a
	cpx #0
	beq :+
	ldy #GREY
	sty <u_a
:
	jsl fmap_touch
	inc
	jsl fmap_touch
	dec
	phx
	jsr row_place
	ldy #COLS_GREY
@cell:
	lda f:BWRAM + (COL_BOX - 2) * 2,x
	and #.loword(~PALETTE_BITS)
	ora <u_a
	sta f:BWRAM + (COL_BOX - 2) * 2,x
	lda f:BWRAM + UI_MAP_ROW + (COL_BOX - 2) * 2,x
	and #.loword(~PALETTE_BITS)
	ora <u_a
	sta f:BWRAM + UI_MAP_ROW + (COL_BOX - 2) * 2,x
	inx
	inx
	dey
	bne @cell
	plx
	rts
