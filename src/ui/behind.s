; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What of the room lies on the text layer. Most of the file is about a boss who has layer 2 for himself: then the room's own picture behind him
; lies on layer 3, on his lines, and only in rows in which the interface has nothing. This file sends its rows of the map in the right palettes,
; gives it its colours line by line, says which rows are free (water_rows, for the Core's water, too), and lets it go on beside everything that
; stands over it: the pause's window, the list of items, the map, the options. The rest is the table of regions for the pause (window_regions,
; behind_back).
; The other files' calls come far and end in RTL: this code lies in the bank of the interface's tables (CODE7), to spare that of the interface's
; code. The inner routines end in RTS. All other rules: ui.inc.
;
; Names that come again: "his lines" are behind_from to behind_to, the lines of the screen on which the boss stands in this frame. water_here =
; HERE_BEHIND: there is such a picture. behind_colours points to the room's record, behind_bits is the mode in which its map is in video memory now.
.include "menu.inc"
.include "snes.inc"
.include "colour.inc"
.export behind_frame, behind_list, behind_text, behind_beside, behind_edge, behind_map_place, behind_returns, behind_back, behind_window, behind_box, behind_first, behind_screen, behind_sent, behind_wanted, six_back, water_rows, beside, window_regions
.import water_here : far, water_lost : far, water_shown : far, rows_known : far, rows_ours : far, rows_due : far, behind_colours : far, behind_from : far, behind_to : far, behind_bits : far, behind_six : far, items_held : far, saving_word_row : far, name_left : abs
.import ui_palettes, question_colours
.import flash_left : abs, star_state : abs, colour_white : far
.import back_water : abs, bg2_x : abs, bg2_y : abs
.import behind_lines : abs
.import pause_state : far, pause_screen : far
.import map_x : far, map_y : far, map_middle_x : far, map_middle_y : far, map_rows : far, map_h : far	; minimap.s
.import bars_lines : far, bars_boss : far, boss_lines : far	; over.s
.import pause_row : far, pause_down : far, pause_left : far, pause_plain : far

.segment "BWREST2" : far
light_of:	.res 2			; whose tables these are: address of the room's record + mode. 0 = nobody's
light_rows:	.res 2			; $FFFF, or 0
light_table:	.res 4			; address with a gradient, and without
light_bank:	.res 4			; and the bank

.segment "CODE7"
.a16
.i16
; Layer 3 shows the picture in two palettes, and on each line HDMA channel 3 gives one of their six colours the value that this line needs: src/bosses/wall.py has made the tables, and
; behind_light says which one. Who else needs one of the two gets it, and the picture shows all its tiles in the other one so long. A mode is the place of its map in the record; its
; tables are behind each other in the same order (wall.py, PLACES).
MODE_USUAL	= 0			; palettes 4 and 6
MODE_ALONE	= 128			; 4: words without a box, the room's name, "Saving", the map have 6
MODE_LIST	= 256			; 6 and 5: the list of items has 4
MODE_ASKED	= 384			; 6: ... and its question 5, or the display, which stands until the list comes
.assert BEHIND_TABLES = 2 && BEHIND_MAP = BEHIND_TABLES + 4 * 8, error

; behind_wanted: behind_dress for the mode of the game's own frame. That is also what stands behind a pause over the list or the map: there it is already the one that these need, or the window's cells
; would have the wrong colours in the pictures in which layer 3 comes back below it.
; Out, changes: as behind_dress.
behind_wanted:
	lda pause_state
	bne @pause
@game:
	lda name_left
	ora saving_word_row
	bne @alone
	lda box_on
	beq @usual
	lda box_border
	bne @usual
@alone:
	lda #MODE_ALONE
	bra behind_dress
@pause:
	lda pause_screen
	cmp #SCREEN_MAP
	beq @alone
	cmp #SCREEN_ITEMS
	bne @game
	lda #MODE_ASKED
	bra behind_dress
@usual:
	lda #MODE_USUAL
	; falls through

; behind_dress: the picture's rows of the map for a mode. MODE_ALONE does without palette 6, which gets its own colours back.
; In:      A = MODE_....
; Out:     carry set = no room in this packet: ask again in the next frame.
; Changes: A, X, Y, u_a, u_ptr, behind_bits, behind_six, light_of. Queues, when it is another mode than before.
ROWS_BYTES	= 8 * UI_MAP_ROW
behind_dress:
	cmp behind_bits
	bne :+
	cmp #MODE_ALONE
	beq six_back
	clc
	rtl
:
	sta <u_a
	ROOM_OR 2, ROWS_BYTES + 6, @full
	lda #ROWS_BYTES
	jsl farena_take
	bcc :+
@full:
	sec
	rtl
:
	stx <up_src
	lda behind_colours
	clc
	adc #BEHIND_MAP
	adc <u_a
	sta <u_ptr
	lda behind_colours + 2
	sta <u_ptr + 2
	ldy #0
