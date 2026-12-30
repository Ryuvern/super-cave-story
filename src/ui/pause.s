; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The pause: START stops the game where the original's Esc does, and a small window offers to go on, the options and the way to the title.
; The main program (src/main/modes.s, "the pause") takes no step while it is open and shows the same picture again.
;
; Over the game the window needs nothing that anybody else uses: its words lie in the free tiles of layer 3, its frame in map rows that are always
; empty, and the list of regions shows them on its lines. In the two rooms with the Core's water the last words have other tiles; only beside a text box, which has those, the water goes
; away first and comes back before the game goes on. The options need the screen's own rows and the text box's tiles, and a list or the credits use all
; of layer 3 already: then layer 3 (tiles, map, colours) goes into work RAM first, and the interface's variables into cartridge RAM that is free while
; nothing takes a step. On the way back everything is as it was, bit for bit.
;
; pause_state says how far it is; each frame does what `@states` in menu_pause_draw has for it, and goes on when the packet had room:
;	over the game		words, shown, away
;	over the credits	keep (layer 3 goes into work RAM), fixed, words, shown, away, back
;	over a list or the map	keep, words, shown, away; then first and last: they come back while the window still stands
;	the options		from the window: away, keep if layer 3 is not saved yet, then their own frames (options.s). Behind them layer 3 comes back
;				when the pause stands over the game (back); elsewhere it stays saved until the pause ends
; The rule for all routines (registers, D, DB, "Changes") stands at the head of menu.inc. The three calls of the main program end in RTL.
.include "menu.inc"
.include "snes.inc"
.export menu_pause_open : far, menu_pause_step : far, menu_pause_draw : far
.export pause_state : far, pause_want : far, pause_row : far, pause_screen : far, pause_options_left
.import options_step, options_start, options_over : far
.import beside : abs, window_regions : abs, behind_returns : abs, behind_back : abs, behind_window : abs		; behind.s
.export pause_down : far, pause_left : far, pause_plain : far
.import menu_vars : far, MENU_VARS_BYTES : abs
.import film_ready : far
.import water_here : far, water_lost : far, rows_known : far
.import bg2_x : abs, bg2_y : abs
.import ui_tiles, up_next, ui_kept
.import page_fields : far, sent_a : far, letter_column
.import name_differ, name_waits, name_edge : far
.import cells_place
.import over_opens : far, over_changes : far, over_saves : far, over_again : far, over_room : far, over_first : far, over_last : far, LAST_BEGINS : abs	; over.s
.export pause_piece : far

; menu_pause_step's answers
GOES_ON		= 0
OVER		= 1
TITLE		= 2

LINES		= 3			; lines of the window
FIRST_COL	= 7			; its columns: x = 62 to 194
COLS		= 18
ROWS		= PAUSE_ROWS
.assert ROWS = 1 + LINES * 2 + 1, error
COL_HAND	= FIRST_COL + 2
COL_TEXT	= FIRST_COL + 5
WINDOW_ROW	= PAUSE_MAP_ROW		; it lies in the last rows of layer 3's map
ROW_USUAL	= PAUSE_ROW		; ... and stands here: in the middle of the screen
ROW_BELOW	= 12			; below a text box at the top
ROW_ABOVE	= 5			; above a question or an item's picture
WINDOW_BYTES	= ROWS * UI_MAP_ROW
WORDS_BYTES	= 21 * 32		; the longer page's words
PLAIN_BYTES	= 2 * 16		; and behind them two tiles of the plain frame
TILE_PLAIN	= TILE_FREE + WORDS_BYTES / 16	; its corner, and its side
.assert TILE_PLAIN + PLAIN_BYTES / 16 <= TILE_CLOCK, error, "the pause's tiles reach into the clock's"
PLAIN		= 3			; lines above and below it that are not the window's
WATER_OURS	= $8000			; water_lost: the window lies where the water was
.assert WINDOW_ROW >= UI_MAP_ROWS, error, "the window lies in rows that are used"

KEEP_LAYER	= $7F2000		; work RAM: layer 3's 8 KB of tiles, its map, its 32 colours. The rows and colours of lend.s and menu.s end below
KEEP_PIECE	= 1024
PIECE_OWN	= 3			; the first piece that a room's text box, lists and maps write: tile 192. The credits begin with piece 0
PIECE_MAP	= 8			; from here on the map; the window's rows are in piece 11, its words in PIECE_OWN
.assert PAUSE_MAP_ROW >= 48 .and TILE_PLAIN + 2 <= 256 .and TILE_FREE >= 192, error, "the pieces with the window"
ALL_PIECES	= PIECE_COLOURS + 1
PIECE_COLOURS	= 12
.assert KEEP_FACE + KEEP_FACE_BYTES <= .loword(KEEP_LAYER), error, "work RAM: borrowed pictures and layer 3"

