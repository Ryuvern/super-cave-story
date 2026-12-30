; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The title: new game, load, options. The original's routine: 0x40F9B0. Everything stands where the original has it, 32 points further
; left and 8 higher; "Options" and the way back from it are ours. sky.s has what stands behind it.
;
; Its way: it opens in the dark; title_draw sends one thing in each frame (title_ready counts them), and in the picture in which the words come the
; light goes on.
; A choice opens another screen, or ends in "black": no words and no song for a moment (title_black), and then the game begins.
; The rule for all routines (registers, D, DB, "Changes") stands at the head of menu.inc.
.include "menu.inc"
.export title_step, title_draw, title_sprites, title_regions, title_back, title_load
.export title_open, title_other
.import load_open, options_open
.import fade_reset, draw_clock
.import files_own : far, enter_saved, saving_long
.import sky_close, sky_load, sky_shown : far, sky_due : far, sky_wait : far

NEW		= 0			; title_at
LOAD		= 1
OPTIONS		= 2
CHOICES		= 3

ROW_LOGO	= 3			; rows of the map. title_regions moves what does not stand on the grid of 8 points
COL_LOGO	= 7
ROW_NEW		= 15
ROW_LOAD	= 17
ROW_OPTIONS	= 20
COL_CHOICE	= 13
ROW_MAKER	= 23
COL_MAKER	= 6
ROW_RECORD	= 9			; of the counter's record while SUPER is shown, and
COL_RECORD	= 2			; its columns, as status.s has them
RECORD_CELLS	= 9
LOAD_Y		= 140
WALKER_X	= 84
WALKER_Y	= 119			; beside "New"
CHOICE_STEP	= 20			; from one choice to the next

CELL_WALKER	= CELL_TILE 64
PAL_WALKER	= 3
PAL_EDGE	= 4			; all its colours are the edge's
WALKER_BYTES	= 3 * 64		; three upper halves
.assert FREE_TITLE + TITLE_TILES * 16 <= FREE_WALKER && FREE_WALKER + 2 * WALKER_BYTES <= FREE_SUPER, error, "the title's unpacked pictures"

DEAF		= 9			; steps without buttons at the start: the original looks at them from its tenth step on
BLACK		= 40			; steps of silence before the game begins. The original has 50 of them, black, and shows the room at once. Ours is loaded
					; behind the blue in at most 20 pictures more, and is there no later than after 50 and a dark screen

.segment "BWREST1" : far
title_at:	.res 2
title_who:	.res 2			; 0 Quote, 1 Curly, 2 Toroko, 3 King, 4 Sue
title_time:	.res 2			; steps until buttons count
title_walk:	.res 2			; 0-39
title_ready:	.res 2			; 0 = the last screen goes, 1 and 2 = pictures are sent, THERE = all are there; one more = the words are, too, and the light is on
title_black:	.res 2			; steps of black that are left; 0 = none
.export title_at, title_ready : far, title_black : far
THERE		= 3			; in title_ready

.segment UI_CODE
.a16
.i16

; title_open: the title as the open screen, at the end of the opening (film.s). The host shows nothing of a room any more. The screen is dark until
; everything is there.
; Changes: u_a to u_d, u_ptr, and everything that the text box and the fade hold (box_reset, fade_reset).
title_open:
	jsl box_reset
	jsl cells_forget
	jsr fade_reset
	jsl fsave_finish
	jsr who_walks
	jsl host_song
	; With a saved game the hand is on "Load"
	lda #SAVE_SLOTS - 1
@slot:
	pha
	jsl fsave_look
	pla
	bcs @saved
	dec
	bpl @slot
	lda #NEW
	bra :+
@saved:
	lda #LOAD
:
	sta title_at
	PUT DEAF, title_time
	lda #0
	sta title_walk
	sta sky_shown
	PUT 2, sky_wait
	lda #$80
	jsl fscreen_set
	bra title_back

; who_walks: who walks on the title, and to which song: that depends on the counter's record. Out: title_who, A = the song. Changes X, Y.
who_walks:
	ldy #0
	lda set_best_time
	ora set_best_time + 2
	beq @quote
	lda set_best_time + 2
	bne @quote			; more than 65535 steps
