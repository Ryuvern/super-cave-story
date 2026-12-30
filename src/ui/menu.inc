; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What the screens around the game share: menu.s and the files of the single screens.
;
; The rule for all routines of these files: SA-1, A16, X16, D = $3000, DB = 0. They change A, X, Y. Names without a remark end in RTS and lie in the
; interface's bank (UI_CODE); a name that is declared `far` and is a routine ends in RTL. What else is lost stands in the head of each routine under
; "Changes", with what the routines change that it calls. Not said again there: whoever queues a job writes up_src, up_bank, up_dest and up_size,
; and the job takes its bytes from up_left.
.ifndef MENU_INC
MENU_INC = 1
.include "ui.inc"
.include "menu_gen.inc"
.include "host.inc"
.include "save.inc"
.import up_left

; ---------------------------------------------------------------- memory
MENU_SPRITES	= $414840		; behind the blocks of the largest room and a boss's cells: the room's sprites while it stands still: 128 of x, y, tile word. In y: bit 15 = 8x8, bits 8 to 12 = its class (spr_who)
MENU_SPRITE_BYTES = 6
FROZEN_HIDDEN	= $4000			; in the y word
FROZEN_TAKEN	= $2000			; ... its cells or colours are the screen's as long as it is open
MENU_BLOCKS	= MENU_SPRITES + 128 * MENU_SPRITE_BYTES	; how many of them use each block of 8 cells: 16 words
MENU_PALETTES	= MENU_BLOCKS + 16 * 2	; ... and each sprite palette: 8 words
SLIDE_TO	= 16			; items_slide of the list of items when its labels are at their place
SCREEN_MEMORY	= MENU_PALETTES + 8 * 2	; variables of the screen that is open: each screen gives them their first value when it opens
SCREEN_MEMORY_END = WALL_MAP
KEEP_TILES	= $7F0000		; work RAM of the main CPU: borrowed blocks, 1 KB each, and ...
KEEP_COLOURS	= KEEP_TILES + $1800	; ... borrowed palettes, 32 bytes each
BLOCKS_MAX	= 6
KEEP_BANK	= ^KEEP_TILES		; lend.s: pictures of the shots, and their palette
KEEP_PICTURE	= .loword(KEEP_COLOURS) + 6 * 32
KEEP_PICTURE_BYTES = 2 * 192 + 32
KEEP_FACE	= KEEP_PICTURE + KEEP_PICTURE_BYTES
KEEP_FACE_BYTES	= 64 + 256 + 192
; What the pause's words take in the rooms with the Core's water, whose own tiles begin in the middle of the usual ones: 26 of those, and the rest here. Without a box and a fade
; nobody has these (pause.s, over.s)
WORDS_USUAL	= 26
WORDS_WATER	= TILE_TEXT + 128
WORDS_WATER_TILES = 21 * 2 - WORDS_USUAL

.define MENU_DATA "CODE7"		; the bank of tables and small pictures
MENU_BANK	= $C7
MENU_LONG	= MENU_BANK << 16

; SCREEN_VARS from: the lines SCREEN_VAR name, bytes that follow share SCREEN_MEMORY with the other screens' from this place on.
; What a screen has to know when it opens again, or what another one reads, is in BWREST.
.macro SCREEN_VARS from
screen_var	.set SCREEN_MEMORY + (from)
.endmacro
.macro SCREEN_VAR name, bytes
name		= screen_var
screen_var	.set screen_var + (bytes)
	.assert screen_var <= SCREEN_MEMORY_END, error, "too many variables for one screen"
.endmacro
.global menu_leaving : far		; LEAVES_...: the open screen has been left, but its picture stands until the room can be shown whole. menu_open clears it
LEAVES_GIVES	= 1			; what the screen has borrowed goes back into the picture chip. No script and no text goes on meanwhile
LEAVES_GIVEN	= 2			; all of it is on its way
LEAVES_SEEN	= 3			; the room's sprites are all in this picture
LEAVES_NOTED	= 4			; ... and in the one before, for a screen that follows
MAP_VARS	= 56			; the map opens from the list of items, which comes back afterwards: behind the list's variables

; ---------------------------------------------------------------- which screen is open: menu_on, offset in the tables of menu.s
SCREEN_MAP	= 4
SCREEN_WARP	= 6
SCREEN_TITLE	= 8
SCREEN_FILES	= 10
SCREEN_OPTIONS	= 12
SCREEN_FILES_SAVE = 16			; only in menu_next: the saved games, to save
SCREEN_FILES_FAILED = 22		; only in menu_next: the same, to say that this cartridge keeps no data
SCREEN_BLANK	= 16			; only in menu_on: nothing but the room's sprites. The pause has made room for its window
SCREEN_FILM	= 18			; the falling island, and the black behind the opening
SCREEN_OPENING	= 20			; only in menu_next: the opening runs, and the game with it
FOR_NOTHING	= 3			; files_mode: saving, but the write without a list has failed: the list says so and closes