; Cartridge RAM that is free while nothing takes a step
KEEP_ROWS	= EVENTS		; UI_MAP, rows 0 to 15 ...
KEEP_ROWS_2	= SAVE_IMAGE + $100	; ... and 16 to 27: behind the block in which the options save themselves
KEEP_MENU	= KEEP_ROWS_2 + 12 * UI_MAP_ROW	; variables of menu.s, and ...
KEEP_SCREEN	= KEEP_MENU + 128	; ... those of the open screen that the options write over
KEEP_SCREEN_BYTES = OPTIONS_BYTES
KEEP_UI		= $414650		; the interface's on-chip RAM: behind the blocks of the largest room, before MENU_SPRITES
UI_CHIP		= $3520			; UIRAM in platform.cfg
UI_CHIP_BYTES	= $0150
.assert KEEP_ROWS + 16 * UI_MAP_ROW <= STORY_FLAGS, error, "cartridge RAM: the events"
.assert KEEP_SCREEN + KEEP_SCREEN_BYTES <= SAVE_IMAGE + $500, error, "cartridge RAM: the image of a saved game"
.assert KEEP_UI + UI_CHIP_BYTES <= MENU_SPRITES, error, "cartridge RAM: behind the room"
.assert MENU_VARS_BYTES <= 128, error, "cartridge RAM: the menus' variables"

.segment "BWREST2" : far
pause_state:	.res 2			; P_..., 0 = no pause
pause_want:	.res 2			; WANT_...
pause_page:	.res 2			; 0 = the menu, 1 = "are you sure?": also the first line that can be chosen
pause_at:	.res 2			; line of the hand
pause_row:	.res 2			; row of the screen on which the window begins
pause_down:	.res 2			; ... and lines below it, -3 to 4: behind a boss with the room's picture on layer 3 the window stands where the picture's tiles do,
pause_left:	.res 2			; also sideways: pixels to the left, 0 to 7. So the picture goes on beside the window, but only if
pause_beside:	.res 2			; ... this is not 0
pause_plain:	.res 2			; PLAIN = a fade lies over the room: the window has no teeth. Beside them the frame is open, and there the room would show without its fade
pause_shown:	.res 2			; not 0: the window is in the map
pause_moved:	.res 2			; not 0: the hand has moved
pause_kept:	.res 2			; not 0: layer 3 is saved, and nothing of the interface below shows
pause_first:	.res 2			; the first piece that has to be saved
pause_piece:	.res 2			; the next one
pause_layers:	.res 2			; which layers may show while pause_kept
pause_refused:	.res 2			; sh_refused before the picture
pause_pressed:	.res 2
pause_screen:	.res 2			; menu_on when it opened: 0 = the game
pause_patience:	.res 2			; frames for which `settled` still waits
.export pause_first : far, pause_shown : far		; pause_first for over.s, pause_shown for saving.s, too

.segment UI_CODE
.a16
.i16

; ---------------------------------------------------------------- the main program's three calls

; menu_pause_open: START. Out: carry set = the pause begins; clear = not here: the title and what belongs to it, a film that is not there yet.
; The saved games have no pause, either: the original has no such screen, and SAVE_IMAGE is theirs.
; Changes: A, X, the variables of the pause.
menu_pause_open:
	ldx #PIECE_OWN
	lda menu_on
	beq @game
	cmp #SCREEN_CREDITS
	beq @credits
	cmp #SCREEN_FILES
	beq @no
	lda menu_alone
	beq @screen
	dec
	beq @no				; the title is behind it
	lda film_ready
	cmp #2
	beq @screen
@no:
	clc
	rtl
@credits:
	ldx #0
@screen:	; they use all of layer 3
	PUT P_KEEP, pause_state
	bra @opens
@game:
	PUT P_WORDS, pause_state
@opens:
	txa
	sta pause_first
	sta pause_piece
	lda menu_on
	sta pause_screen
	PUT PATIENCE, pause_patience
	lda #0
	sta pause_want			; WANT_WINDOW
	sta pause_page
	sta pause_at
	sta pause_shown
	sta pause_moved
	sta pause_kept
	jsl over_opens
	jsr place			; saving.s has to know it before the window comes
	sec
	rtl

; menu_pause_step: a frame of the pause, before its picture: buttons count when the window is there (P_SHOWN) or the options are.
; In:      A = new buttons.
; Out:     A = GOES_ON; OVER = this frame is the game's again; TITLE = the way to the title: the pause is over, and no room is behind it any more.
; Changes: u_a to u_e, menu_pressed, spr_who, and what the options change.
menu_pause_step:
	sta pause_pressed
	lda sh_refused
	sta pause_refused
	lda pause_state
	cmp #P_OVER
	bne :+
	lda #P_NONE
	sta pause_state
	lda #OVER
	rtl
:
	cmp #P_OPTIONS
	bne @window_state
	lda pause_pressed
	sta menu_pressed
	jsr options_step		; it counts no steps, so it can have every frame
	lda pause_screen
	beq @word
	cmp #SCREEN_CREDITS		; the credits lie over a game that shows its own frames, like a room without a screen
	bne @on				; menu_picture adds the options' sprites
@word:
	lda #WHO_PLAYER
	sta <spr_who
	jsl super_page_sprites
	bra @on
@window_state:
	cmp #P_SHOWN
	bne @on
	jsr buttons
	bcs @title
@on:
	lda #GOES_ON
	rtl
@title:
	lda #0				; the room behind is no more
	sta pause_state
	sta menu_alone
	lda #TITLE
	rtl

; menu_pause_draw: the last in the frame, behind ui_end: the pause's own work in this frame (`@states`), then which lines and layers may show.
; Changes: all of u_...
menu_pause_draw:
	lda pause_state
	tax
	jsr (@states - 2,x)
	lda pause_state
	cmp #P_FIRST
	beq @behind_a_boss
	cmp #P_LAST
	bne @what_shows
@behind_a_boss:
	jsl behind_window		; what has come back in this packet does not show yet
@what_shows:
	lda pause_shown
	beq :+
	jsl window_regions
	jsl over_room