@entry:	; a row of the picture is 8 entries, one of the map four times that
	lda [<u_ptr],y
	.repeat 4, i
	sta f:BWRAM + i * 16,x
	.endrepeat
	inx
	inx
	iny
	iny
	tya
	and #15
	bne @entry
	txa
	clc
	adc #UI_MAP_ROW - 16
	tax
	cpy #8 * 16
	bne @entry
	lda #^BWRAM
	sta <up_bank
	lda #VRAM_BG3_MAP + ROW_EMPTY * 32
	sta <up_dest
	lda #ROWS_BYTES
	sta <up_size
	lda #UP_VRAM
	jsl fupload
	lda <u_a
	sta behind_bits
	cmp #MODE_ALONE
	beq six_back
	clc
	rtl

; six_back: palette 6 has its own colours, if the picture has had it since the last time.
; Out:     carry set = no room in this packet.
; Changes: A, X, behind_six, light_of. Queues.
six_back:
	lda behind_six
	bne :+
	clc
	rtl
:
	lda #.loword(ui_palettes) + (6 * 4 + 1) * 2
	sta <up_src
	lda #^ui_palettes
	sta <up_bank
	lda #6 * 4 + 1
	jsl three_colours
	bcs :+
	lda #0
	sta behind_six
	sta light_of			; when the picture is seen again it has it again
:
	rtl

; three_colours: three colours into layer 3's palettes.
; In:      up_src, up_bank = where they are, A = place of the first one (palette * 4 + 1).
; Out:     carry set = no room in this packet.
; Changes: A, X. Keeps Y. Queues.
three_colours:
	sta <up_dest
	lda #6
	sta <up_size
	lda #UP_CGRAM
	jsl fupload
	rtl

; behind_box: the list's colours with a text box go out in one piece (menu_colours, X = where). What is palette 6 there is the picture's, and the box's darker teeth go to palette 7: the boss's
; bar is away as long. Changes A. Keeps X, Y, u_ptr. Queues.
behind_box:
	phx
	lda #.loword(question_colours) + 12
	sta <up_src
	lda #^question_colours
	sta <up_bank
	lda #7 * 4 + 1
	jsl three_colours
	plx
	rtl

; behind_first: once per frame while a screen is open, before it draws anything: the picture's rows get their other palettes before the list of items or the map has theirs, or the
; list's own pictures fill the packets for some frames and the picture is gone so long. All other screens have palette 6 for themselves.
; Changes: A, X, Y, u_a, u_ptr, behind_bits, behind_six, light_of. Queues.
behind_first:
	lda water_here
	cmp #HERE_BEHIND
	bne @done			; no picture is there
	lda menu_on
	cmp #SCREEN_BLANK		; the pause over one of the two, until that has closed
	beq @done
	cmp #SCREEN_MAP
	beq @map
	cmp #SCREEN_OPTIONS		; the options have palettes 0 to 3 only: the picture keeps what it has
	beq @done
	cmp #SCREEN_ITEMS
	bne six_back
	lda prompt_on
	ora picture_on
	ora items_held			; the game's display still stands
	ora pause_state			; ... or stands again
	beq :+
	lda #MODE_ASKED
	jmp behind_dress
:	lda #MODE_LIST
	jmp behind_dress
@map:
	lda #MODE_ALONE
	jmp behind_dress
@done:
	rtl

; behind_light: in each frame that shows the picture: channel 3 gets the table of its colours. The one that the usual mode needs lies in work RAM behind the gradient's (colour_room), all others
; are read from the ROM. colour_frame has been there, so the packet says whether there is a gradient. No room with a boss on layer 2 and a picture has water that is tinted, and in a fade
; nobody calls this: nothing else wants the channel then (line_layers).
; Changes: A, X, Y, u_ptr, light_..., behind_six (1 when this mode has palette 6), and the packet's channel 3.
behind_light:
	lda behind_colours
	clc
	adc behind_bits
	cmp light_of
	beq @known
	jmp @other
@known:
	ldx <pkt_base
	lda f:BWRAM + PKT_FX + FX_STATE,x
	bit #$00FF
	beq @none			; the effects have not been there
	ora #FX_WALL << 8
	sta f:BWRAM + PKT_FX + FX_STATE,x
	lda bg2_y			; the table begins at the first line that shows: four bytes for each line above it
	and light_rows
	asl
	asl
	sta <u_ptr
	lda f:BWRAM + PKT_HDMA,x
	ora #HDMA_LAYERS_BIT
	sta f:BWRAM + PKT_HDMA,x
	and #CH_LINES
	beq @plain
	lda light_bank
	sta f:BWRAM + PKT_FX + FX_WALL_BANK,x
	lda light_table
	bra @there
@plain:
	lda light_bank + 2
	sta f:BWRAM + PKT_FX + FX_WALL_BANK,x
	lda light_table + 2