@record:
	lda set_best_time
	tyx
	cmp f:@times,x
	bcs @quote
	iny
	iny
	cpy #4 * 2
	bne @record
@quote:
	tya
	lsr
	sta title_who
	tyx
	lda f:@songs,x
	rts
@times:	.word 18000, 15000, 12000, 9000		; a record below this many steps
@songs:	.word 24, 36, 40, 41, 2

; title_other: from the saved games, when something was erased: the record may be gone, and with it who walks and the song. Then as title_back.
; Changes u_b to u_d.
title_other:
	lda title_who
	pha
	jsr who_walks
	tay
	pla
	cmp title_who
	beq title_back
	tya
	jsl host_song
; title_back: from the options or the saved games: the title's own screen again, with the hand where it was; its pictures are sent anew. Changes u_b,
; u_c, u_d.
title_back:
	lda #SCREEN_TITLE
	jsr menu_open
	lda #0
	ldx #UI_MAP_ROWS
	jsr menu_clear
	PUT 1, menu_alone
	sta sky_due			; the other screen has used the title's colours
	lda #0
	sta title_ready
	sta title_black
	rts

; ---------------------------------------------------------------- a step

; title_step: a step of the title: the choice, or the last moment before the game (title_black). Changes everything that the opened screen or the game
; changes.
title_step:
	lda title_black
	beq :+
	jmp @black
:
	; the walk of the figure beside the choice goes round in 40 steps
	lda title_walk
	inc
	cmp #40
	bcc :+
	lda #0
:
	sta title_walk
	; as long as title_time runs, no button counts
	lda title_time
	beq :+
	dec
	sta title_time
	rts
:
	lda menu_pressed
	bit #BUTTON_JUMP
	bne @take
	bit #PAD_UP
	beq @down
	lda title_at
	dec
	bpl @moved
	lda #CHOICES - 1
	bra @moved
@down:
	bit #PAD_DOWN
	beq @done
	lda title_at
	inc
	cmp #CHOICES
	bcc @moved
	lda #0
@moved:
	sta title_at
	lda #SOUND_CURSOR
	tsb ui_sound
@done:
	rts
@take:
	lda #SOUND_START
	tsb ui_sound
	lda title_at
	beq black
	cmp #LOAD
	bne :+
	jmp load_open
:
	jmp options_open

@black:
	dec
	sta title_black
	bne @done
	; The game begins
	lda #0
	sta menu_alone
	jsr menu_close
	bcc :+
	PUT 1, menu_alone		; no room for the colours: the same again in the next step
	sta title_black
	rts
:
	jsr sky_close
	lda title_at
	bne :+
	lda #$FFFF			; a new game has no saved game of its own yet
	sta files_own
	jsl host_new_game
	rts
:
	jmp enter_saved

; title_load: from the saved games: one was chosen, files_at. The title's screen comes back only for the moment before the game. Changes u_c, u_d.
title_load:
	PUT LOAD, title_at
	lda #SCREEN_TITLE
	jsr menu_open
; black: silence and nothing to be seen, then the game. The original's screen is black for that second; ours has the colour that the room comes out of, from
; here until it is there.
black:
	PUT BLACK, title_black
	jsl host_covers
	lda #0
	jsl host_song
	rts

; ---------------------------------------------------------------- drawing

; title_draw: until everything is there one thing is sent in each frame, title_ready says which: SUPER, the title's tiles, who walks, and then the words
; with the light. Before them the sky, in the dark (sky_wait). What finds no room comes in the next frame. Afterwards nothing is to be done.
; Changes: u_a to u_h, u_j, u_k, u_ptr.
title_draw:
	lda title_black
	bne @done
	lda sky_wait
	bne @dark
	lda title_ready
	asl
	tax
	jmp (@states,x)
@states:	.addr @super, @tiles, @who, @there, @done
	.assert THERE = 3, error
@dark:
	dec
	sta sky_wait
	bne @done
	jmp sky_load
@super:
	jsl super_send			; it goes and comes with the title
	bcs @done
	bra @first
@tiles:
	ROOM_OR 1, TITLE_TILES * 16, @done
	ldx #.loword(title_tiles)
	ldy #.loword(FREE_TITLE)
	jsl unpack_free
	UPLOAD FREE_TITLE, UP_VRAM, VRAM_BG3_CHR + TILE_TEXT * 8, TITLE_TILES * 16