:
	jsl layer_lacks
	bcc @kept
	jsl behind_back			; only a part of layer 3 is there: the room's picture behind a boss, or nothing
	bcs @covered
	ldx <pkt_base
	lda f:BWRAM + PKT_LAYERS,x
	and #.loword(~4)
	sta f:BWRAM + PKT_LAYERS,x
	lda f:BWRAM + PKT_HDMA,x
	and #.loword(~HDMA_LAYERS_BIT)
	sta f:BWRAM + PKT_HDMA,x
	bra @covered
@kept:
	lda pause_kept
	beq @done
@covered:	; where a fade or the credits lay over the room, it does not show without them
	ldx <pkt_base
	lda f:BWRAM + PKT_LAYERS,x
	and pause_layers
	sta f:BWRAM + PKT_LAYERS,x
@done:
	rtl
@states:	.addr words, shown, away, keep, fixed, @nothing, back, @nothing, water, edge, name, first, last
@nothing:
	rts

; ---------------------------------------------------------------- buttons

; buttons: what the pressed ones do in the window. START always leads to the game, "back" one step back. Out: carry set = to the title.
; Changes A, pause_page, pause_at, pause_moved, pause_want, pause_state.
buttons:
	lda pause_pressed
	bit #BUTTON_PAUSE
	bne @game
	bit #BUTTON_BACK
	bne @back
	bit #BUTTON_JUMP
	bne @take
	bit #PAD_UP
	beq @down
	lda pause_at
	cmp pause_page
	beq @last
	dec
	bra @moved
@last:
	lda #LINES - 1
	bra @moved
@down:
	bit #PAD_DOWN
	beq @done
	lda pause_at
	inc
	cmp #LINES
	bcc @moved
	lda pause_page
@moved:
	sta pause_at
	PUT 1, pause_moved
	lda #SOUND_CURSOR
	tsb ui_sound
@done:
	clc
	rts
@back:	; from the question to the menu, from the menu to the game
	lda pause_page
	bne @menu
@game:
	PUT WANT_GAME, pause_want
	bra @away
@take:
	lda pause_page
	bne @answer
	lda pause_at
	beq @game
	pha
	lda #SOUND_SELECT
	tsb ui_sound
	pla
	dec
	bne @ask
	PUT WANT_OPTIONS, pause_want
@away:
	PUT P_AWAY, pause_state
	clc
	rts
@ask:
	PUT 1, pause_page
	PUT LINES - 1, pause_at		; "No"
	bra @page
@answer:
	lda pause_at
	dec
	beq @title
@menu:
	PUT 0, pause_page
	PUT LINES - 1, pause_at		; "Main Menu"
@page:
	PUT P_WORDS, pause_state
	clc
	rts
@title:
	lda #SOUND_SELECT
	tsb ui_sound
	sec
	rts

; ---------------------------------------------------------------- the window

; words: the words of the page into free tiles, and the window with them. Both in one packet, or none: the old window stays until then.
; Changes: u_a to u_d, u_f, u_g, u_ptr. The text box's letter_... are as they were.
words:
	lda menu_on
	cmp #SCREEN_BLANK
	bne :+
	lda pause_screen
	cmp #SCREEN_CREDITS
	beq :+
	lda menu_alone
	beq @wait			; the screen is not closed yet (blank_draw)
:
	jsr aside
	bne @places
	lda pause_shown
	ora pause_screen
	bne @places
	lda water_here
	cmp #HERE_WATER
	bne @places
	lda water_lost
	bmi @places
	PUT WATER_OURS, water_lost	; the Core's water has the same places. The next picture is without it, and then they are ours
@wait:
	rts
@places:
	ROOM_OR 3, WORDS_BYTES + PLAIN_BYTES + WINDOW_BYTES, @full
	lda #WORDS_BYTES + PLAIN_BYTES + WINDOW_BYTES
	jsl farena_take
	bcc :+
	rts
:
	lda letter_base			; the text box may be in the middle of a line
	pha
	lda letter_table
	pha
	lda letter_column
	pha
	stz letter_table
	stx letter_base
	stx <up_src
	lda #^BWRAM
	sta <up_bank
	lda #VRAM_BG3_CHR + TILE_FREE * 8
	sta <up_dest
	jsr aside
	beq :+
	lda #.loword(WORDS_USUAL * 16 - WORDS_BYTES - PLAIN_BYTES)
:
	clc
	adc #WORDS_BYTES + PLAIN_BYTES
	sta <up_size
	ldy #WORDS_BYTES		; an empty line in the colour of the frame
	lda #$00FF
:
	sta f:BWRAM,x
	inx
	inx
	dey
	dey
	bne :-
	phb				; X = the plain frame's tiles in the packet, and behind them
	txy
	ldx #.loword(plain_tiles)
	lda #PLAIN_BYTES - 1
	mvn #^plain_tiles, #^BWRAM
	plb
	phy				; here come the window's rows
	lda #UP_VRAM
	jsl fupload
	jsr aside
	beq @letters_come
	lda <up_src
	clc
	adc #WORDS_USUAL * 16
	sta <up_src
	lda #VRAM_BG3_CHR + WORDS_WATER * 8
	sta <up_dest
	lda #WORDS_WATER_TILES * 16
	sta <up_size
	lda #UP_VRAM
	jsl fupload
@letters_come:
	jsr page_of