@there:
	clc
	adc <u_ptr
	sta f:BWRAM + PKT_HDMA_TABLES + (HDMA_LAYERS - HDMA_FIRST) * 2,x
@none:
	rtl
@other:	; another room or another mode: where its two tables are
	sta light_of
	lda behind_colours
	sta <u_ptr
	lda behind_colours + 2
	sta <u_ptr + 2
	lda [<u_ptr]
	sta light_rows			; 0 where the gradient hangs on the screen
	lda behind_bits
	cmp #MODE_ALONE
	beq @six
	lda #1
	sta behind_six
	lda behind_bits
	cmp #MODE_LIST
	bne @six
	ldy menu_on			; the list has gone just now, and the display has palette 5. The next frame asks again
	bne @six
	lda #0
	sta light_of
	lda #MODE_ASKED
@six:
	lsr				; 128 for a mode, and 8 bytes of the record
	lsr
	lsr
	lsr
	tay
	iny
	iny
	lda [<u_ptr],y
	sta light_table
	iny
	iny
	lda [<u_ptr],y
	sta light_bank
	iny
	iny
	lda [<u_ptr],y
	sta light_table + 2
	iny
	iny
	lda [<u_ptr],y
	sta light_bank + 2
	jmp @known

; behind_returns: layer 3 comes back with the colours that it had when the pause put it aside: also what the picture had left in palette 6.
; behind_back: ... and in the frames until all of it is there nothing else shows than the room's picture, on his lines.
; Out:     behind_back: carry set = it does, and the packet has a table of regions; clear = nothing may show.
; Changes: behind_returns: A, behind_six, light_of. behind_back: A, X, Y, u_a to u_h, u_ptr, light_....
ROW_NOTHING	= ROW_FREE			; three rows that are empty in all rooms but those with the Core's water, whose pattern goes on to the end of the map.
.assert ROW_NOTHING + 3 <= PAUSE_MAP_ROW, error
ROW_DRY		= ROW_PROMPT - 1		; There only this one is. (A map has its tiles in it when the room is higher than 80 blocks: rooms 46 and 47 have 16 and 30)
BACK_BYTES	= SCREEN_H / 8 * 5 + 14 * 5 + 1	; a row for each entry, eight for the display and the rest for a boss's bar and what it cuts; with the picture there are 42 entries at most
.assert BACK_BYTES >= (2 * (SCREEN_H / 24 + 1) + 2 * 5 + 8 + 4) * 5 + 1, error
behind_returns:
	lda water_here
	cmp #HERE_BEHIND
	bne :+
	sta behind_six
	lda #0
	sta light_of
:
	rtl
behind_back:
	lda water_here
	cmp #HERE_BEHIND
	bne no_picture
	lda behind_from
	cmp behind_to
	bcs no_picture
	lda #BACK_BYTES
	jsl farena_take
	bcs no_picture
	phx
	jsl behind_light
	lda 1,s
	tax
	jsr below
there:	; the table is whole, and its beginning on the stack
	lda #0
	sta f:BWRAM,x
	pla
	clc
	adc #PKT_WINDOW
	ldx <pkt_base
	sta f:BWRAM + PKT_HDMA_TABLES + (HDMA_BG3_SCROLL - HDMA_FIRST) * 2,x
	lda f:BWRAM + PKT_HDMA,x
	ora #HDMA_BG3_BIT
	sta f:BWRAM + PKT_HDMA,x
	sec
	rtl
no_picture:	; or no room for the table
	clc
	rtl

; behind_window: the same for the pause's window over a list or the map, while they come back below it: the window's lines are put into the table next (window_regions). Without a picture
; all lines show empty rows but those of the display and of a boss's bar.
; Changes: as behind_back.
behind_window:
	jsl behind_back
	bcs @done
	lda #BACK_BYTES
	jsl farena_take
	bcs @done
	phx
	lda #$FFFF			; no picture
	jsr below_from
	bra there
@done:
	rtl

; below: the table while a list or the map comes back below the pause: the display and a boss's bar stand until then, and the picture behind him is
; on his lines.
; below_from: the same, but the picture begins at line A ($FFFF: nowhere).
; In:      X = where the entries go, offset in bank $40. It goes on.
; Changes: A, Y, u_a to u_h.
below:
	lda behind_from
below_from:
	sta <u_c
	jsl bars_lines
	jsl bars_boss
	bcs @rest
	lda <u_c			; without its darker teeth on the picture's lines, as region_screen (ui.s) has it
	cmp #BOSS_ROW * 8 + BOSS_FROM + 1
	bcs @teeth
	lda behind_to
	cmp #BOSS_ROW * 8 + BOSS_FROM + 1
	bcc @teeth
	cmp #BOSS_ROW * 8 + BOSS_BOX + 1
	bcc :+
	lda #BOSS_ROW * 8 + BOSS_BOX