; The words "Saving", "Repairing Save" and "Repair Failed" as a text of a page (saving_text): at its right end, beside "Back" or the list's hint
SAVING_COLS	= 11
COL_SAVING	= 30 - SAVING_COLS

; ---------------------------------------------------------------- lists of a screen's text: see page_draw
FIELD_BYTES	= 8			; see field_draw
FIELD_TEXT	= 0			; address in MENU_BANK, or TEXT_OWN + number
FIELD_COLUMNS	= 2			; byte
FIELD_TILES	= 3			; byte: first column of the text tiles
FIELD_PLACE	= 4			; word: place in the map, row * 64 + column * 2
FIELD_X		= 6			; word: points from the left edge to the first letter, and FIELD_GREY or FIELD_REPRISE for the map
FIELD_GREY	= 2 << 10		; palette 2, whose colours each screen chooses (menu_colours): on the options' pages PAGE_GREY
FIELD_LIGHT	= 3 << 10		; palette 3, on the options' pages alone: PAGE_LIGHT, for the explanations
FIELD_REPRISE	= $8000			; ... palette 2 while the soundtrack that plays has no reprise (options.s, reprise_plays)
PAGE_FIELDS	= 32			; at most in one page
; A list of fields starts with PAGE and ends with PAGE_END. One field: address of its text, or TEXT_OWN + number for a text that the
; screen makes; columns of 8x16 points; column and row of the map; x of the first letter. The tiles are counted here.
TEXT_OWN	= $FF00
PAGE_LAST	= $FFFF
.macro PAGE
	page_column .set 0
.endmacro
.macro PAGE_FIELD text, columns, col, row, xpos
	.addr text
	.byte columns, page_column
	.word (row) * 64 + (col) * 2, xpos
	page_column .set page_column + columns
.endmacro
.macro PAGE_END
	.word PAGE_LAST
	.assert TILE_FREE + page_column * 2 <= 512, error, "too many columns of text in this page"
.endmacro

; ---------------------------------------------------------------- macros
.macro PUT value, place			; a number into a variable in cartridge RAM. Changes A
	lda #value
	sta place
.endmacro
.macro MORE place			; one more in a variable in cartridge RAM. Out: A = the new number
	lda place
	inc
	sta place
.endmacro

; UPLOAD source, kind, dest, size: queue one job. The caller has looked for room. Out: carry set = refused, and nobody asks again. Changes A, X.
.macro UPLOAD source, kind, dest, size
	lda #.loword(source)
	sta <up_src
	lda #^(source)
	sta <up_bank
	lda #dest
	sta <up_dest
	lda #size
	sta <up_size
	lda #kind
	jsl fupload
.endmacro

; ---------------------------------------------------------------- unpack.s: pictures that lie packed in the ROM
.global unpack_free : far
FREE_MEMORY	= WALL_MAP		; without a room nobody has the walls: the title and the film unpack there
FREE_TITLE	= FREE_MEMORY		; the title's tiles, ...
FREE_WALKER	= FREE_MEMORY + $1000	; ... who stands beside its choice, ...
FREE_SUPER	= FREE_MEMORY + $1800	; ... and SUPER: each has its own place, because the packet before may still be on its way
FREE_MEMORY_END	= $418B00		; behind it lie the pool of the small things (src/engine/memory.inc) and what turns.s keeps: both outlast a screen

; ROOM_OR jobs, bytes, where: jump there when the packet cannot take that much more
; Changes A. It asks for bytes only: the places in the list of jobs are not counted (that is ROOM_FOR_JOBS in lend.s).
.macro ROOM_OR jobs, bytes, where
	lda <up_left
	cmp #(jobs) * JOB_COST + (bytes)
	bcs :+
	jmp where
:
.endmacro

; ---------------------------------------------------------------- sky.s: what stands behind the title. sky_shown:
SKY_NONE	= 0
SKY_PLAIN	= 1			; the original's grey
SKY_MOON	= 2

; ---------------------------------------------------------------- super.s: SUPER over the name of the game
.global super_look : far		; which one is seen on the title. Out: A = 0, zero flag: none
.global super_send : far, super_sprites : far				; the title's
.global super_page : far, super_page_draw : far, super_page_close : far, super_page_sprites : far	; the options'
OPTIONS_BYTES	= 58			; all that the options and their pages have: the pause keeps so many of the screen below
CONTROLS_AT	= 50			; the last of them: controls.s
SCREEN_VARS 8				; behind the options' own
SCREEN_VAR super_is, 2			; what the page shows, as super_look has it
SCREEN_VAR super_kept, 2		; not 0: a room is behind the page, and what the word's cells and colours had there is saved
SCREEN_VAR super_open, 2		; not 0: ... and layer 3 has its holes for the word
.assert screen_var <= SCREEN_MEMORY + 16, error, "soundtest.s has its variables behind these"
KEEP_SUPER	= $7F5080		; work RAM: that. Behind what the pause saves of layer 3