@first:	; this one is on its way: in the next frame the one behind it
	MORE title_ready
@done:
	rts
@who:
	jsr walker
	bcs @done
	bra @first
@there:					; the words come in the same picture as SUPER and who walks: title_sprites, a moment ago, has drawn both
	jsr draw
	lda #15
	jsl fscreen_set
	bra @first

; walker: the pictures and colours of who stands beside the choice (title_who). Out: carry set = no room, nothing happened. Changes u_j, u_k.
walker:
	ROOM_OR 4, 2 * WALKER_BYTES + 2 * 32, @full
	UPLOAD title_edge_colours, UP_CGRAM, 128 + PAL_EDGE * 16, 32
	; his colours, one of the palettes
	lda title_who
	xba				; * 32
	lsr
	lsr
	lsr
	clc
	adc #.loword(title_walker_colours)
	sta <up_src
	lda #^title_walker_colours
	sta <up_bank
	lda #128 + PAL_WALKER * 16
	sta <up_dest
	lda #32
	sta <up_size
	lda #UP_CGRAM
	jsl fupload
	; his picture: it is packed, and unpacked where a room has its walls
	lda title_who
	asl
	tax
	lda f:title_walkers_at,x
	tax
	ldy #.loword(FREE_WALKER)
	jsl unpack_free
	lda #.loword(FREE_WALKER)
	sta <up_src
	lda #^FREE_WALKER
	sta <up_bank
	lda #VRAM_OBJ_CHR + CELL_WALKER * 16
	sta <up_dest
	lda #WALKER_BYTES
	jmp send_pair
@full:
	sec
	rts

; picture: some rows of a table into the map. In: X = its address in MENU_BANK, u_c = place in the map, A = columns, Y = rows. Changes u_a, u_c, u_d,
; u_e.
picture:
	sta <u_d
	sty <u_e
@row:
	ldy <u_d
	phx
	lda <u_c
	sta <u_a
@cell:
	lda f:MENU_LONG,x
	inx
	inx
	phx
	ldx <u_a
	sta f:BWRAM + UI_MAP,x
	inx
	inx
	stx <u_a
	plx
	dey
	bne @cell
	pla
	lda <u_c
	clc
	adc #UI_MAP_ROW
	sta <u_c
	dec <u_e
	bne @row
	rts

.macro PICTURE name, row, col, columns, rows
	lda #(row) * UI_MAP_ROW + (col) * 2
	sta <u_c
	ldx #.loword(name)
	lda #columns
	ldy #rows
	jsr picture
.endmacro
; draw: all words of the title into the map, and the counter's record if there is one. Changes u_a to u_g; with a record hud_clock_on, hud_locked,
; hud_minutes, hud_seconds and hud_tenths are 0 afterwards.
draw:
	jsr map_touch_screen
	PICTURE title_logo, ROW_LOGO, COL_LOGO, TITLE_LOGO_COLS, TITLE_LOGO_ROWS
	PICTURE title_new, ROW_NEW, COL_CHOICE, TITLE_NEW_COLS, TITLE_NEW_ROWS
	PICTURE title_load_word, ROW_LOAD, COL_CHOICE, TITLE_LOAD_WORD_COLS, TITLE_LOAD_WORD_ROWS
	PICTURE title_options, ROW_OPTIONS, COL_CHOICE, TITLE_OPTIONS_COLS, TITLE_OPTIONS_ROWS
	PICTURE title_maker, ROW_MAKER, COL_MAKER, TITLE_MAKER_COLS, TITLE_MAKER_ROWS
	; The record: the counter's display, standing still
	lda set_best_time
	ora set_best_time + 2
	bne :+
	rts
:
	jsr record			; draw_clock draws the numbers of the game's counter, and only for somebody who has it: for this moment he has
	lda #1
	sta hud_clock_on
	sta hud_locked
	jsr status_forget
	jsr draw_clock
	stz hud_clock_on
	stz hud_locked
	stz hud_minutes
	stz hud_seconds
	stz hud_tenths
	; SUPER stands in its place: then it is below the name, at the same side
	jsl super_look
	beq @stays
	ldx #RECORD_CELLS * 2 - 2