:
	jsr fill_to
	lda behind_to
	cmp #BOSS_ROW * 8 + BOSS_BOX_TO + 1
	lda #BOSS_ROW * 8 + BOSS_BOX_TO
	bcs @bar
	bra @down
@teeth:
	lda #BOSS_ROW * 8 + BOSS_FROM
	jsr fill_to
@down:
	lda #BOSS_ROW * 8 + BOSS_TO
@bar:
	jsl boss_lines
@rest:
	lda #SCREEN_H
	; falls through

; fill_to: the lines from u_a up to A: the picture on its lines, and nothing on all others.
; In:      A = a line, u_a = the first one without an entry, u_c = the picture's first line, X = where the entry goes.
; Out:     X, u_a go on.
; Changes: A, Y, u_b, u_d to u_h. Keeps u_c.
fill_to:
	sta <u_d
	lda <u_c
	cmp <u_d
	bcs @nothing
	jsr nothing_to
	lda behind_to
	cmp <u_d
	bcc :+
	lda <u_d
:
	sec
	sbc <u_a			; he may begin behind the display, or end before this
	beq @nothing
	bcc @nothing
	tay
	adc <u_a			; carry is set
	dec
	pha
	lda <u_c
	pha
	lda <u_d
	pha
	lda <u_a
	jsl behind_lines
	pla
	sta <u_d
	pla
	sta <u_c
	pla
	sta <u_a
@nothing:
	lda <u_d
	jmp nothing_to

; nothing_to: the lines from u_a up to A show empty rows, up to 24 lines with one entry; in the rooms with the Core's water only one row is empty.
; In:      A = a line, u_a, X = where the entry goes. Out: X, u_a go on.
; Changes: A, Y, u_b.
nothing_to:
	sec
	sbc <u_a
	beq @done
	bcc @done
	sta <u_b
	; as many lines with one entry as there are empty rows
@part:
	ldy #24
	lda water_here
	cmp #HERE_WATER
	bne :+
	ldy #8
:
	tya
	cmp <u_b
	bcc :+
	lda <u_b
:
	sta f:BWRAM,x
	pha
	lda #0
	sta f:BWRAM + 1,x
	lda #ROW_NOTHING * 8 - 1
	cpy #24
	beq :+
	lda #ROW_DRY * 8 - 1
:
	sec
	sbc <u_a
	sta f:BWRAM + 3,x
	txa
	clc
	adc #5
	tax
	lda 1,s
	clc
	adc <u_a
	sta <u_a
	lda <u_b
	sec
	sbc 1,s
	sta <u_b
	pla
	lda <u_b
	bne @part
@done:
	rts

; behind_sent: once per frame while a screen is open, when the packet has got the map's rows (map_send). A row that the screen has just drawn is ours
; from now on, but one that has found no room is not there yet: the picture stays on its lines.
; Changes: A, X, rows_due, rows_ours. Keeps Y.
behind_sent:
	lda water_shown
	cmp #HERE_BEHIND
	bne @done
	ldx #SCREEN_MAP_ROWS - 1
	sep #$20
	.a8
@row:
	lda rows_due,x
	beq @next
	lda map_dirty,x
	bne @next
	sta rows_due,x
	inc
	sta rows_ours,x
@next:
	dex
	bpl @row
	rep #$20
	.a16
@done:
	rtl

; behind_screen: once per frame while a screen is open, when the map's rows are drawn: behind the list of items, the map and the options stands the frozen game, and the room's picture on
; the lines of a boss who has layer 2 with it, also with the pause before these. All other screens are without.
; Changes: A, X, Y, u_a, u_ptr, water_shown, rows_known, rows_ours, rows_due, light_..., behind_six, BMAP, and the packet's channel 3; with the
;          screen just closed also what behind_dress changes.
behind_screen:
	lda water_here
	cmp #HERE_BEHIND
	bne @none
	lda menu_on
	beq @closed
	cmp #SCREEN_MAP
	beq @there
	cmp #SCREEN_BLANK
	beq @there
	cmp #SCREEN_ITEMS
	beq @there
	cmp #SCREEN_OPTIONS
	beq @there
@none:
	jmp rows_none
@closed:	; it has gone just now
	jsl behind_wanted		; no room: water_room tries again
@there:
	jmp picture_rows

; water_rows: once per frame without a screen, when the map's rows are drawn: does the room show on our layer in this frame, and in which rows are we?
; Out:     water_shown = 0 or HERE_...; rows_ours, right as soon as rows_known is set. The regions go by them (ui.s, region_screen).
; Changes: A, X, Y, u_ptr, rows_known, rows_due, light_..., behind_six, water_dark, BMAP, and the packet's channel 3. Queues. In all other rooms
;          nothing but A.
; The ways through it: rows_none = not in this frame, and nobody keeps account of the rows. rows_unseen = not in this frame, but the rows are kept
; right. rows_yes = some of the water is on the screen. rows_picture = the picture behind a boss. picture_rows = the same behind an open screen, where a
; flash waits unseen and is not asked for. rows_look = A is what water_shown becomes, and the rows that have changed are looked at.
NUMBER_BITS	= $03FF			; of a map entry: the tile
water_rows:
	lda water_here
	bne @here
	rtl
