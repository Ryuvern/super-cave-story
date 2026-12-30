; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The credits: a list of names that climbs half a point in each step, small figures beside the names, and big pictures that slide in
; from the left. convert/ending.py lays out the list and writes the data.
;
; The game goes on behind the list, so this is not a screen that owns the frame: menu_frame lets the game run, ui_begin and ui_end call
; the routines below in place of the status display's. The original's routines: 0x40D5C0 (the list), 0x40CF90 (its movement), 0x40D2D0
; (the pictures).
;
; Text: layer 3. Its map is a ring of 64 rows that scrolls; a row is drawn when it is about to come in from below. Figures: sprites.
; Big pictures: layer 2, in the empty stage 0. A fade covers the room but not the list, so the cells of the map that hold no
; letter show 64 cells that are drawn again in each step of a fade: they do not scroll with the list.
; A letter is white, the second plane alone. Round it stands an edge one point wide in the fade's dark blue, the first plane alone: the
; font has it ready made, and where it meets the white of a neighbour the white stays. A cell with nothing but edge counts as one with letters.
; The panel: the original shows the rooms behind the list only from the middle of its screen on. Ours begins them at CREDIT_EDGE. In front of it, in the
; rows of the list that can be seen together with a room, every point of layer 3 that is no letter is dark blue, too, but where a figure has a point: so
; nothing of the room, its sprites and its fade is seen there. Other rows leave the place to the big pictures. The converter knows the rows.
;
; The rule for all routines (registers, D, DB, "Changes") stands at the head of menu.inc. Those named menu_credits_... are called far and end in RTL.
; All tables of the list lie in one bank, CREDITS_BANK, so an offset in it says which line or figure is meant: credits_line, credits_first and the
; others are such offsets. The tables stand in the order in which their things come up from below.
.include "menu.inc"
.include "snes.inc"
.include "credits_gen.inc"
.include "points.inc"
.export credits_open, credits_step, credits_climbed, credits_draw, credits_sprites, credits_regions
.import colour_screens : abs		; the colour effects': TS and TMW of this frame

MCNT	= $2250
MA	= $2251
MB	= $2253
MR	= $2306

CREDITS_BANK	= credits_bank_0 & $FF0000	; the linker has written whole addresses into the tables: what else stands in the bank does not matter
LIST_START	= 240			; so far below the top is the start of the list before the first step
.assert CLIMB_START = LIST_START + 1, error, "the main CPU's height of the list"
LINE_FIRST	= 1			; rows of a letter that are used, with its edge
LINE_LAST	= 12
LINE_ROWS	= LINE_LAST - LINE_FIRST + 1
.assert LINE_ROWS = 12, error, "the font has 12 rows of each letter"
LINE_RECORD	= 6			; y; x, letters; address of the text in this bank
LINE_NARROW	= $80			; with the letters: each has its own width
FIGURE_RECORD	= 10			; y; x, parts (a bit for each that is not empty); word of the sprite table: first cell, palette, in front; address; bank, its colours
FIGURE_H	= 24
FIGURE_PALETTE	= 7 << 9		; of its word

; Cells of layer 3
FULL_CELL	= 1			; the panel's
RING_FIRST	= 2			; letters: these cells one after the other, then from the start again
RING_END	= 448
FADE_CELLS	= 448			; two for each of 32 rows
ROW_MOST	= 30			; cells with letters or edge in a row, at most
ROW_LEAD	= 8			; a row is drawn when it is so far below the screen: 16 steps are plenty for its two frames, and a cell is free again when its old row has left at the top
LAYER_ROWS	= SCREEN_H / 16		; rows of the fade
CREDIT_CELL	= 6 << 10 | $2000	; the palette of fade and letters, in front
.assert FADE_CELLS + 64 = 512, error

; Cartridge RAM: the text box is closed, and there is no stage name
LINES		= UI_TEXT		; 8 rows of 34 bytes, a bit for each point: the letters ...
LINE_STEP	= 34
EDGES		= LINES + 8 * LINE_STEP	; ... and the letters with their edge
COVERED		= EDGES + 8 * LINE_STEP	; a byte for each of the 32 columns: a figure stands there
CELLS		= COVERED + 32 + 2	; the row's new cells
ROW		= CELLS + ROW_MOST * 16	; the row of the map
FADE		= ROW + 64		; the 64 cells of the fade
.assert FADE + 1024 <= UI_MAP, error, "memory of the credits"

; Big pictures
PICTURE_COLUMNS	= 5			; it slides 40 points in a step
PICTURE_OUT	= 168			; hidden columns: 160, and 8 that are never seen
PICTURE_COLOURS	= 2 * 16		; palette 2
PICTURE_MOST	= 100			; cells in one frame

READY		= 3			; credits_ready: the map is prepared
ROOM_RECORD	= 6			; room; first step from which it counts; its list of figures
DARK_FRAMES	= 20			; three or four are enough for a screen full of figures

.segment "BWREST1" : far
credits_list:	.res 2			; the version of the list. Bit 0 = Curly was saved; bit 1 = its tables are those of the narrow letters: the option "Letters" said so as it was called

SCREEN_VARS 0
SCREEN_VAR credits_time, 2			; steps since the start, and half points that the list has climbed
SCREEN_VAR credits_stop, 2			; step in which the list stands still
SCREEN_VAR credits_v, 2			; row of the list at the top of the screen; it starts below 0
SCREEN_VAR credits_ready, 2
SCREEN_VAR credits_row, 2			; next row of the list to draw
SCREEN_VAR credits_part, 2			; ... not 0: its letters are drawn
SCREEN_VAR credits_cell, 2			; next free cell for letters
SCREEN_VAR credits_panel, 2			; the row belongs to the panel
SCREEN_VAR credits_line, 2			; offset of the first line of text that can still reach credits_row
SCREEN_VAR credits_font_on, 2			; the letters of the lines from the offset credits_from on (font_wanted), ...
SCREEN_VAR credits_font_before, 2		; ... and those of the lines before
SCREEN_VAR credits_from, 2
SCREEN_VAR credits_pitch, 2			; from a letter to the next one, where a line has not widths of its own
SCREEN_VAR credits_holes, 2			; offset of the first figure that can still reach credits_row
SCREEN_VAR credits_first, 2			; offset of the first figure that has not left the screen at the top, ...
SCREEN_VAR credits_loaded, 2			; ... the first one that is not in video memory yet
SCREEN_VAR credits_drawn, 2			; ... the same as it was when the figures were drawn last: what has been loaded since is not on the screen
SCREEN_VAR credits_dark, 2			; frames behind a door that waited for them
SCREEN_VAR credits_song, 2			; the next change of music
SCREEN_VAR credits_plain, 2			; the cells of the fade are empty
SCREEN_VAR picture_want, 2			; big picture that is wanted, that is in video memory, and how much of it is
SCREEN_VAR picture_have, 2
SCREEN_VAR picture_sent, 2
SCREEN_VAR picture_in, 2			; 1 = it comes or is there, 0 = it goes or is away
SCREEN_VAR picture_room, 2			; the room behind the list. Only 0, the empty one, leaves its memory to the big pictures
SCREEN_VAR picture_at, 2			; place, 0 outside to 4
SCREEN_VAR picture_shown, 2			; ... that the map in video memory has
SCREEN_VAR credits_known, 2			; sh_climbed when it was read last
SCREEN_VAR credits_ahead, 2			; steps that the list has climbed while the script stood behind a door
.export picture_in, picture_want, credits_part, picture_shown, picture_have, picture_room