@cell:
	lda f:BWRAM + UI_MAP + ROW_CLOCK * UI_MAP_ROW + COL_RECORD * 2,x
	sta f:BWRAM + UI_MAP + ROW_RECORD * UI_MAP_ROW + COL_RECORD * 2,x
	lda #NOTHING
	sta f:BWRAM + UI_MAP + ROW_CLOCK * UI_MAP_ROW + COL_RECORD * 2,x
	dex
	dex
	bpl @cell
@stays:
	rts

; record: the best time (steps of 1/50 s) in the counter's numbers: hud_minutes, hud_seconds, hud_tenths. At 100 minutes it stops. Changes u_a, u_b.
record:
	stz hud_minutes
	stz hud_seconds
	stz hud_tenths
	lda set_best_time
	sta <u_a
	lda set_best_time + 2
	sta <u_b
@minute:
	lda <u_a
	sec
	sbc #3000			; the steps of a minute
	tax
	lda <u_b
	sbc #0
	bcc @second
	sta <u_b
	stx <u_a
	inc hud_minutes
	lda hud_minutes
	cmp #100
	bcc @minute
	rts
@second:
	lda <u_a
:
	cmp #50
	bcc :+
	sbc #50
	inc hud_seconds
	bra :-
:
	cmp #5
	bcc :+
	sbc #5
	inc hud_tenths
	bra :-
:
	rts

; title_sprites: SUPER, and who walks beside the choice, in the first picture with the words already. Changes u_a to u_e.
title_sprites:
	lda title_ready
	cmp #THERE
	bcc @done
	lda title_black
	bne @done
	jsl super_sprites
	lda title_at
	asl
	asl
	adc title_at
	asl
	asl
	.assert CHOICE_STEP = 20, error
	adc #WALKER_Y
	tay
	lda title_walk			; ten steps for each picture: 0, 1, 0, 2
	ldx #0
:
	sec
	sbc #20
	bcc :+
	inx
	inx
	bra :-
:
	cmp #$FFFF & -10		; the second half of the twenty
	bcc :+
	inx
:
	lda f:@frames,x
	and #$00FF
	asl
	clc
	adc #CELL_WALKER | PAL_WALKER << 9 | 3 << 12
	sta <u_a
	sty <u_b
	ldx #WALKER_X
	jsl fsprite16
	; Over the sky he has the words' edge: the same picture in the edge's colour behind him, one point further in each direction
	lda sky_shown
	cmp #SKY_MOON
	bne @done
	ldx #@edge_end - @edge - 4
@side:
	phx
	lda f:@edge + 2,x
	clc
	adc <u_b
	tay
	lda f:@edge,x
	tax
	lda <u_a
	clc
	adc #(PAL_EDGE - PAL_WALKER) << 9
	jsl fsprite16
	plx
	dex
	dex
	dex
	dex
	bpl @side
@done:
	rts
.macro SIDE to_right, down
	.word .loword(WALKER_X + to_right), .loword(down)
.endmacro
@edge:
	SIDE -1, -1
	SIDE 0, -1
	SIDE 1, -1
	SIDE -1, 0
	SIDE 1, 0
	SIDE -1, 1
	SIDE 0, 1
	SIDE 1, 1
@edge_end:
@frames:	.byte 0, 1, 0, 2

; title_regions: the title's lines in the list of regions (ui.s): "Load" stands four lines higher than its rows of the map, and a long word of saving.s
; comes from rows below the screen. Changes what region and region_screen change (ui.s).
title_regions:
	lda title_ready
	cmp #THERE + 1
	bcc @done			; nothing is there to be moved
	lda #LOAD_Y - 4
	jsr region_screen
	lda #4
	jsr @empty
	lda #16
	ldx #0
	ldy #ROW_LOAD * 8
	jsr region
	lda #4
	jsr @empty
	jsr saving_long			; "Repairing Save" stands between "Options" and the maker's name: its rows lie below the screen
	bcc @done
	phx
	phy
	jsr region_screen
	ply
	pla
	ldx #0
	jmp region
@empty:
	ldx #0
	ldy #ROW_EMPTY * 8
	jmp region
@done:
	rts