@here:
	lda fade_state			; the fade needs all rows
	bne rows_unseen
	lda water_here
	cmp #HERE_BEHIND
	beq rows_picture
	lda water_lost			; its places are not its own yet
	bne rows_unseen
	lda back_water
	sec
	sbc cam_y
	bmi rows_yes
	cmp #SCREEN_H
	bcc rows_yes			; else the surface is below the screen
rows_none:
	lda #0
	sta water_shown
	sta rows_known
	rtl
rows_yes:
	jsl water_light_back		; a fade has borrowed one of its colours
	bcs rows_unseen
	lda flash_left
	ora star_state
	beq :+
	lda colour_white		; a hard flash lies over the water, and we in front of it
	bne rows_unseen
:
	lda water_here
	bra rows_look
rows_picture:
	lda flash_left
	ora star_state
	beq picture_rows
	lda colour_white		; a hard flash lies over the picture, too
	beq picture_rows
rows_unseen:	; it does not show, but may in the next frame: all rows are asked in the first of these frames, not in the one in which it comes. After that only those that change
	lda #0
	bra rows_look
picture_rows:
	ldy #0				; nothing of him is on the screen: but the rows stay known
	lda behind_from
	cmp behind_to
	tya
	bcs rows_look
	jsl behind_light
	lda water_here
rows_look:
	sta water_shown
	ldy #0
	lda rows_known
	bne @look
	jmp rows_first
@look:	; two rows at once
	lda map_dirty,y
	bne @changed
	iny
	iny
@looked:
	cpy #SCREEN_MAP_ROWS
	bne @look
	rtl
@changed:
	jsr @one
	iny
	jsr @one
	iny
	bra @looked
@one:
	lda map_dirty,y
	and #$00FF
	bne @row_is
	rts
@row_is:	; is anything in row Y?
	tya
	xba				; * 64
	lsr
	lsr
	tax
	lda f:BWRAM + UI_MAP,x
	.repeat UI_MAP_ROW / 4 - 1, N
	ora f:BWRAM + UI_MAP + 2 + 2 * N,x
	.endrepeat
	and #NUMBER_BITS		; tile 0 is empty in any palette: the fade leaves it in its own
	bne @ours
	lda f:BWRAM + UI_MAP + UI_MAP_ROW / 2,x
	.repeat UI_MAP_ROW / 4 - 1, N
	ora f:BWRAM + UI_MAP + UI_MAP_ROW / 2 + 2 + 2 * N,x
	.endrepeat
	and #NUMBER_BITS
	bne @ours
	jmp @note			; A = 0
@ours:
	lda menu_on			; a row of a screen that begins to have something waits until it is sent (behind_sent)
	beq @now
	tyx
	lda rows_ours,x
	and #$00FF
	bne @now
	sep #$20
	inc
	sta rows_due,x
	rep #$20
	rts
@now:
	lda #1
@note:
	tyx
	sep #$20
	.a8
	sta rows_ours,x
	lda #0
	sta rows_due,x
	rep #$20
	.a16
	rts
.assert SCREEN_MAP_ROWS .mod 2 = 0, error, "two rows at once"

; rows_first: nothing is known: all rows in one frame, the one in which a boss comes with his bar and all he brings. So D is the row in the window:
; 6,200 cycles instead of 8,200, and 23,000 with a loop. Whoever needs the window sets BMAP himself.
; Changes: A, X, BMAP, rows_ours, rows_due, rows_known. Keeps Y, D.
rows_first:
	.assert (UI_MAP & $FF) = 0 && UI_MAP_ROW = 64 && SCREEN_MAP_ROWS .mod 4 = 0, error, "four rows are a page of D"
	.assert UI_MAP / $2000 = (UI_MAP + SCREEN_MAP_ROWS * UI_MAP_ROW - 1) / $2000, error, "the window shows all rows"
	phd
	sep #$20
	.a8
	lda #UI_MAP / $2000
	sta BMAP
	rep #$20
	.a16
	ldx #0
	lda #$6000 + (UI_MAP & $1FFF)
@page:
	tcd
	.repeat 4, R
	lda <(R * UI_MAP_ROW)
	.repeat UI_MAP_ROW / 2 - 1, N
	ora <(R * UI_MAP_ROW + 2 + 2 * N)
	.endrepeat
	and #NUMBER_BITS
	beq :+
	lda #1
:	sep #$20
	.a8
	sta rows_ours + R,x
	lda #0
	sta rows_due + R,x
	rep #$20
	.a16
	.endrepeat
	inx
	inx
	inx
	inx
	cpx #SCREEN_MAP_ROWS
	bcs :+
	tdc
	adc #4 * UI_MAP_ROW		; C = 0
	jmp @page