@field:
	; each field of the page: its letters one after the other, u_d = the next one's point in the bitmap
	lda f:MENU_LONG,x
	cmp #PAGE_LAST
	beq @fields_done
	sta <u_c			; the next letter
	phx
	lda f:MENU_LONG + FIELD_TILES,x
	and #$00FF
	asl
	asl
	asl
	clc
	adc f:MENU_LONG + FIELD_X,x
	sta <u_d
@letter:
	ldx <u_c
	inc <u_c
	lda f:MENU_LONG,x
	and #$00FF
	beq @next
	ldx <u_d
	jsr letter_put
	lda <u_d
	clc
	adc #6
	sta <u_d
	bra @letter
@next:
	pla
	clc
	adc #FIELD_BYTES
	tax
	bra @field
@fields_done:
	plx
	pla
	sta letter_column
	pla
	sta letter_table
	pla
	sta letter_base
	jsr window
	PUT P_SHOWN, pause_state
	PUT 1, pause_shown
@full:
	rts

; aside: Out: A = 0, zero flag: the words have their usual tiles. Else how much further the last ones lie: the Core's water keeps its own. A text box has those,
; and in a fade the water stands in tiles of the text itself (fade_water.s). Keeps X, Y.
aside:
	lda water_here
	cmp #HERE_WATER
	bne @usual
	lda box_on
	ora fade_state
	bne @usual
	lda #WORDS_WATER - TILE_FREE - WORDS_USUAL
	rts
@usual:
	lda #0
	rts
.assert WORDS_USUAL + TILE_FREE <= TILE_WATER .and WORDS_USUAL & 1 = 0, error, "the words beside the Core's water"

; shown: the window stands there. When the hand has moved, its rows are made and sent once more. Changes u_a to u_d, u_f, u_g, u_ptr.
shown:
	lda pause_moved
	beq @done
	ROOM_OR 1, WINDOW_BYTES, @done
	lda #WINDOW_BYTES
	jsl farena_take
	bcs @done
	jsr window
@done:
	rts

; place: where the window stands until the pause is over: not over a text box, a question or an item's picture. Keeps X, Y.
; Out:     pause_row; behind a boss whose room is drawn on layer 3 also pause_down, pause_left, pause_beside; pause_plain.
place:
	lda #0
	sta pause_down
	sta pause_left
	sta pause_beside
	sta pause_plain
	lda pause_screen
	bne @usual			; none of them shows
	lda fade_state
	beq :+
	lda #PLAIN
	sta pause_plain
:
	lda box_on
	beq @usual
	lda box_high
	beq :+
	lda #ROW_BELOW
	bra @here
:
	lda prompt_on
	ora picture_on
	beq @usual
	lda #ROW_ABOVE
	bra @here
@usual:
	lda #ROW_USUAL
@here:
	sta pause_row
	lda water_here
	cmp #HERE_BEHIND
	bne @done
	lda fade_state			; the picture does not show in a fade
	bne @done
	lda bg2_x
	and #7
	sta pause_left
	lda #0
	sec
	sbc bg2_y
	and #7
	cmp #5
	bcc :+
	sbc #8				; carry is set
:
	sta pause_down
	lda #1
	sta pause_beside
	lda #PLAIN			; one cell can't have the teeth and the picture
	sta pause_plain
@done:
	rts

; page_of: Out: X = the list of the page's words, in MENU_BANK. Changes A.
page_of:
	ldx #.loword(page_menu)
	lda pause_page
	beq :+
	ldx #.loword(page_sure)
:
	rts

; window: its rows of the map. Beside it stands what the screen has there without it, as it is now: "Saving" has left these rows already (saving.s). In: X = place for WINDOW_BYTES in bank $40; the packet has room.
; Changes: u_a to u_d, u_f, u_g, u_ptr, pause_moved = 0.
window:
	stx <u_c
	stx <up_src
	PUT 0, pause_moved
	lda pause_row
	xba				; * 64
	lsr
	lsr
	adc #UI_MAP
	txy
	tax
	lda #WINDOW_BYTES - 1
	phb
	mvn #^BWRAM, #^BWRAM
	plb
	; Its frame: the corners and sides of the large one
	lda <u_c
	clc
	adc #FIRST_COL * 2
	sta <u_d
	ldx #.loword(menu_top)
	jsr frame_row
	lda #LINES * 2
:
	pha
	ldx #.loword(menu_side)
	jsr frame_row
	pla
	dec
	bne :-
	ldx #.loword(menu_bottom)
	jsr frame_row
	lda pause_plain
	beq :+
	jsr plain_frame
	lda pause_beside
	beq :+
	jsl beside
:
	; Its words
	jsr aside
	sta <u_d
	jsr page_of
@field:
	lda f:MENU_LONG,x
	cmp #PAGE_LAST
	beq @hand
	phx
	lda f:MENU_LONG + FIELD_COLUMNS,x
	and #$00FF
	tay
	lda f:MENU_LONG + FIELD_TILES,x
	and #$00FF
	asl
	adc #TILE_FREE | FRONT
	pha
	lda f:MENU_LONG + FIELD_PLACE,x
	adc <u_c			; carry is clear
	tax
	pla
@cell:
	cmp #(TILE_FREE + WORDS_USUAL) | FRONT
	bne :+
	clc
	adc <u_d
:
	sta f:BWRAM,x
	inc
	sta f:BWRAM + UI_MAP_ROW,x
	inc
	inx
	inx
	dey
	bne @cell
	pla
	clc
	adc #FIELD_BYTES
	tax
	bra @field