.segment UI_CODE
.a16
.i16

; menu_credits_open: the list starts in the next frame. In: A = 1 when the story's flag 2000 is set, or 0.
; Changes A. The option "Letters" is asked here, for the whole of the credits.
.export menu_credits_open : far
menu_credits_open:
	sta credits_list
	lda set_narrow
	asl
	ora credits_list
	sta credits_list
	lda #SCREEN_CREDITS
	sta menu_next
	rtl

; menu_credits_picture: In: A = number of the big picture that slides in, 0 = the picture slides out. Changes A.
.export menu_credits_picture : far
menu_credits_picture:
	cmp #0
	beq @away
	sta picture_want
	lda #1
@away:
	sta picture_in
	rtl

; menu_credits_again: a new room has been loaded: figures and big picture must go into video memory again. In: A = its number. A room whose own things have
; the usual cells or palettes of the figures has a list of its own (convert/ending.py, SCENES).
; Changes A, X; the next picture begins to be unpacked again (points_again).
.export menu_credits_again : far
menu_credits_again:
	sta picture_room
	pha
	lda credits_list
	asl
	tax
	lda f:room_lists,x
	tax
@row:
	lda f:CREDITS_BANK,x
	bmi @usual			; the end of the table
	cmp 1,s
	bne @other
	lda credits_time
	cmp f:CREDITS_BANK + 2,x
	bcs @own
@other:
	txa
	clc
	adc #ROOM_RECORD
	tax
	bra @row
@own:
	lda f:CREDITS_BANK + 4,x
	bra @list
@usual:
	lda credits_list
	asl
	tax
	lda f:figure_lists,x
@list:
	tax
	pla
@figure:	; the first one that has not left the screen
	lda f:CREDITS_BANK,x
	cmp #$7FFF
	beq @here
	sec
	sbc credits_v
	bpl @here
	cmp #.loword(-FIGURE_H + 1)
	bcs @here
	txa
	clc
	adc #FIGURE_RECORD
	tax
	bra @figure
@here:
	txa
	sta credits_first
	sta credits_loaded
	lda #0
	sta credits_dark
	sta picture_have
	sta picture_sent
	sta picture_at
	sta picture_shown
	jsr points_again
	rtl
figure_lists:	.addr credits_figures_0, credits_figures_1, credits_figures_2, credits_figures_3	; by credits_list
room_lists:	.addr credits_rooms_0, credits_rooms_1, credits_rooms_2, credits_rooms_3

; menu_credits_cells: the loader has a new room's cells in memory and will send its sprites, a part of sprite memory without a gap: the figures that can be seen go with them, so they
; come with the room, and their colours right behind the room's. What lies behind the room's sprites goes as a piece of its own, from the first figure's row there to the last one's: what
; else stands there is nothing of this room (tools/data/pack.py), and no weapon is seen in the ending. In: A = where the first byte of sprite memory would lie in bank ^OBJECTS,
; X = the first byte of it that the loader sends, Y = the one behind the last. Changes A, X, Y, u_a to u_i, u_ptr.
CELL_ROWS	= 3
BEHIND		= .loword(OBJECTS) + 128 * 128	; the piece waits here for the main CPU: no room of the list has so many objects ...
BEHIND_BYTES	= 72 * 128			; ... and the loader's cells begin behind it: of these rooms none has more than 56 with its blocks, but for those that send all of sprite memory
.import room_number : far
.export menu_credits_cells : far
.export CREDITS_SCREEN : abs = SCREEN_CREDITS		; for src/sprites, weapon.s and cells.s: no weapon is sent while the list runs
menu_credits_cells:
	sta <u_a
	stx <u_b
	sty <u_g
	lda f:room_number
	jsl menu_credits_again
	stz <u_d			; the palettes that are on their way, a bit each
	stz <u_h			; the piece: its end, 0 = there is none ...
	lda #$7FFF
	sta <u_i			; ... and its start
@figure:
	lda credits_loaded
	tax
	lda f:CREDITS_BANK,x
	cmp #$7FFF
	beq @end
	sec
	sbc credits_v
	bmi :+
	cmp #SCREEN_H + CREDIT_LEAD
	bcs @end
:
	lda f:CREDITS_BANK + 4,x
	and #$01FF
	xba
	lsr
	lsr
	lsr				; * 32: its first cell, as bytes
	cmp <u_b
	bcc @end			; it stands in front of what is sent: next_figure's work
	sta <u_c			; where a row goes
	sec
	sbc <u_g
	bcc :+
	cmp #BEHIND_BYTES - CELL_ROWS * 512
	bcs @end			; next_figure's, too
:
	lda f:CREDITS_BANK + 6,x
	sta <u_ptr
	lda f:CREDITS_BANK + 8,x
	and #$00FF
	sta <(u_ptr + 2)
	stx <u_e
	ldy #0
@row:	; three of three cells
	lda <u_c
	cmp <u_g
	bcs @behind
	adc <u_a			; carry is clear
	bra @place
@end:
	jmp @piece
@behind:
	pha
	and #$FFFF & ~511		; the piece has whole rows, as the room's sprites
	cmp <u_i
	bcs :+
	sta <u_i
:	clc
	adc #512
	cmp <u_h
	bcc :+
	sta <u_h
:	pla
	sec
	sbc <u_g
	clc
	adc #BEHIND
@place:	; 96 bytes, three cells of a row
	tax
	tya
	clc
	adc #96
	sta <u_f
@word:
	lda [<u_ptr],y
	sta f:OBJECTS & $FF0000,x
	inx
	inx
	iny
	iny
	cpy <u_f
	bne @word
	lda <u_c
	clc
	adc #512
	sta <u_c
	cpy #CELL_ROWS * 96
	bne @row
	lda <u_e
	clc
	adc #FIGURE_RECORD
	sta credits_loaded
	jmp @figure
@piece:	; Their colours, once for each palette: the last figure's, who came to those before him, and so his palette has their colours, too
	lda credits_loaded
@colours:
	cmp credits_first
	beq @behind_room
	sec
	sbc #FIGURE_RECORD
	sta <u_e
	tax
	lda f:CREDITS_BANK + 4,x
	and #FIGURE_PALETTE
	xba				; 2 * the palette
	tax
	lda f:@bits,x
	bit <u_d
	bne :+
	tsb <u_d
	ldx <u_e
	jsr figure_colours
	bcs @again
:	lda <u_e
	bra @colours