:	pld
	lda #1
	sta rows_known
	rtl

; beside: where the window's rows have nothing, the room's picture behind a boss goes on, also in the outer cells of the frame, which is without
; its teeth there (plain_frame).
; In:      u_c = the window's rows in bank $40; pause_row, pause_down = where it stands.
; Changes: A, X, Y, u_a, u_b, u_d, u_f, u_g, u_ptr. Keeps u_c.
beside:
	lda behind_colours
	clc
	adc #BEHIND_MAP
	adc behind_bits			; the mode
	sta <u_ptr
	lda behind_colours + 2
	sta <u_ptr + 2
	lda pause_row
	asl
	asl
	asl
	adc pause_down
	clc				; (it may be negative)
	adc bg2_y			; `place` has seen to it that this is a whole row, and pause_left that the columns are
	asl
	and #7 * 16
	sta <u_a			; row of the picture's map, in bytes
	lda bg2_x
	lsr
	lsr
	and #7 * 2
	sta <u_b			; its column
	ldx <u_c
	lda #PAUSE_ROWS
	sta <u_d
@line:
	lda #UI_MAP_ROW / 2
	sta <u_f
	lda <u_b
	sta <u_g
@cell:
	lda f:BWRAM,x
	and #$03FF			; the tile
	bne @next
	lda <u_a
	ora <u_g
	tay
	lda [<u_ptr],y
	sta f:BWRAM,x
@next:
	inx
	inx
	lda <u_g
	inc
	inc
	and #7 * 2
	sta <u_g
	dec <u_f
	bne @cell
	lda <u_a
	clc
	adc #16
	and #7 * 16
	sta <u_a
	dec <u_d
	bne @line
	rtl

;  ---------------- the list of items and the map

; Beside the list's two frames 6 points are free on each side, and beside the map all that it does not take. There the picture goes on as beside the pause's window, in palette 6 alone (behind_first).

; its_map: In: Y = a mode. Out: carry clear = he is on the screen, and u_ptr = the picture's map in that mode. Changes A. Keeps X, Y.
its_map:
	lda water_here
	cmp #HERE_BEHIND
	bne @none
	lda behind_from
	cmp behind_to
	bcs @done
	lda behind_colours + 2
	sta <u_ptr + 2
	tya
	adc #BEHIND_MAP			; carry is clear
	adc behind_colours
	sta <u_ptr
@done:
	rts
@none:
	sec
	rts

; side_cells: the first and the last cell of a row: the picture on his lines, nothing on the others. The frame's darker teeth in them go. The rows
; stand where the list needs them, so the picture is up to four points off here.
; first_cell: only that one, and it stands four points further left.
; In:      A = row of the map, X = the screen line on which it begins, u_ptr (its_map).
; Changes: A, X, Y, u_a, u_b.
side_cells:
	jsr row_place
	bcs :+
	lda #NOTHING
	bra @last
:
	lda #4
	jsr entry_at
	sta f:BWRAM,x
	lda #SCREEN_W - 8 + 4
	jsr entry_at
@last:
	sta f:BWRAM + UI_MAP_ROW - 2,x
	rts
first_cell:
	jsr row_place
	bcs :+
	rts
:
	lda #0
	jsr entry_at
	sta f:BWRAM,x
	rts
; row_place: In: as side_cells. Out: X = the row's place, u_b = its row of the picture; carry clear = it is not on his lines, and the first cell has
; nothing. Changes A, u_a. Keeps Y.
row_place:
	stx <u_a
	xba				; * 64
	lsr
	lsr
	adc #UI_MAP
	tax
	lda <u_a
	cmp behind_to
	bcs @nothing
	adc #7
	cmp behind_from
	bcc @nothing
	lda <u_a
	adc #3				; the nearest row: carry is set
	clc
	adc bg2_y
	asl
	and #7 * 16
	sta <u_b
	sec
	rts
@nothing:
	lda #NOTHING
	sta f:BWRAM,x
	clc
	rts
; entry_at: In: A = a point of the screen, u_b, u_ptr. Out: A = the picture's map entry there. Changes Y. Keeps X.
entry_at:
	clc
	adc bg2_x
	lsr
	lsr
	and #7 * 2
	ora <u_b
	tay
	lda [<u_ptr],y
	rts

; behind_list: the list's frame is drawn (items.s, draw_map; LIST_SHIFTED and LIST_BOTTOM are its rows). Changes A, X, Y, u_a, u_b, u_ptr.
behind_list:
	ldy #MODE_ASKED			; palette 6 is the picture's in any case, 5 may be the question's
	jsr its_map
	bcs @done
	lda #1
@row:
	pha
	asl
	asl
	asl
	cmp #LIST_SHIFTED * 8
	bcc :+
	adc #3				; carry is set: from here on four lines lower