@hand:
	lda pause_at			; * 2 rows
	xba
	lsr
	adc #UI_MAP_ROW + COL_HAND * 2
	adc <u_c
	tax
	lda f:menu_hand
	sta f:BWRAM,x
	lda f:menu_hand + 2
	sta f:BWRAM + 2,x
	lda f:menu_hand + 4
	sta f:BWRAM + UI_MAP_ROW,x
	lda f:menu_hand + 6
	sta f:BWRAM + UI_MAP_ROW + 2,x
; send_rows: the window's rows of the map. In: up_src = where they are, in bank $40. Changes A, X.
send_rows:
	lda #^BWRAM
	sta <up_bank
	lda #VRAM_BG3_MAP + WINDOW_ROW * 32
	sta <up_dest
	lda #WINDOW_BYTES
	sta <up_size
	lda #UP_VRAM
	jsl fupload
	rts

; frame_row: a row of the frame, narrower than the large one: the two cells at each of its ends and, between them, the large one's third cell again and
; again. In: X = the large frame's row, address in MENU_BANK; u_d = place in bank $40, the next row's afterwards.
frame_row:
	phb
	pea ^BWRAM << 8 | ^BWRAM
	plb
	plb
	ldy <u_d
	lda f:MENU_LONG,x
	sta a:0,y
	lda f:MENU_LONG + 2,x
	sta a:2,y
	lda f:MENU_LONG + 30 * 2,x
	sta a:COLS * 2 - 4,y
	lda f:MENU_LONG + 31 * 2,x
	sta a:COLS * 2 - 2,y
	; between the ends
	lda f:MENU_LONG + 4,x
	ldx #COLS - 4
:
	sta a:4,y
	iny
	iny
	dex
	bne :-
	plb
	lda <u_d
	clc
	adc #UI_MAP_ROW
	sta <u_d
	rts

; plain_frame: over the frame, a line of the colour of its ground and the line in orange, all without a gap; outside it the fade as it is on the screen, and window_regions leaves
; out the lines above and below. In: u_c = the window's rows. Changes A, X, Y, u_d.
plain_frame:
	lda pause_row
	xba				; * 64
	lsr
	lsr
	adc #UI_MAP + FIRST_COL * 2
	tay
	ldx <u_c
	phb
	pea ^BWRAM << 8 | ^BWRAM
	plb
	plb
	lda #TILE_PLAIN | 1 << 10 | FRONT
	jsr @row
	lda #ROWS - 2
	sta <u_d
:
	lda #TILE_PLAIN + 1 | 1 << 10 | FRONT
	jsr @row
	dec <u_d
	bne :-
	lda #TILE_PLAIN | 1 << 10 | FRONT | $8000
	jsr @row
	plb
	rts
@row:	; A = the entry on the left. X, Y = the row there, and in the screen's rows; the next row's afterwards
	sta a:0 + (FIRST_COL + 1) * 2,x
	eor #$4000
	sta a:0 + (FIRST_COL + COLS - 2) * 2,x
	lda a:0,y
	sta a:0 + FIRST_COL * 2,x
	lda a:0 + (COLS - 1) * 2,y
	sta a:0 + (FIRST_COL + COLS - 1) * 2,x
	txa
	clc
	adc #UI_MAP_ROW
	tax
	tya
	adc #UI_MAP_ROW
	tay
	rts

; away: its rows are empty again, and what was chosen comes next: the options, the game, or before that layer 3 or the Core's water. Changes u_a to u_d.
away:
	; when a list or the map comes back, the window stays until that can show again (under)
	lda pause_want
	cmp #WANT_OPTIONS
	beq :+
	lda pause_kept
	beq :+
	lda pause_screen
	beq :+
	cmp #SCREEN_CREDITS
	beq :+
	jmp under
:
	ROOM_OR 1, WINDOW_BYTES, @full
	; empty rows over those of the window
	lda #WINDOW_BYTES
	jsl farena_take
	bcs @full
	stx <up_src
	ldy #WINDOW_BYTES
	lda #NOTHING
:
	sta f:BWRAM,x
	inx
	inx
	dey
	dey
	bne :-
	jsr send_rows
	PUT 0, pause_shown
	; the options need all of layer 3: it is saved first, if it is not yet
	lda pause_want
	cmp #WANT_OPTIONS
	bne @game
	lda pause_kept
	beq :+
	jmp options_begin
:
	PUT P_KEEP, pause_state
@full:
	rts
@game:
	lda pause_kept			; (the credits)
	beq :+
	jmp take_back
:
	lda water_here
	cmp #HERE_WATER
	bne :+
	lda water_lost
	bmi @water_first
:
	PUT P_OVER, pause_state
	rts
@water_first:
	PUT 1, water_lost		; the interface fetches it with the next picture
	PUT P_WATER, pause_state
	rts

; water: is the Core's water in its places again? Then the pause is over. Changes A.
water:
	lda water_lost
	bne :+
	PUT P_OVER, pause_state
:
	rts

; ---------------------------------------------------------------- the options

; options_begin: layer 3 is saved, and the window has gone: the options have the screen (P_OPTIONS). Changes A.
options_begin:
	stz cells_place			; no water stands in the display's rows any more: over a list or the map they are drawn anew when the options close, without take_back
	lda #SCREEN_OPTIONS
	sta menu_on
	lda #$FFFF			; its colours are not there
	sta sent_a
	jsr options_start
	PUT P_OPTIONS, pause_state
	rts