@behind_room:
	; what lies behind the room's part goes as one job; the loader sends the rest with its own cells
	lda <u_h
	beq @done
	sec
	sbc <u_i
	sta <up_size
	lda <u_i
	sec
	sbc <u_g
	clc
	adc #BEHIND
	sta <up_src
	lda #^OBJECTS
	sta <up_bank
	lda <u_i
	lsr
	clc
	adc #VRAM_OBJ_CHR
	sta <up_dest
	lda #UP_VRAM
	jsl fupload
	bcc @done
@again:
	lda credits_first		; (never: a dark packet has room for 32,000 bytes)
	sta credits_loaded
@done:
	rtl
@bits:	.word 1, 2, 4, 8, 16, 32, 64, 128

; menu_credits_busy: carry set = a figure that can be seen was not in video memory yet when the figures of this frame were drawn: behind a door the
; picture stays dark for these frames. Changes A, X.
.export menu_credits_busy : far
menu_credits_busy:
	lda menu_on
	cmp #SCREEN_CREDITS
	bne @no
	lda credits_drawn
	tax
	lda f:CREDITS_BANK,x
	cmp #$7FFF
	beq @no
	sec
	sbc credits_v
	bmi @yes
	cmp #SCREEN_H
	bcs @no
@yes:
	MORE credits_dark
	cmp #DARK_FRAMES
	bcs @no				; light without a figure is better than no light
	sec
	rtl
@no:
	clc
	rtl

; credits_open: the list, the big picture and the fade's cells at their beginning. The map is made ready by the first frames of credits_draw (prepare).
; In: credits_list. Changes A, X, Y, u_c, u_d, what box_reset and cells_forget change.
credits_open:
	lda turn_clock			; the script that has opened them is waiting already
	pha
	jsl box_reset
	pla
	sta turn_clock
	jsl cells_forget
	lda #SCREEN_CREDITS
	jsr menu_open
	lda #UI_MAP_ROWS		; nothing of the map waits for its way
	sta map_first
	lda #0
	sta menu_alone
	sta credits_time
	sta credits_ready
	sta credits_row
	sta credits_part
	sta credits_plain
	sta credits_ahead
	sta picture_in
	lda #.loword(-LIST_START)
	sta credits_v
	lda f:sh_climbed
	and #$00FF
	sta credits_known
	lda #RING_FIRST
	sta credits_cell
	; the tables of this list: whether Curly was saved, and which letters it has
	lda credits_list
	asl
	tax
	lda f:@lines,x
	sta credits_line
	sta credits_from
	jsr font_wanted
	sta credits_font_on
	lda f:figure_lists,x
	sta credits_holes
	lda f:@steps,x
	sta credits_pitch
	lda credits_list
	; songs, end and first picture: only whether Curly was saved
	and #1
	asl
	tax
	lda f:@music,x
	sta credits_song
	lda f:@stops,x
	sta credits_stop
	lda f:@pictures,x
	sta picture_want
	lda #0				; the empty stage
	jsl menu_credits_again
	rts
@lines:		.addr credits_lines_0, credits_lines_1, credits_lines_2, credits_lines_3
@steps:		.word 6, 6, NARROW_STEP, NARROW_STEP
@music:		.addr credits_music_0, credits_music_1
@stops:		.word CREDIT_STOP_0, CREDIT_STOP_1
@pictures:	.word CREDIT_FIRST_0, CREDIT_FIRST_1

; credits_step: a step of the list, the fade and the big picture. Called by ui_begin. Changes A, X, u_a; turn_clock, when the script catches up.
credits_step:
	jsr fade_step
	jsr credits_caught
	jsr climb_step
	jmp picture_step

; The original loads a room between two steps. Ours takes about ten pictures, and the list climbs on meanwhile: in most of them no step runs, and then the main CPU
; raises the text layer (vblank.s, climb). credits_ahead counts these steps, and the script's next <WAI is so much shorter: list and scenes stay together.
; credits_climbed: what the main CPU has climbed since the last time. In every frame, also in one without a step: its picture would show the list where it was before the door.
; credits_caught: and in a step the script may catch up: its <WAI loses as many steps as the list is ahead, but for the last one.
; Change A, X, credits_caught also u_a.
.import script_value : abs, script_mode : abs
SCRIPT_WAITS	= 6			; src/script/script.inc
WAIT_FOREVER	= 9999
credits_climbed:
	lda f:sh_climbed
	and #$00FF
	pha
	sec
	sbc credits_known
	tax
	pla
	sta credits_known
	txa
	and #$00FF
	beq @none
@step:
	pha
	jsr climb_ahead
	pla
	dec
	bne @step
@none:
	rts

credits_caught:
	jsr credits_climbed
	lda credits_ahead
	beq @done
	lda script_mode
	cmp #SCRIPT_WAITS
	bne @done
	lda script_value
	sec
	sbc turn_clock			; steps that it still waits: one at least stays
	beq @done
	bcc @done
	dec
	beq @done
	cmp credits_ahead
	bcc :+
	lda credits_ahead
:
	sta <u_a
	clc
	adc turn_clock
	sta turn_clock
	lda credits_ahead
	sec
	sbc <u_a
	sta credits_ahead
@done:
	rts
; climb_ahead: a step that the list climbs while the script stands: credits_ahead counts it. Changes A, X.
climb_ahead:
	MORE credits_ahead
	bra climb_step

; menu_credits_climb: a picture behind a door, without a step of the game, in which the clock of 50 has one. Changes A, X.
.export menu_credits_climb : far
menu_credits_climb:
	lda menu_on
	cmp #SCREEN_CREDITS
	bne :+
	jsr climb_ahead
:
	rtl