:
	tax
	lda 1,s
	jsr side_cells
	pla
	inc
	cmp #LIST_BOTTOM + 1
	bne @row
@done:
	rtl

; behind_frame: the same for the options over the pause, whose rows all stand in their natural place. In: u_c = the row of the frame's lower edge; its upper one is row 1 on all their pages.
; Changes A, X, Y, u_a, u_b, u_ptr.
behind_frame:
	lda menu_on
	cmp #SCREEN_OPTIONS
	bne @done
	lda behind_bits			; see behind_first
	tay
	jsr its_map
	bcs @done
	lda #1
@row:
	pha
	asl
	asl
	asl
	tax
	lda 1,s
	jsr side_cells
	pla
	cmp <u_c
	inc
	bcc @row
@done:
	rtl

; behind_text: the same for the text box below it (box.s). Its rows scroll, and all its cells stand four points further left: so the first one is on both sides of the screen, and the picture, which
; begins again after 64 points, is the same there. Next to it two points stay in colour 0. Changes A, X, Y, u_a, u_b, u_ptr.
behind_text:
	lda menu_on
	cmp #SCREEN_ITEMS
	bne @done
	ldy #MODE_ASKED
	jsr its_map
	bcs @done
	; the upper and the lower row of the frame, then the eight rows of text, which scroll
	lda #ROW_BOX
	ldx #BOX_LOW_Y
	jsr first_cell
	lda #ROW_BOX_END
	ldx #BOX_LOW_Y + BOX_H - 8
	jsr first_cell
	lda #0
@row:
	pha
	asl
	asl
	asl
	sec
	sbc box_scroll
	and #63
	clc
	adc #BOX_LOW_Y + 8
	tax
	lda 1,s
	clc
	adc #ROW_TEXT
	jsr first_cell
	pla
	inc
	cmp #8
	bne @row
@done:
	rtl

; behind_map_place: the map is about to open (minimap.s): it moves up to four points, so that its rows and columns are the picture's.
; Changes: A, map_x, map_y, map_middle_x, map_middle_y. Keeps X, Y.
behind_map_place:
	lda water_here
	cmp #HERE_BEHIND
	bne @done
	lda map_x
	clc
	adc bg2_x
	jsr @way
	pha
	clc
	adc map_x
	sta map_x
	pla
	clc
	adc map_middle_x
	sta map_middle_x
	lda map_y
	clc
	adc bg2_y
	jsr @way
	pha
	clc
	adc map_y
	sta map_y
	pla
	clc
	adc map_middle_y
	sta map_middle_y
@done:
	rtl
@way:	; to the nearest whole cell: -4 to 3
	and #7
	beq :+
	eor #$FFFF
	inc
	cmp #$FFFC
	bcs :+
	adc #8
:
	rts

; behind_beside: a row of the map has its cells (minimap.s, cells); it begins at the map's line map_rows, rounded down to whole rows of tiles.
; Where it has none, the picture goes on, on his lines.
; behind_edge: the same for the black row, whose lines are the edges of the map: here the lower one.
; In:      A = row of layer 3's map.
; Changes: A, X, Y, u_a, u_b, u_c, u_ptr.
behind_edge:
	pha
	lda map_h
	bra :+
behind_beside:
	pha
	lda map_rows
	and #.loword(~7)
:
	clc
	adc map_y
	sta <u_a
	ldy #MODE_ALONE
	jsr its_map
	pla
	bcs @done
	tax
	lda <u_a
	cmp behind_to
	bcs @done
	adc #7
	cmp behind_from
	bcc @done
	; u_b = the row of the picture on this line, u_a = its column at the row's first cell
	sbc #7
	clc
	adc bg2_y
	asl
	and #7 * 16
	sta <u_b
	txa
	xba
	lsr
	lsr
	clc
	adc #UI_MAP
	tax
	lda map_x			; the row's first cell is one before the map
	clc
	adc bg2_x
	lsr
	lsr
	dec
	dec
	and #7 * 2
	sta <u_a
	lda #UI_MAP_ROW / 2
	sta <u_c
@cell:
	lda f:BWRAM,x
	and #NUMBER_BITS
	bne @next
	lda <u_a
	ora <u_b
	tay
	lda [<u_ptr],y
	sta f:BWRAM,x
@next:
	inx
	inx
	lda <u_a
	inc
	inc
	and #7 * 2
	sta <u_a
	dec <u_c
	bne @cell
@done:
	rtl

; window_regions: the pause's window comes into the picture: the packet's list of regions once more, and the window's rows on its lines. The registers
; hold their last values when a list ends, so the old list may be shorter than the screen.
; In:      channel 4 of this packet with its table, pause_row, pause_down, pause_left, pause_plain. Without that table, or without room, nothing
;          happens.
; Changes: A, X, Y, u_a to u_k; the packet's channel 4.
TABLE_BYTES	= 256			; the longest list has 25 entries of five bytes, behind a boss with the room's picture some more, and the window cuts one in two
window_regions:
	ldx <pkt_base
	lda f:BWRAM + PKT_HDMA,x
	and #HDMA_BG3_BIT
	bne :+