; pause_options_left: from options_draw, in place of menu_close: back to the window, or with START (options_over) to the game or the screen below at
; once.
; Changes u_a to u_d.
pause_options_left:
	lda #SCREEN_BLANK
	sta menu_on
	lda options_over
	beq @to_window
	PUT WANT_GAME, pause_want	; START: without the window
	lda pause_screen
	beq @room
	cmp #SCREEN_CREDITS
	beq @room
	lda #UI_MAP_ROWS		; a list or the map comes back as below the window, but there is none: the room stands alone for a moment, and then all of the screen is there at once. What
	sta map_first			; the options have still to send goes nowhere: these rows are the screen's again
	jmp under
@room:
	jsl behind_returns
	jmp take_back
@to_window:
	PUT WANT_WINDOW, pause_want
	lda pause_screen
	bne :+
	jsl behind_returns
	jmp take_back
:
	lda #0
	ldx #SCREEN_MAP_ROWS
	jsr menu_clear			; the next picture brings what stands behind the window (blank_draw)
	PUT P_WORDS, pause_state
	rts

; ---------------------------------------------------------------- layer 3 and the interface's variables, there and back

; keep: layer 3 into work RAM, some pieces in each frame, once all that the picture has still to send has been sent. Then the sprite cells of an open
; screen (over_saves) and the interface's variables (put_by), and what was asked for comes: the window or the options. Changes u_a to u_d.
keep:
	jsl over_changes
	bcs @wait
	lda save_state			; the image of a saved game is in use
	bne @wait
	jsr settled
	bcs @again
	lda #ALL_PIECES
	sta <u_c
	ldx #UP_SAVE_VRAM
	ldy #UP_SAVE_CGRAM
	jsr pieces
	bcs @wait
	jsl over_saves
	bcs @wait
	jsr put_by
	lda pause_first
	bne kept
	PUT P_FIXED, pause_state
@wait:
	rts
@again:
	lda pause_first
	sta pause_piece
	jsl over_again
	rts

; fixed: the interface's own tiles, where the credits have their letters; then as `kept`. Changes A, X.
fixed:
	ROOM_OR 2, (TILES_FIXED + TILES_MENU) * 16, full
	UPLOAD ui_tiles, UP_VRAM, VRAM_BG3_CHR, TILES_FIXED * 16
	UPLOAD menu_tiles, UP_VRAM, VRAM_BG3_CHR + TILE_MENU * 8, TILES_MENU * 16
kept:	; layer 3 is saved: the window or the options
	lda pause_want
	cmp #WANT_OPTIONS
	bne :+
	jmp options_begin
:
	PUT P_WORDS, pause_state
full:
	rts

; under: a list or the map comes back under the window: the window and the room stand until all else is there, so there is no picture without either.
; first: all that does not show comes back (P_FIRST), last: what the window and the display stood on, in one packet (P_LAST). Change u_a to u_d.
under:
	jsl behind_returns
	PUT 0, pause_piece
	PUT P_FIRST, pause_state
	lda water_here
	cmp #HERE_WATER
	bne first
	PUT WATER_OURS, water_lost	; it goes first, and with it its cells beside the display, whose tiles are the list's
	rts
first:
	jsl over_first
	bcs full
	jsr take_back			; the next picture is drawn with the list
	PUT LAST_BEGINS, pause_piece
	PUT P_LAST, pause_state
	rts
last:	; all that the window and the display stood on, in one packet
	jsl over_last
	bcs full
	PUT 0, pause_shown
	bra has_come

; back: the pieces the other way: layer 3 comes back (P_BACK). When it is there, has_come looks whether the option "Outline" has changed: then words
; without a box (edge) and a stage's name (name) are drawn anew before anything shows. Changes u_a to u_c.
back:
	lda #ALL_PIECES
	sta <u_c
	ldx #UP_VRAM
	ldy #UP_CGRAM
	jsr pieces
	bcs not_yet
has_come:
	jsr name_differ			; a stage's name: the interface draws it again by itself
	lda #0
	rol
	pha
	jsr words_differ
	pla
	bcs @words
	beq is_back
	PUT P_NAME, pause_state
	rts
@words:
	PUT P_EDGE, pause_state
not_yet:
	rts
; edge: the words that stand there get their edge or lose it: the talk's lines. words_again is asked only when they differ: without a box it would
; wait for ever. Changes u_a to u_e, u_ptr.
edge:
	jsr words_again
	bcs not_yet
; name: ... and a stage's name, until it has been drawn and sent.
name:
	jsr name_waits
	bcs not_yet
is_back:
	lda water_here
	cmp #HERE_WATER
	bne :+
	lda box_on			; the Core's water came back with layer 3, but beside a box, where the window has had its tiles
	ora fade_state
	sta water_lost
:
	lda pause_want
	cmp #WANT_GAME
	bne :+
	PUT P_OVER, pause_state
	rts
:
	PUT P_WORDS, pause_state
	rts

; settled: has the picture's own part of this packet left layer 3 alone? Out: carry clear = yes. The first frames of a pause may still bring what did not
; fit before. A refusal may have been a job for layer 3, but not for ever; and a job that still comes then is the same one in every picture (the fade
; behind the credits while it moves): it lies in front of ours in the packet, so what is saved is what it brings. Changes A, X, pause_patience.
PATIENCE	= 16
settled:
	lda sh_refused
	cmp pause_refused
	bne @no
	lda <pkt_base
	clc
	adc #PKT_JOBLIST
	tax