; ---------------------------------------------------------------- soundtest.s: the page "Sound Test" of the options. Three calls for whoever has a line for it, and
; four hooks in options.s
.global sound_test_open			; from a step: the page opens in place of the lines. Not while sound_test_busy
.global sound_test_busy			; Out: zero flag clear = the sound part has still to be told something. The options close when it is set
.global sound_test_goes_on		; first in each step of the options
.global sound_test_step, sound_test_draw	; in place of the options' own while the page is there
.global sound_test_text			; the texts from TEXT_TEST on
.global test_on : far, test_order : far
TEST_OPENS	= 2			; test_on, 0 = the page is not there. It waits for room to draw
TEST_OPEN	= 4
TEST_CLOSES	= 6			; the options have to draw their lines again
TEXT_TEST	= $80

; ---------------------------------------------------------------- controls.s: which button does what
.global button_name			; In: A = NAME_.... Out: X = address of the name in MENU_BANK of the button that has this job now. Keeps Y
NAME_YES	= 0			; jump
NAME_MAP	= 3
NAME_BEFORE	= 4			; previous weapon
NAME_AFTER	= 5			; next weapon
NAME_NO		= 6			; away from here

; ---------------------------------------------------------------- pause.s
; pause_state: offsets in the table of menu_pause_draw. saving.s reads them, too
P_NONE		= 0
P_WORDS		= 2			; the page's words and the window are sent
P_SHOWN		= 4			; ... and are there: buttons count
P_AWAY		= 6			; the window goes
P_KEEP		= 8			; layer 3 is saved
P_FIXED		= 10			; ... and the credits' letters lay where the interface has its own tiles
P_OPTIONS	= 12
P_BACK		= 14			; layer 3 comes back
P_OVER		= 16			; all is as it was: the next frame is the game's
P_WATER		= 18			; the Core's water comes back into the window's places
P_EDGE		= 20			; words without a box are drawn again: the option for their edge has changed
P_NAME		= 22			; ... and a stage's name
P_FIRST		= 24			; a list or the map comes back: first all that does not show, while the window stands ...
P_LAST		= 26			; ... and in one packet the window's own places and the colours
; pause_want: what follows when the window has gone, or layer 3 is saved, or is back
WANT_WINDOW	= 0
WANT_OPTIONS	= 1
WANT_GAME	= 2
.global pause_state : far, pause_want : far, pause_row : far, pause_shown : far

; ---------------------------------------------------------------- menu.s
.global menu_pressed : far		; buttons of this step
.global menu_open			; A = SCREEN_...
.global menu_close			; the room is as it was in the next frame; the game goes on. Carry set = not yet: try again in the next frame
.global menu_frame_rows			; A = first row, X = last row of the frame
.global menu_row			; X = 32 map entries in MENU_BANK, A = row
.global menu_clear			; A = first row, X = the row after the last
.global menu_rows_free			; until the last packet has read the rows: before writing into them without menu_clear. Changes A
LIST_SHIFTED	= 8			; the list of items: from this row on it stands four lines lower than the row says ...
LIST_BOTTOM	= 18			; ... and its lower edge
.global freeze				; note the room's sprites; the rectangle cover_... hides those behind it
.global cover_x0 : far, cover_y0 : far, cover_x1 : far, cover_y1 : far
.global borrow, borrow_blocks, borrow_leave	; A = blocks of 8 sprite cells, X = palettes
.global block_tiles : far, borrowed_palettes : far	; what it found: first tile of each block, numbers of the palettes
.global borrow_send			; queue the savings; carry set = not all yet
.global give_back_start			; before the first give_back
.global give_back			; queue the way back; carry set = not all yet
.global room_whole			; carry clear = the room can be shown whole: the screen may close
.global frozen_cover			; A = FROZEN_HIDDEN or 0: hide what is behind cover_..., or show it again
.global moved : far
.global menu_alone : far
.global send_pair
.global frozen_draw, frozen_all	; the room's sprites; the second one gives none of them to the line manager
.global menu_number			; A = number, X = place in UI_MAP of its last digit, Y = 0 on the frame, 2 on the selector
.global hand, no_hand			; A = row, X = column
.global item_colours, icon_send, item_send, item_attr	; see menu.s
; Pages of text
.global page_start			; X = list of fields in MENU_BANK
.global page_touch			; A = number of a field: draw it again
.global reprise_plays			; carry set = the soundtrack that plays has a reprise for the credits. Keeps A, X, Y
.global page_draw			; carry set = not all yet
.global page_map			; the fields' map entries once more
.global page_any : far
.global menu_colours			; A = colour of the weapon selector, X = of the item selector: palettes 2 and 4
.endif