@none:
	rtl
:
	lda #TABLE_BYTES
	jsl farena_take
	bcs @none
	phx
	stx <u_f			; where the next entry goes
	ldx <pkt_base
	lda f:BWRAM + PKT_HDMA_TABLES + (HDMA_BG3_SCROLL - HDMA_FIRST) * 2,x
	sec
	sbc #PKT_WINDOW
	sta <u_e			; where the old one comes from
	stz <u_a			; screen line
	stz <u_i			; not 0: the window is in the list
	; the window's lines: from u_g up to u_h
	lda pause_row
	asl
	asl
	asl
	adc pause_down			; carry is clear
	clc
	adc pause_plain			; in a fade the window is without its first and last lines
	sta <u_g
	adc #PAUSE_ROWS * 8
	sec
	sbc pause_plain
	sbc pause_plain
	sta <u_h
	; each entry of the old list, cut where the window is
@entry:
	ldx <u_e
	lda f:BWRAM,x
	and #$00FF
	beq @rest
	sta <u_b
	lda f:BWRAM + 1,x
	sta <u_c
	lda f:BWRAM + 3,x
	sta <u_d
	txa
	clc
	adc #5
	sta <u_e
	jsr split
	bra @entry
	; the lines behind its end keep its last values
@rest:
	lda #SCREEN_H
	sec
	sbc <u_a
	beq @end
	bcc @end
	sta <u_b
	jsr split
@end:
	ldx <u_f
	lda #0
	sta f:BWRAM,x
	pla
	clc
	adc #PKT_WINDOW
	ldx <pkt_base
	sta f:BWRAM + PKT_HDMA_TABLES + (HDMA_BG3_SCROLL - HDMA_FIRST) * 2,x
	rtl

; split: some lines of the old list, but where the window is they show the window.
; In:      u_a = the first of them, u_b = how many, u_c, u_d = their scroll values; u_f to u_i as window_regions sets them.
; Changes: A, X, Y, u_a (goes on behind them), u_f, u_i (1 when the window has got its entry), u_j, u_k.
split:
	lda <u_a
	clc
	adc <u_b
	sta <u_j			; the line behind them
	lda <u_g
	cmp <u_j
	bcc :+
	lda <u_j
:
	jsr @from			; above the window
	lda <u_i
	bne @below
	lda <u_g
	cmp <u_j
	bcs @below			; it comes later
	inc <u_i
	lda #PAUSE_MAP_ROW * 8 - 1		; register = row - line - 1
	sbc <u_g			; carry is clear: one less
	sec
	adc pause_plain
	tay
	lda pause_left
	tax
	lda <u_h
	sec
	sbc <u_g
	jsr entry
@below:
	lda <u_a
	cmp <u_h
	bcs :+
	lda <u_h
	sta <u_a
:
	lda <u_j
	jsr @from
	lda <u_j
	sta <u_a
	rts
@from:	; lines from u_a up to A
	sec
	sbc <u_a
	beq :+
	bcc :+
	ldx <u_c
	ldy <u_d
	bra entry
:
	rts

; entry: one more entry of the new list, or two when it has more than 127 lines.
; In:      A = lines (0 = none), X, Y = x and y scroll, u_f = where it goes.
; Changes: A, u_f (goes on), u_k. Keeps X, Y.
entry:
	sta <u_k
	phx
@part:
	lda <u_k
	beq @done
	cmp #128
	bcc :+
	lda #127
:
	ldx <u_f
	sta f:BWRAM,x
	eor #$FFFF
	sec
	adc <u_k
	sta <u_k
	lda 1,s
	sta f:BWRAM + 1,x
	tya
	sta f:BWRAM + 3,x
	txa
	clc
	adc #5
	sta <u_f
	bra @part
@done:
	plx
	rts

; load_light_first: load_light (fade.s) for the loader's first packet (src/room/room.s). That packet's own picture comes before its uploads: so a
; text box goes at once, with the face in it, whose place the pictures of the room take. The old room's name goes, too.
; Out:     A as load_light gives it for fscreen_set; with a brightness also LOOK_FIRST.
; Changes: A, X, and what name_gone changes.
.export load_light_first : far
.import fname_gone : far, load_light : far, main_first : far, main_loaded : far
load_light_first:
	lda main_first			; a new game from the title: its script has begun already, and every new game but the first since power-on calls for the name of this very room with its
	beq :+				; first command (Start.tsc, #0200 and #0091). An old name is not there: the title has none
	lda main_loaded
	beq @name_stays
:
	jsl fname_gone
@name_stays:
	jsl load_light
	cmp #SLOW
	bcc :+
	ora #LOOK_FIRST
:
	rtl