@job:
	cpx <up_next
	beq @yes
	lda f:BWRAM + JOB_BANK,x
	bpl @other			; not to video memory
	lda f:BWRAM + JOB_DEST,x
	cmp #VRAM_BG3_MAP
	bcc @other
	cmp #VRAM_BG3_MAP + 64 * 32
	bcc @no
	cmp #VRAM_BG3_CHR
	bcc @sprites
	cmp #VRAM_BG3_CHR + 512 * 8
	bcc @no
	bra @other
@sprites:	; a list that is still opening sends its pictures: over_saves would keep them in part
	cmp #VRAM_OBJ_CHR
	bcc @other
	lda pause_screen
	beq @other
	cmp #SCREEN_CREDITS
	bne @no
@other:
	txa
	clc
	adc #JOB_BYTES
	tax
	bra @job
@no:
	lda pause_patience
	beq @yes
	dec
	sta pause_patience
	sec
	rts
@yes:
	clc
	rts

; pieces: jobs from pause_piece on, before number u_c. In: X, Y = kind of job for video memory, for the colours. Out: carry set = not all yet.
; Changes A, X, u_a, u_b, pause_piece.
pieces:
	stx <u_a
	sty <u_b
	lda #^KEEP_LAYER
	sta <up_bank
@next:
	lda pause_piece
	cmp <u_c
	bcs @done
	cmp #PIECE_COLOURS
	beq @colours
	ldx <up_left
	cpx #KEEP_PIECE + JOB_COST + SAVE_COST
	bcc @full
	xba				; * 1024
	asl
	asl
	adc #.loword(KEEP_LAYER)
	sta <up_src
	lda pause_piece
	cmp #PIECE_MAP
	bcs :+
	xba				; * 512
	asl
	adc #VRAM_BG3_CHR
	bra @place
:
	sbc #PIECE_MAP
	xba
	asl
	adc #VRAM_BG3_MAP
@place:
	sta <up_dest
	lda #KEEP_PIECE
	sta <up_size
	lda <u_a
	bra @send
@colours:
	ldx <up_left
	cpx #64 + JOB_COST + SAVE_COST
	bcc @full
	lda #.loword(KEEP_LAYER) + PIECE_COLOURS * KEEP_PIECE
	sta <up_src
	stz <up_dest
	lda #64
	sta <up_size
	lda <u_b
@send:
	jsl fupload
	bcs @full
	lda <up_left			; saving takes the main CPU longer. Giving back does not, but it may pay the same
	sbc #SAVE_COST - 1		; carry is clear
	sta <up_left
	MORE pause_piece
	bra @next
@full:
	sec
	rts
@done:
	clc
	rts

; put_by: the interface's variables and the rows of the screen into their safe place. From now on nothing of it shows, and the screen's rows are empty.
; Changes u_b.
.macro MOVE from, to, bytes
	ldx #.loword(from)
	ldy #.loword(to)
	lda #(bytes) - 1
	mvn #^(from), #^(to)
.endmacro
put_by:
	phb
	MOVE BWRAM + UI_MAP, KEEP_ROWS, 16 * UI_MAP_ROW
	MOVE BWRAM + UI_MAP + 16 * UI_MAP_ROW, KEEP_ROWS_2, 12 * UI_MAP_ROW
	MOVE menu_vars, KEEP_MENU, MENU_VARS_BYTES
	MOVE SCREEN_MEMORY, KEEP_SCREEN, KEEP_SCREEN_BYTES
	MOVE UI_CHIP, KEEP_UI, UI_CHIP_BYTES
	plb
	; Where a fade moves, the room must not show through where the fade was; and the credits' figures and pictures are half of what their room
	; shows. So nothing of the room shows then, as behind a complete fade: the game draws none of its sprites in such a frame (frame.s, covered),
	; and the sprites that are left are the options' own, SUPER on the page "Title Screen". take_back brings the fade's own state back.
	ldx #LAYERS_ALL
	lda menu_on
	cmp #SCREEN_CREDITS
	beq @black
	lda fade_state
	beq :+
@black:
	lda #FADE_DONE
	sta fade_state
	ldx #LAYERS_FADED
:
	txa
	sta pause_layers
	stz box_on
	stz prompt_on
	stz picture_on
	lda #SCREEN_BLANK
	sta menu_on
	lda #0
	sta page_any
	sta page_fields
	ldx #SCREEN_MAP_ROWS
	jsr menu_clear
	PUT 1, pause_kept
	rts

; take_back: all of it back (menu_on, box_on and the others are what they were), and layer 3 begins to come: P_BACK.
take_back:
	jsl all_back
	rts