; climb_step: the list climbs half a point, until it stands (credits_stop), and the next song begins when its step has come. Changes A, X; at the very end what host_ended changes.
climb_step:
	lda credits_time
	cmp credits_stop
	bcs @stands
	pha
	lda credits_song
	tax
	pla
	cmp f:CREDITS_BANK,x
	bne @climb
	lda f:CREDITS_BANK + 2,x	; a song, or SONG_FADES
	cmp #SONG_REPRISE
	bne @song
	lda set_credits_song		; the option "Credits Song": for the credits it is asked here and nowhere else (for Cthulhu's Abode in src/main/host.s)
	cmp #1
	lda #SONG_REPRISE
	bcc @song
	lda #SONG_REPRISED
@song:
	pha
	txa
	clc
	adc #4
	sta credits_song
	pla
	jsl host_song
@climb:
	MORE credits_time
	inc				; half points, rounded up
	lsr
	sec
	sbc #LIST_START
	sta credits_v
@climbs:
	rts
@stands:	; the last script calls its last figure, "Thank you!", behind the list's end, and then waits for ever: from there on a button leads to the opening
	lda script_value
	cmp #WAIT_FOREVER
	bne @climbs
	lda script_mode
	cmp #SCRIPT_WAITS
	bne @climbs
	jsl host_ended
	bra @climbs			; rts would do: with it an odd number of bytes stands here, and all code behind it in this file changes its cost

; picture_step: the big picture goes one place on, in or out, when the map in video memory shows the place it has. Outside, the story's next one is
; wanted.
; Changes A, X.
picture_step:
	lda picture_shown
	cmp picture_at
	bne @done			; the last step has not reached the screen
	lda picture_in
	beq @out
	lda picture_have
	cmp picture_want
	bne @done
	lda picture_at
	cmp #PICTURE_STEPS
	bcs @done
	inc
	sta picture_at
@done:
	rts
@out:
	lda picture_at
	beq @done
	dec
	sta picture_at
	bne @done
	; Outside: the next one of the story's order can be loaded before it is called
	lda picture_have
	jsr picture_record
	lda credits_list
	and #1
	asl
	adc 1,s
	tax
	pla
	lda f:credits_pictures + 12,x
	beq @done
	sta picture_want
	rts

; picture_record: In: A = number of a big picture. Out: on the stack its offset in credits_pictures; the caller takes it off. Changes A, X.
picture_record:
	asl
	asl
	asl
	asl
	.assert PICTURE_RECORD = 16, error
	plx
	pha
	phx
	rts

; credits_sprites: the figures. Called by ui_begin. A record has a bit for each of six parts, a sprite of 16x16 and five of 8x8, so that empty ones cost
; nothing.
; Changes A, X, Y, u_a to u_e.
credits_sprites:
	lda credits_loaded
	sta credits_drawn
	lda credits_first
@next:
	tax
	cmp credits_loaded
	bcs @done
	lda f:CREDITS_BANK,x
	sec
	sbc credits_v
	bpl @here
	cmp #.loword(-FIGURE_H + 1)
	bcs @here
	txa				; gone. They leave in their order
	clc
	adc #FIGURE_RECORD
	sta credits_first
	bra @next
@done:
	rts
@here:
	sta <u_b
	cmp #0
	bmi :+
	cmp #SCREEN_H
	bcs @done			; it and all behind it are still below the screen
:
	; the parts of this figure: u_a, u_b = its place, u_d = the word of its first cell, u_e = the bits of its parts
	stx <u_c
	lda f:CREDITS_BANK + 2,x
	and #$00FF
	sta <u_a
	lda f:CREDITS_BANK + 3,x	; its parts
	and #$00FF
	sta <u_e
	lda f:CREDITS_BANK + 4,x	; the word
	sta <u_d
	ldx #0
@part:
	lsr <u_e
	bcc @skip
	phx
	lda f:@parts + 2,x
	clc
	adc <u_b
	tay
	lda f:@parts + 4,x
	clc
	adc <u_d
	pha
	lda f:@parts,x
	clc
	adc <u_a
	cpx #0
	bne @small
	tax
	pla
	jsl fsprite16
	bra @added
@small:
	tax
	pla
	jsl fsprite8
@added:
	plx
@skip:
	txa
	clc
	adc #6
	tax
	lda <u_e
	bne @part
	lda <u_c
	clc
	adc #FIGURE_RECORD
	jmp @next
@parts:	; x, y, cell
	.word 0, 0, 0
	.word 16, 0, 2
	.word 16, 8, 18
	.word 0, 16, 32
	.word 8, 16, 33
	.word 16, 16, 34

; credits_regions: layer 3 as a whole at the height of the list. Reached by JMP from menu_regions, which `regions` in ui.s calls with the address of its
; table on the stack, below the return address: the way without a table takes both off and leaves `regions` itself. Changes A, X, Y, u_a, u_b.
.import screen_wanted : abs, regions_none
credits_regions:
	lda screen_wanted		; behind a door this picture may have to stand: then the main CPU raises it
	cmp #SLOW
	bcc @as_region
	; no table: the main CPU gets the step and what it has climbed so far with the packet
	ldx <pkt_base
	lda credits_time
	sta f:BWRAM + PKT_HDMA_TABLES + (HDMA_BG3_SCROLL - HDMA_FIRST) * 2,x
	lda credits_known
	xba
	ora f:BWRAM + PKT_HDMA,x
	sta f:BWRAM + PKT_HDMA,x
	pla				; the return address into `regions`
	pla				; and the address of its table: this picture has none
	jmp regions_none
@as_region:
	lda credits_v
	and #511
	tay
	lda #SCREEN_H
	ldx #0
	jmp region

; credits_draw: what has changed, and the layers that are shown. Called by ui_end. Each part looks itself for room in the packet, and what finds none
; comes in a later frame. Changes A, X, Y, all of u_...
credits_draw:
	jsr points_ask
	lda credits_ready
	cmp #READY
	bcs :+
	jsr prepare
	bra @layers
:
	jsr fade_cells
	jsr next_row
	jsr next_figure
	jsr big_picture
@layers:
	; Behind a complete fade only list and big picture are left
	ldx <pkt_base
	lda fade_state
	cmp #FADE_DONE
	beq :+
	lda f:BWRAM + PKT_LAYERS,x	; all, or what the colour effects leave
	bra @seen
:
	lda picture_shown
	beq :+
	lda #2
:
	ora #LAYERS_FADED
@seen:
	pha
	lda credits_ready
	cmp #READY
	pla
	bcs :+
	and #$FFFF & ~4
:
	sta f:BWRAM + PKT_LAYERS,x
	; Layer 2 is the big picture's while it is seen
	lda picture_shown
	beq fade_layers
	asl
	asl
	adc picture_shown
	asl
	asl
	asl				; 40 for each place
	eor #$FFFF
	sec
	adc #PICTURE_OUT
	sta bg2_x
	stz bg2_y
	rts

; fade_layers: a row that the fade covers completely shows no room, not even in the cells with letters, which stand in the fade's
; place. Without memory for the table the room stays around the letters in this frame.
; Changes A, X, u_b to u_f.
fade_layers:
	lda fade_state
	cmp #FADE_MOVING
	beq :+
@none:
	rts
:
	lda #(LAYER_ROWS + 1) * 5 + 1
	jsl farena_take
	bcs @none
	stx <u_b
	txa
	adc #PKT_WINDOW			; carry is clear
	ldx <pkt_base
	sta f:BWRAM + PKT_HDMA_TABLES + (HDMA_LAYERS - HDMA_FIRST) * 2,x
	lda f:BWRAM + PKT_HDMA,x
	ora #HDMA_LAYERS_BIT
	sta f:BWRAM + PKT_HDMA,x
	lda colour_screens		; the channel gives four registers in each line, as in ui.s: TM and TS ...
	and #$00FF
	xba
	sta <u_e
	lda f:BWRAM + PKT_LAYERS,x
	and #$00FF
	tsb <u_e
	lda colour_screens		; ... then TMW, and TSW = 0
	and #$FF00
	xba
	sta <u_f
	ldx <u_b
	stz <u_d
@row:
	lda <u_d
	jsr fade_row
	lda <u_c
	bmi @open
	cmp #15
	bcc @open
	lda #16				; lines
	sta f:BWRAM,x			; (each word lies over the end of the one before)
	lda <u_e
	and #LAYERS_FADED | LAYERS_FADED << 8
	sta f:BWRAM + 1,x
	lda #0
	bra @rest
@open:
	lda #16
@own:
	sta f:BWRAM,x
	lda <u_e
	sta f:BWRAM + 1,x
	lda <u_f
@rest:
	sta f:BWRAM + 3,x
	txa
	clc
	adc #5
	tax
	inc <u_d
	lda <u_d
	cmp #LAYER_ROWS
	bcc @row
	bne :+
	lda #1				; the last entry has the room's own values: they stay until the effects send others
	bra @own
:
	sep #$20
	.a8
	lda #0				; the end
	sta f:BWRAM,x
	rep #$20
	.a16
	rts

; prepare: the map becomes the cells of the fade, in three frames: its two halves, then the panel's cell and the fade's. The list needs 16 steps to its
; first letter. In: A = credits_ready, below READY. Out: one more, when the packet had room.
; Changes A, X, Y, u_a to u_d, u_ptr.
prepare:
	cmp #0
	bne @send
	; 32 rows, the same for both halves of the map
	ldx #0
	lda #FADE_CELLS | CREDIT_CELL
@row:
	ldy #16
@cell:
	sta f:BWRAM + UI_MAP,x
	inc
	sta f:BWRAM + UI_MAP + 2,x
	dec
	inx
	inx
	inx
	inx
	dey
	bne @cell
	inc
	inc
	cpx #2048
	bne @row
	lda credits_ready
@send:
	cmp #2
	beq @cells
	xba				; 1024 words each
	asl
	asl
	adc #VRAM_BG3_MAP
	sta <up_dest
	lda #.loword(UI_MAP)
	sta <up_src
	lda #^BWRAM
	sta <up_bank
	lda #2048
	sta <up_size
	lda #UP_VRAM
	jsl fupload
	bra @sent
@cells:
	UPLOAD credits_full, UP_VRAM, VRAM_BG3_CHR + FULL_CELL * 8, 16
	bcs @done
	jsr fade_cells
@sent:
	bcs @done
	MORE credits_ready
@done:
	rts

; fade_cells: the 64 cells behind the letters: empty, or the fade. All fades of the credits run from row to row (up), so all cells of
; a row of the fade have the same picture. Out: carry set = no room, try again.
; Changes A, X, Y, u_a to u_d, u_ptr.
fade_cells:
	lda fade_state
	cmp #FADE_MOVING
	beq @moves
	lda credits_plain
	bne @there
	ldx #1022
	lda #0
:
	sta f:BWRAM + FADE,x
	dex
	dex
	bpl :-
	jsr send_fade
	bcs @done
	lda #1
	sta credits_plain
@there:
	clc
@done:
	rts
@moves:
	lda #0
	sta credits_plain
	lda #.loword(credits_fade)
	sta <u_ptr
	lda #^credits_fade
	sta <u_ptr + 2
	lda credits_v
	and #31 * 8
	asl
	asl
	tax				; the cells of the map's row that is at the top
	lda credits_v
	and #7
	eor #$FFFF
	inc
	sta <u_a			; its first line on the screen, 0 or above it
	stz <u_d			; row of the fade
	jsr row_picture
	lda <u_a
	beq @cell
	adc #16				; the lines above are never seen; carry is clear
	asl
	sta <u_b
	tya
	clc
	adc <u_b
	tay
@cell:
	lda #8
	sta <u_b
@line:
	; every 16 lines of the screen another row of the fade begins
	lda <u_a
	bit #15
	bne @draw
	cmp #SCREEN_H
	bcs @draw			; below the screen
	lsr
	lsr
	lsr
	lsr
	sta <u_d
	jsr row_picture
@draw:
	lda [<u_ptr],y
	pha
	and #$00FF
	sta f:BWRAM + FADE,x
	pla
	xba
	and #$00FF
	sta f:BWRAM + FADE + 16,x
	iny
	iny
	inx
	inx
	inc <u_a
	dec <u_b
	bne @line
	txa
	clc
	adc #16
	and #1023
	tax
	lda <u_a
	cmp #SCREEN_H
	bmi @cell
send_fade:	; Out: carry set = no room. Changes A, X
	UPLOAD BWRAM + FADE, UP_VRAM, VRAM_BG3_CHR + FADE_CELLS * 8, 1024
	rts

; row_picture: Out: Y = the first line of the picture that row u_d of the fade has. Keeps X. Changes A, u_c.
row_picture:
	lda <u_d
	jsr fade_row
	lda <u_c
	bpl :+
	lda #0
:
	cmp #15
	bcc :+
	lda #15
:
	asl
	asl
	asl
	asl
	asl
	tay
	rts

; font_wanted: Out: A = the letters with their edge, or those without: the option "Outline" of the page "Text". Both have the same form, so the work is
; the same. Keeps X, Y.
font_wanted:
	lda credits_list
	and #2
	bne @narrow
	lda set_edge_off
	bne :+
	lda #.loword(credits_font)
	rts
:
	lda #.loword(credits_font_plain)
	rts
@narrow:	; ... of the narrow letters
	lda set_edge_off
	bne :+
	lda #.loword(credits_font_narrow)
	rts
:
	lda #.loword(credits_font_narrow_plain)
	rts

; font_new: the option has changed in a pause. A line that has begun keeps its letters to its last row. In: X = the first line with a part in the
; row above or later, u_a = first line of the row. Keeps X.
; Changes A, credits_font_on, credits_font_before, credits_from.
font_new:
	jsr font_wanted
	cmp credits_font_on
	beq @done
	txa
	cmp credits_from
	bcc @done			; the last change is not over yet
	lda credits_font_on
	sta credits_font_before
	jsr font_wanted
	sta credits_font_on
	phx
@begun:
	lda f:CREDITS_BANK,x
	clc
	adc #LINE_FIRST
	sec
	sbc <u_a
	bpl :+				; it begins in this row or later
	txa
	clc
	adc #LINE_RECORD
	tax
	bra @begun
:
	txa
	sta credits_from
	plx
@done:
	rts

; next_row: draw the next row of the list when it is time: its letters as points in one frame, its cells and its map in the next.
; In a pause no row is begun: the list stands, and a pause that begins with the list, while it is drawn row by row, has saved the cells already (KEEP_LAYER): it would bring the old ones back.
; Changes A, X, Y, all of u_...
next_row:
	lda credits_part
	beq :+
	jmp row_cells
:
	lda pause_state
	bne @not_now
	lda credits_v
	clc
	adc #SCREEN_H + ROW_LEAD
	lsr
	lsr
	lsr
	cmp credits_row
	bcs :+
@not_now:
	rts
:
	phb
	pea ^BWRAM << 8 | ^BWRAM
	plb
	plb
	.assert EDGES - LINES < CELLS - EDGES, error, "all of LINES is cleared, too"
	ldx #CELLS - EDGES - 2
:
	stz a:LINES,x
	stz a:EDGES,x
	dex
	dex
	bpl :-
	plb
	lda credits_row
	asl
	asl
	asl
	sta <u_a			; first line of the row, counted from the start of the list
	jsr panel			; before the letters: their edge lies over a figure's points
	stz MCNT
	lda credits_line
	tax
	jsr font_new
@line:
	lda f:CREDITS_BANK,x
	clc
	adc #LINE_LAST
	cmp <u_a
	bcs :+
	txa				; the line lies above. The lines come in their order
	adc #LINE_RECORD
	tax
	sta credits_line
	bra @line
:
	sbc #LINE_LAST - LINE_FIRST + 7
	bmi @write
	beq @write
	dec
	cmp <u_a
	bcs @figures
@write:
	; the line reaches into this row
	jsr write
	txa
	clc
	adc #LINE_RECORD
	tax
	bra @line
@figures:
	lda credits_panel
	bne @drawn
	jsr holes
@drawn:
	lda #1
	sta credits_part
	rts

; holes: the columns of the figures that reach into the row are marked in COVERED, so that their cells stay empty; in the panel also silhouette. In: u_a
; = its first line. Changes A, X, Y, u_c to u_h, u_ptr.
holes:
	lda credits_holes
	tax
@figure:
	lda f:CREDITS_BANK,x
	bmi :+
	cmp #$7FFF
	beq @done
:
	clc
	adc #FIGURE_H - 1
	bmi @above
	cmp <u_a
	bcs :+
@above:
	txa
	clc
	adc #FIGURE_RECORD
	tax
	sta credits_holes
	bra @figure
:
	; does it begin in this row or above it? All that come behind it begin no higher
	sbc #FIGURE_H - 1 + 7
	bmi @hole
	beq @hole
	dec
	cmp <u_a
	bcs @done
@hole:
	lda credits_panel
	beq :+
	jsr silhouette
:
	phx
	lda f:CREDITS_BANK + 2,x
	and #7
	sta <u_h
	lda f:CREDITS_BANK + 2,x
	and #$00FF
	lsr
	lsr
	lsr
	tax
	lda #$0101
	sta f:BWRAM + COVERED,x
	lda <u_h			; three columns, or parts of four
	beq :+
	lda #$0100
:
	ora #1
	sta f:BWRAM + COVERED + 2,x
	pla
	clc
	adc #FIGURE_RECORD
	tax
	bra @figure
@done:
	rts

; panel: is the row one of the panel's? Then its part of EDGES is dark but for the figures' points. In: u_a = its first line.
; Out: credits_panel. Changes A, X, Y, u_b to u_h, u_ptr.
panel:
	stz <u_b
	lda credits_list
	and #1
	asl
	asl
	tax
	lda credits_row
	cmp f:@rows,x
	bcc @not
	cmp f:@rows + 2,x
	bcs @not
	inc <u_b
@not:
	lda <u_b
	sta credits_panel
	beq @done
	ldx #CREDIT_EDGE / 8 - 2
	lda #$FFFF
@fill:
	.repeat 8, i
	sta f:BWRAM + EDGES + i * LINE_STEP,x
	.endrepeat
	dex
	dex
	bpl @fill
	.assert CREDIT_EDGE .mod 16 = 0, error
	jmp holes
@done:
	rts
@rows:	.word PANEL_FIRST_0, PANEL_END_0, PANEL_FIRST_1, PANEL_END_1

; silhouette: the figure's points are left out of the panel's dark. In: X = its record, u_a = first line of the row. Keeps X.
; Changes A, Y, u_c to u_h, u_ptr.
silhouette:
	phx
	lda f:CREDITS_BANK + 6,x
	sta <u_ptr
	lda f:CREDITS_BANK + 8,x
	sta <u_ptr + 2			; its bank; the byte behind it is not used
	lda <u_a
	sec
	sbc f:CREDITS_BANK,x
	sta <u_c			; line of the figure
	lda f:CREDITS_BANK + 2,x
	and #$00FF
	lsr
	lsr
	lsr
	sta <u_d			; its first byte in EDGES. Those of the panel begin with a cell; EDGES of the others is empty here
	lda #8
	sta <u_e
@line:
	; the way through the eight lines: figure_line gives the points of one cell and goes on to the cell beside it
	lda <u_c
	cmp #FIGURE_H			; above the figure: a large number
	bcs @next
	lsr
	lsr
	lsr
	sta <u_f
	asl
	adc <u_f			; three cells in a row
	asl
	asl
	asl
	asl
	asl
	sta <u_f
	lda <u_c
	and #7
	asl
	adc <u_f
	tay
	jsr figure_line
	sta <u_h
	jsr figure_line
	xba
	ora <u_h
	eor #$FFFF
	ldx <u_d
	and f:BWRAM + EDGES,x
	sta f:BWRAM + EDGES,x
	jsr figure_line
	eor #$FFFF
	ldx <u_d
	and f:BWRAM + EDGES + 2,x
	sta f:BWRAM + EDGES + 2,x
@next:
	inc <u_c
	lda <u_d
	clc
	adc #LINE_STEP
	sta <u_d
	dec <u_e
	bne @line
	plx
	rts

; figure_line: In: Y = a line of a cell. Out: A = its points that are not empty, Y = the same line of the next cell. Changes u_g.
figure_line:
	jsr @planes
	sta <u_g
	jsr @planes
	ora <u_g
	sta <u_g
	xba
	ora <u_g
	and #$00FF
	rts
@planes:
	lda [<u_ptr],y
	pha
	tya
	clc
	adc #16
	tay
	pla
	rts

; row_cells: columns with letters or edge get new cells, the others show the fade. Then cells and map are sent, and the row is done; without room for
; them it is made anew in the next frame. Changes A, X, Y, u_b to u_f.
row_cells:
	ROOM_OR 3, ROW_MOST * 16 + 64, @late
	stz <u_f			; bytes of them up to the ring's end, when it is reached
	lda credits_cell
	ora #CREDIT_CELL
	sta <u_b			; next cell, as the map has it
	lda credits_row
	and #31
	asl
	ora #FADE_CELLS | CREDIT_CELL
	sta <u_c
	lda credits_panel
	sta <u_e
	ldy #0				; bytes of new cells
	ldx #0
	phb
	pea ^BWRAM << 8 | ^BWRAM
	plb
	plb
@column:
	lda a:EDGES,x
	.repeat 7, i
	ora a:EDGES + (i + 1) * LINE_STEP,x
	.endrepeat
	and #$00FF
	bne @letters
	lda a:COVERED,x
	and #$00FF
	beq :+
	lda #NOTHING
	jmp @map
:
	txa
	and #1
	ora <u_c
	jmp @map
@letters:
	lda <u_e
	beq @draw
	cpx #CREDIT_EDGE / 8
	bcs @draw
	lda a:EDGES,x			; in the panel most cells are only dark: they share one
	.repeat 7, i
	and a:EDGES + (i + 1) * LINE_STEP,x
	.endrepeat
	and #$00FF
	cmp #$00FF
	bne @draw
	lda a:LINES,x
	.repeat 7, i
	ora a:LINES + (i + 1) * LINE_STEP,x
	.endrepeat
	and #$00FF
	bne @draw
	lda #FULL_CELL | CREDIT_CELL
	jmp @map
@draw:
	sep #$20
	.a8
	.repeat 8, i
	lda a:LINES + i * LINE_STEP,x	; the second plane: white
	sta a:CELLS + i * 2 + 1,y
	eor a:EDGES + i * LINE_STEP,x	; the first: the edge without the white
	sta a:CELLS + i * 2,y
	.endrepeat
	rep #$20
	.a16
	tya
	clc
	adc #16
	tay
	lda <u_b
	pha
	inc
	; behind the ring's last cell comes its first again. u_f = the bytes up to there
	cmp #RING_END | CREDIT_CELL
	bne :+
	sty <u_f
	lda #RING_FIRST | CREDIT_CELL
:
	sta <u_b
	pla
@map:	; A = what the map shows in column X
	pha
	txa
	asl
	phx
	tax
	lda 3,s
	sta a:ROW,x
	plx
	pla
	inx
	cpx #32
	beq @all_columns
	jmp @column
@all_columns:
	plb
	sty <u_d
	; On their way
	lda <u_d
	beq @no_letters
	lda <u_f
	beq @one
	cmp <u_d
	bcs @one
	sta <up_size
	lda <u_d			; the others from the start of the ring on
	sbc <u_f			; carry is clear: one less, so ...
	inc
	sta <u_d
	lda credits_cell
	asl
	asl
	asl
	adc #VRAM_BG3_CHR
	sta <up_dest
	lda #.loword(CELLS)
	sta <up_src
	lda #^BWRAM
	sta <up_bank
	lda #UP_VRAM
	jsl fupload
	bcs @done
	lda <u_d
	sta <up_size
	lda #VRAM_BG3_CHR + RING_FIRST * 8
	sta <up_dest
	lda #.loword(CELLS)
	clc
	adc <u_f
	bra @send
@one:	; all cells lie one behind the other
	lda <u_d
	sta <up_size
	lda credits_cell
	asl
	asl
	asl
	adc #VRAM_BG3_CHR
	sta <up_dest
	lda #.loword(CELLS)
@send:
	sta <up_src
	lda #^BWRAM
	sta <up_bank
	lda #UP_VRAM
	jsl fupload
	bcs @done
@no_letters:	; the cells are on their way, so the map may name them
	lda credits_row
	and #63
	xba
	lsr
	lsr
	lsr
	adc #VRAM_BG3_MAP
	sta <up_dest
	lda #.loword(ROW)
	sta <up_src
	lda #^BWRAM
	sta <up_bank
	lda #64
	sta <up_size
	lda #UP_VRAM
	jsl fupload
	bcs @done
	lda <u_b
	and #511
	sta credits_cell
	MORE credits_row
	lda #0
	sta credits_part
@late:
@done:
	rts

; write: the part of a line of text that lies in the row. In: X = its record, u_a = first line of the row. Keeps X, u_a.
; The multiplier shifts the points of a letter to their place: MCNT = 0 and MA = 256 >> (x & 7), and the product, its bytes swapped, stands over two
; cells.
; Changes A, Y, u_b to u_k, u_ptr.
write:
	phx
	lda <u_a
	.assert LINE_FIRST = 1, error, "one less"
	clc
	sbc f:CREDITS_BANK,x		; lines of the letters that lie above the row, from LINE_FIRST on
	bpl @from
	eor #$FFFF
	inc
	tay				; the letters start below the row's first line
	sec
	sbc #8
	eor #$FFFF
	inc
	sta <u_e			; lines
	lda #0
@add:
	dey
	bmi @start
	clc
	adc #LINE_STEP
	bra @add
@start:
	sta <u_d			; first line in LINES
	stz <u_c			; first line of the letters
	bra @text
@from:
	sta <u_c
	eor #$FFFF
	sec
	adc #LINE_ROWS
	cmp #8
	bcc :+
	lda #8
:
	sta <u_e
	stz <u_d
	asl <u_c			; a word for each line of a letter
@text:
	; Where the eight lines below are entered, and the first of them that is drawn
	lda #8
	sec
	sbc <u_e
	asl
	tay
	phx
	tyx
	lda f:letter_entries,x
	sta <u_k
	lda <u_d
	sec
	sbc f:letter_above,x
	sta <u_d
	plx
	lda f:CREDITS_BANK + 4,x
	sta <u_j			; the text
	lda #^credits_font
	sta <u_ptr + 2
	lda f:CREDITS_BANK + 3,x
	and #LINE_NARROW
	sta <u_h
	eor f:CREDITS_BANK + 3,x
	and #$00FF
	sta <u_f			; letters
	lda f:CREDITS_BANK + 2,x
	and #$00FF
	sta <u_b			; x
	txa
	cmp credits_from
	lda credits_font_on
	bcs :+
	lda credits_font_before
:
	sta <u_e
letter:	; one letter: u_j = its address, u_b = its x, u_e = the font, u_f = letters that are left
	ldx <u_j
	lda f:CREDITS_BANK,x
	and #$00FF
	sec
	sbc #' '
	tax
	asl
	asl
	asl
	sta <u_g
	asl
	adc <u_g			; 12 words each
	adc <u_e			; the font
	sta <u_ptr
	lda credits_pitch
	sta <u_i			; the way to the next letter
	lda <u_b
	dec				; the edge begins a point further left
	sta <u_g
	lda <u_h
	beq @left_edge
	lda f:credits_widths,x
	and #$000F
	sta <u_i
	lda f:credits_widths,x
	and #$00F0			; empty columns at the letter's left
	lsr
	lsr
	lsr
	lsr
	eor #$FFFF
	clc				; ... here, too
	adc <u_b
	sta <u_g
@left_edge:
	txa
	bne @has_points
	jmp letter_next			; a space
@has_points:
	lda <u_g
	and #7
	asl
	tax
	lda f:letter_shift,x
	sta MA
	lda <u_g
	lsr
	lsr
	lsr
	clc
	adc <u_d
	.assert LINE_STEP > 32, error	; the last cell's right neighbour
	tax
	ldy <u_c
	; eight lines, entered at the first one that has points here: the edge's points go to EDGES, the white ones to LINES
	jmp (u_k)
	.repeat 8, i
	.ident(.sprintf("letter_line_%d", i)):
	lda [<u_ptr],y			; the letter's points, and in the high byte those with its edge
	beq :+
	pha
	xba
	and #$00FF
	sta MB
	nop
	lda MR
	xba
	ora f:BWRAM + EDGES + (i - 7) * LINE_STEP,x
	sta f:BWRAM + EDGES + (i - 7) * LINE_STEP,x
	pla
	and #$00FF
	sta MB
	nop
	lda MR
	xba
	ora f:BWRAM + LINES + (i - 7) * LINE_STEP,x
	sta f:BWRAM + LINES + (i - 7) * LINE_STEP,x
:
	iny
	iny
	.endrepeat
letter_next:
	lda <u_b
	clc
	adc <u_i
	sta <u_b
	inc <u_j
	dec <u_f
	beq :+
	jmp letter
:
	plx
	rts
letter_shift:	.word 256, 128, 64, 32, 16, 8, 4, 2
letter_entries:	; for 0 to 8 lines that are left out
	.repeat 8, i
	.addr .ident(.sprintf("letter_line_%d", i))
	.endrepeat
letter_above:	; ... and how far behind LINES - 7 lines the first one then begins
	.repeat 8, i
	.word .loword((i - 7) * LINE_STEP)
	.endrepeat

; next_figure: the next figures of the list go into their places in sprite memory when it is time: one now and then, behind a door as many as there is room for.
; Changes A, X, Y, u_c.
next_figure:
	lda credits_loaded
	tax
	lda f:CREDITS_BANK,x
	cmp #$7FFF
	bne @one_is_left
	jmp @done
@one_is_left:
	sec
	sbc credits_v
	bmi :+
	cmp #SCREEN_H + CREDIT_LEAD
	bcc @it_is_time
	jmp @done
@it_is_time:
:
	ROOM_OR 4, 32 + 3 * 96, @done
	stx <u_c
	jsr figure_colours
	bcs @done
	; Three rows of three cells
	ldx <u_c
	lda f:CREDITS_BANK + 6,x
	sta <up_src
	lda f:CREDITS_BANK + 8,x
	and #$00FF
	sta <up_bank
	lda #96
	sta <up_size
	lda f:CREDITS_BANK + 4,x
	and #$01FF
	asl
	asl
	asl
	asl
	adc #VRAM_OBJ_CHR		; carry is clear
	sta <up_dest
	ldy #3
@row:
	lda <up_bank
	and #$00FF
	sta <up_bank
	phy
	lda #UP_VRAM
	jsl fupload
	ply
	bcs @done
	lda <up_src
	adc #96
	sta <up_src
	lda <up_dest
	adc #256
	sta <up_dest
	dey
	bne @row
	lda <u_c
	clc
	adc #FIGURE_RECORD
	sta credits_loaded
	jmp next_figure
@done:
	rts

; figure_colours: the palette of the figure whose record is at X: the colours of the others in it do not change, those of the room's own things neither.
; Out: carry set = no room.
; Changes A, X.
figure_colours:
	lda f:CREDITS_BANK + 9,x
	and #$00FF
	xba
	lsr
	lsr
	lsr
	adc #.loword(credits_palettes)
	sta <up_src
	lda #^credits_palettes
	sta <up_bank
	lda f:CREDITS_BANK + 4,x
	and #FIGURE_PALETTE
	xba				; 2 * the palette
	asl
	asl
	asl
	adc #128			; carry is clear
	sta <up_dest
	lda #32
	sta <up_size
	lda #UP_CGRAM
	jsl fupload
	rts

; big_picture: its columns for a new place, or the next part of a new picture. Changes A, X, Y, u_a, u_b, u_e.
big_picture:
	lda picture_at
	cmp picture_shown
	bne @new_place
	jmp @load
@new_place:
	ROOM_OR PICTURE_COLUMNS, PICTURE_COLUMNS * PICTURE_ROWS * 2, @later
	; the five columns that come into sight or leave it: from the map, or empty ones
	lda picture_at
	cmp picture_shown
	bcs @comes
	lda picture_shown
@comes:
	php				; carry: it comes
	sta <u_a			; the place whose columns change
	asl
	asl
	adc <u_a
	eor #$FFFF
	sec
	adc #21				; column of the picture and of the map
	sta <u_b
	lda #PICTURE_COLUMNS
	sta <u_e
	lda #PICTURE_ROWS * 2
	sta <up_size
@column:
	lda <u_b
	cmp #20
	bcs @beyond			; the picture ends there
	adc #VRAM_BG2_MAP
	sta <up_dest
	plp
	php
	bcs @from_map
	lda #.loword(credits_zero)
	sta <up_src
	lda #^credits_zero
	bra @send_column
@from_map:
	stz MCNT
	lda <u_b
	dec
	sta MA				; * 56
	lda #PICTURE_ROWS * 2
	sta MB
	nop
	lda MR
	clc
	adc #.loword(PICTURE_MAP)	; column by column from column 1 on
	sta <up_src
	lda #^PICTURE_MAP
@send_column:
	sta <up_bank
	lda #UP_VRAM_DOWN
	jsl fupload
@beyond:
	inc <u_b
	dec <u_e
	bne @column
	plp
	lda picture_at
	sta picture_shown
@later:
	rts

@load:
	cmp #0
	bne @later			; seen: its memory is in use
	lda picture_room
	bne @later			; the tiles, the maps and the last sprites of a room lie there: they would be overwritten behind the room's door
	lda picture_in
	bne :+
	lda fade_state			; not called yet: only while nothing can be seen of the stage, whose memory it takes
	cmp #FADE_DONE
	bne @later
:
	lda picture_want
	cmp picture_have
	beq @later
	cmp f:points_number
	bne @later
	lda f:points_ready
	beq @later			; it is not unpacked yet
	lda picture_want
	jsr picture_record
	plx
	; As many cells as the packet can take, in one job. They lie in two places
	lda <up_left
	sec
	sbc #2 * JOB_COST + 32
	bcc @later
	lsr
	lsr
	lsr
	lsr
	lsr
	beq @later
	cmp #PICTURE_MOST
	bcc :+
	lda #PICTURE_MOST
:
	sta <u_a			; cells of this job
	lda f:credits_pictures + 4,x
	sec
	sbc picture_sent
	cmp <u_a
	bcs :+
	sta <u_a
:
	lda picture_sent
	; the first cells lie in front of the maps in video memory, the others behind them: a job ends at the gap
	cmp #PICTURE_LOW
	bcs @high
	adc <u_a
	sbc #PICTURE_LOW - 1
	bcc :+				; carry was clear: one less; it all lies in front of the maps
	beq :+
	lda #PICTURE_LOW
	sbc picture_sent
	sta <u_a
:
	lda picture_sent
	bra :+
@high:
	adc #PICTURE_HIGH - PICTURE_LOW - 1
:
	asl
	asl
	asl
	asl
	adc #VRAM_BG2_CHR
	sta <up_dest
	; from the memory of the unpacker (points.s)
	lda #^PICTURE_CELLS
	sta <up_bank
	lda picture_sent
	asl
	asl
	asl
	asl
	asl
	adc #.loword(PICTURE_CELLS)
	sta <up_src
	lda <u_a
	asl
	asl
	asl
	asl
	asl
	sta <up_size
	phx
	lda #UP_VRAM
	jsl fupload
	plx
	bcs @wait
	lda picture_sent
	adc <u_a
	sta picture_sent
	cmp f:credits_pictures + 4,x
	bne @wait
	; Complete: its colours. There is room for them
	lda f:credits_pictures + 8,x
	sta <up_src
	lda f:credits_pictures + 10,x
	and #$00FF
	sta <up_bank
	lda #PICTURE_COLOURS
	sta <up_dest
	lda #32
	sta <up_size
	lda #UP_CGRAM
	jsl fupload
	bcs :+
	lda picture_want
	sta picture_have
:
	lda #0				; without its colours: all of it once more
	sta picture_sent
@wait:
	rts