; sprites_wait: at the end of ui_begin in a pause. While layer 3 comes back over the room no part of it is seen yet, and the interface's sprites (a face, an item's picture, the
; weapons' icons) must not stand there without the box and the bars: they come with them, in one picture. So they are there only when all that is still missing has room in this packet.
; pause_bare then says that they are not, and layer_lacks that this picture is without layer 3 as well, even if all of it has come. Ends in RTL. Changes
; A, X, ui_kept, up_left, oam_next.
.segment "BWREST2" : far
pause_bare:	.res 2
HIDDEN_Y	= $F0			; src/platform/lines.inc
.import oam_high
.segment "CODE7"
; all_back: take_back's work, called far.
.import credits_part : far
all_back:
	phb
	MOVE KEEP_ROWS, BWRAM + UI_MAP, 16 * UI_MAP_ROW
	MOVE KEEP_ROWS_2, BWRAM + UI_MAP + 16 * UI_MAP_ROW, 12 * UI_MAP_ROW
	MOVE KEEP_MENU, menu_vars, MENU_VARS_BYTES
	MOVE KEEP_SCREEN, SCREEN_MEMORY, KEEP_SCREEN_BYTES
	MOVE KEEP_UI, UI_CHIP, UI_CHIP_BYTES
	plb
	lda menu_on
	cmp #SCREEN_CREDITS
	bne :+				; over the credits: the letters of the row that is on its way lay in UI_TEXT, where the options have had their words. So it is drawn once more
	lda #0
	sta credits_part
:
	; The fade has its own state again, and with it the game its sprites. Where the fade moves or the credits run they must not stand alone
	; in the frames until layer 3 is back: nothing shows in those.
	lda pause_layers
	cmp #LAYERS_ALL
	beq :+
	lda fade_state
	cmp #FADE_DONE
	beq :+
	PUT 0, pause_layers
:
	lda #0
	sta pause_kept
	sta rows_known			; the rows have come without map_touch
	lda pause_first
	sta pause_piece
	PUT P_BACK, pause_state
	lda water_here			; what comes back has the window's places empty: no water until the window is there and gone
	cmp #HERE_WATER
	bne :+
	PUT WATER_OURS, water_lost
:
	rtl

.export sprites_wait : far
sprites_wait:
	lda #0
	sta pause_bare
	lda pause_state
	cmp #P_BACK
	beq :+
	cmp #P_EDGE
	beq @wait
	cmp #P_NAME
	beq @wait
	rtl
:
	; When words that stand there without a box, or a stage's name, have to get their edge first or lose it (has_come), it lasts longer
	lda menu_on
	bne :+				; name_differ: a screen lies over the name
	lda name_left
	beq :+
	lda set_edge_off
	eor #1				; words_edge
	cmp name_edge
	bne @wait
:
	lda box_on
	beq :+
	lda box_border
	bne :+
	lda set_edge_off
	eor #1
	cmp box_edge
	bne @wait
:
	lda #PIECE_COLOURS
	sec
	sbc pause_piece
	tax
	lda <up_left			; without what the bars need (ui_kept): they go before the pieces
	sec
	sbc #64 + JOB_COST + SAVE_COST
@piece:
	bcc @wait
	dex
	bmi @there
	sbc #KEEP_PIECE + JOB_COST + SAVE_COST
	bra @piece
@there:	; the room's own pictures come in between, and in a full room they would take it: so the game has to leave this for us, too. ui_end gives it back
	pha
	lda <up_left
	sec
	sbc 1,s
	clc
	adc ui_kept
	sta ui_kept
	pla
	sta <up_left
	rtl
@wait:
	ldx <oam_next			; they stand at the lower end of the table, and nobody else has added any yet
	bra @next
@hide:
	dex
	dex
	dex
	dex
	lda #HIDDEN_Y << 8
	sta f:BWRAM,x
@next:
	cpx <pkt_base
	bne @hide
	stx <oam_next
	lda #$AAAA			; and the next in their places are "16x16, x below 256" again (sprites_begin)
	.repeat 16, i
	sta <oam_high + i * 2
	.endrepeat
	lda #1
	sta pause_bare
	rtl

; layer_lacks: Out: carry set = layer 3 must not show in this picture: a part of it, or its new edge, is still to come. Ends in RTL. Changes A.
layer_lacks:
	lda pause_bare
	bne @lacks
	lda pause_state
	cmp #P_EDGE
	beq @lacks
	cmp #P_NAME
	beq @lacks
	cmp #P_BACK
	beq @lacks
	clc
	rtl
@lacks:
	sec
	rtl

; ---------------------------------------------------------------- texts
.segment MENU_DATA
	.define TEXT(name, words) name: .byte words, 0
	TEXT t_continue, "Continue"
	TEXT t_options, "Options"
	TEXT t_title, "Main Menu"		; to the title
	.res 3				; free
	TEXT t_sure, "Are you sure?"
	TEXT t_yes, "Yes"
	TEXT t_no, "No"
; The plain frame's corner at the top and its side, both on the left: colour 1 = the ground, 3 = orange. The others are these, turned
plain_tiles:
	.word $00FF, $00FF, $00FF, $7FFF, $40FF, $40FF, $40FF, $40FF
	.word $40FF, $40FF, $40FF, $40FF, $40FF, $40FF, $40FF, $40FF
.assert * - plain_tiles = PLAIN_BYTES, error
; Rows are the window's own
page_menu:
	PAGE
	PAGE_FIELD t_continue, 6, COL_TEXT, 1, 0
	PAGE_FIELD t_options, 6, COL_TEXT, 3, 0
	PAGE_FIELD t_title, 7, COL_TEXT, 5, 0
	PAGE_END
.assert page_column * 32 <= WORDS_BYTES, error, "the menu's words"
page_sure:
	PAGE
	PAGE_FIELD t_sure, 10, COL_HAND, 1, 0
	PAGE_FIELD t_yes, 3, COL_TEXT, 3, 0
	PAGE_FIELD t_no, 2, COL_TEXT, 5, 0
	PAGE_END
.assert page_column * 32 <= WORDS_BYTES, error, "the question's words"
