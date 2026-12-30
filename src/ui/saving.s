; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The word "Saving" in the lower right corner, in a room and on the title, for everything that is written but a game that the player saves; and in its place "Repairing Save" or
; "Repair Failed" when a damaged copy of a saved game was written again. Which word and how long it stands is settings.s's (power_word, power_written
; and power_told). The game never waits for it. The options and the title's list have it as a text of their page (saving_text).
;
; The word is ready-made tiles of layer 3, eight, or nineteen for the two long ones, in the colours of the stage name (white, black edge), in front of everything. They are sent when the word comes, to a
; place that nobody has just then (place). Its cells are written last in each frame, and only where the map holds something else.
; The rule for all routines (registers, D, DB, "Changes") stands at the head of menu.inc.
.include "menu.inc"
.export saving_begin, saving_draw, saving_forget, saving_text, saving_field
.export saving_word_row : far
.import power_left : far, power_wait : far, power_copy, power_told, power_word : far, power_read : far
.import screen_wanted, boss_shown, name_visible, status_slide
.import water_here : far
.import title_ready : far, title_black : far, pause_screen : far

KIND_ROOM	= 2			; saving_now: a room, with or without the pause's window
KIND_TITLE	= 4
LINE_LOW	= 25			; rows of the letters. They begin on the row's first line, their edge one above it, and the g ends two below the row
LINE_TITLE	= 26			; below the maker
; The two long words stand between "Options" and the maker's name, where eleven lines of the whole screen are empty.
; For these lines title.s shows three rows that lie below the screen (title_regions)
LINE_HIDDEN	= 29
TITLE_LONG	= 176			; the first of these lines
LINES_LONG	= 11
.export saving_long
LINE_BOSS	= LINE_LOW - 2		; above a boss's bar
LINE_BOX		= 17			; above the text box below, which begins on line 156
LINE_PROMPT	= 10			; above a question or an item's picture, which begin on line 108. The air's number has row 12
LINE_STATUS	= 6			; above it stands the status display
ATTR		= 6 << 10 | FRONT	; the stage name's palette, in front of all sprites
DARK		= $8000			; saving_base: the tiles have the fade's colour where they are clear
THERE		= 3			; title_ready (title.s)
; The word's tiles in a room (on the title: SAVING_TILE). The rooms with the Core's water have it on the first of these places, and on the name's (fade_water.s)
TILE_ROOM	= TILE_CLOCK - 2 - SAVING_TILES	; behind the teeth of a box in a fade and all that moves for a moment (TILE_QUESTION); the pause's words have it
TILE_CORE	= TILE_QUESTION
; The long words have more tiles than the first place. They have the stage name's, and while a name stands there, or in the Core's rooms, TILE_CORE; on the title the name's
.assert TILE_ROOM >= TILE_TEETH + 32 && TILE_CORE + SAVING_TILES_LONG <= TILE_WATER && SAVING_TILES_LONG <= NAME_COLS * 2 && LINE_HIDDEN + 1 < UI_MAP_ROWS, error, "the word's tiles"
; What of saving_base is what
TILE_BITS	= $01FF
WORD_BITS	= $0C00			; power_word * 512

.segment "BWREST2" : far
saving_tile:	.res 2			; this frame: the word's first tile
.segment "BWREST1" : far
saving_now:	.res 2			; this frame: KIND_..., 0 = the word does not show here
saving_row:	.res 2			; ... the row of its letters
saving_on:	.res 2			; ... and the screen that was open when the place was chosen
saving_word_row: .res 2			; not 0: the word stands in the map: the row of its letters
saving_base:	.res 2			; not 0: the word's tiles are in video memory from this tile on; with its number in WORD_BITS, and DARK for a faded screen
saving_seen:	.res 2			; not 0: the word stands in the map: ours its row, a page's 1 + power_word

.segment UI_CODE
.a16
.i16

; saving_forget: nothing of the word is in the map or in video memory any more (ui_init). The time goes on. Changes A.
saving_forget:
	lda #0
	sta saving_now
	sta saving_word_row
	sta saving_base
	sta saving_seen
	rts

; saving_begin: once per frame, from ui_begin: the word's time goes on (power_read, power_left), and where does the word stand in this frame?
; Out:     saving_now, saving_row, saving_tile; saving_on = the open screen. When nothing is to be shown, saving_now is 0.
; Changes: A, X, u_a.
saving_begin:
	lda save_mended
	beq :+
	jsr power_told
:
	lda #0
	sta saving_now
	; The long words' own time: only frames in which they were there to be read. (A room that comes is dark behind them first)
	lda power_read
	beq @read
	lda saving_seen
	beq @read
	lda screen_wanted
	and #$0080			; no picture
	ora fade_state
	bne @read
	lda power_read
	dec
	sta power_read
@read:
	lda power_left
	beq @over
	; The device needs its time whatever shows. On the cartridge the time is there to be read: it stands still for a while when nothing shows
	jsr power_copy
	bne @count
	lda saving_seen
	bne @count
	lda power_wait
	beq @count
	dec
	sta power_wait
	bra @place
@count:
	lda power_left
	dec
	sta power_left
@over:
	ora power_read
	bne @place
	sta power_word			; both times are over
	rts
@place:
	lda menu_on
	sta saving_on
	jsr place
	sta saving_now
	txa
	sta saving_row
	rts

; place: where the word stands in this frame: not over a box, a question, a boss's bar or the pause's window.
; Out: A = KIND_..., 0 = nowhere; X = row of its letters; saving_tile = where its tiles go. Changes u_a.
place:
	lda menu_next
	bne @none			; a screen opens: it finds the map without the word
	lda menu_on
	beq @no_screen
	cmp #SCREEN_TITLE
	bne @none			; a page has its own
	lda menu_alone
	dec
	bne @none
	lda pause_state
	ora title_black
	bne @none
	lda title_ready
	cmp #THERE + 1
	bcc @none
	ldx #LINE_TITLE
	lda power_word
	beq @beside
	ldx #LINE_HIDDEN
	lda #TILE_NAME - SAVING_TILE
@beside:
	clc
	adc #SAVING_TILE
	sta saving_tile
	lda #KIND_TITLE
	rts
@no_screen:
	lda pause_state
	beq @room
	cmp #P_AWAY
	bcc @room			; the window
	bne :+
	lda pause_want
	cmp #WANT_OPTIONS
	beq @none			; layer 3 is put away next, without the word, ...
	lda pause_screen
	beq @room
	bra @none			; ... or comes back
:
	cmp #P_FIRST			; layer 3 comes back below the window
	bcs @none
	cmp #P_OVER
	bcs @room
@none:
	lda #0
	rts
@room:
	ldx #LINE_LOW
	lda hud_boss
	ora boss_shown
	beq :+
	ldx #LINE_BOSS
:
	lda box_on
	beq @window
	lda box_high
	bne @window
	ldx #LINE_BOX
	lda prompt_on
	ora picture_on
	beq @window
	ldx #LINE_PROMPT
@window:
	lda pause_state
	beq @clear
	cmp #P_WORDS
	beq :+				; it comes behind this frame's map and copies the rows beside it: the word must have left them
	lda pause_shown
	beq @clear
:
	stx <u_a
	lda pause_row
	clc
	adc #PAUSE_ROWS
	cmp <u_a
	bcc @clear			; the word begins below the window
	lda <u_a
	clc
	adc #2
	cmp pause_row
	bcc @clear			; it ends above it
	lda pause_row
	sec
	sbc #3
	tax
@clear:
	cpx #LINE_STATUS
	bcs :+
	lda status_shown
	bne @none			; (only above the pause's window above a question)
:
	; Where are its tiles?
	lda water_here
	cmp #HERE_WATER
	beq @core			; the water has both others
	lda power_word
	bne :+
	jsr words_there			; the pause's words have the first place
	lda #TILE_ROOM
	bcc @tiles
:
	lda name_left
	ora name_visible
	bne @core
	lda #TILE_NAME
	bra @tiles
@core:
	jsr words_there			; they have this one, too, ...
	bcs @nowhere
	lda fade_state
	ora prompt_on
	ora picture_on
	ora status_slide
	bne @nowhere			; ... and here it is who moves for a moment
	lda #TILE_CORE
@tiles:
	sta saving_tile
	lda #KIND_ROOM
	rts
@nowhere:
	lda #0
	rts

; saving_draw: once per frame, from ui_end, when everybody else has written the map: the word's tiles are sent if they are not there, and then its cells
; are written.
; When its place, its tiles or the word itself has changed, the old one goes first. Changes u_a to u_g, u_k.
saving_draw:
	lda saving_on
	cmp menu_on			; a screen has opened or closed since: nothing in video memory is sure
	bne @lost
	lda saving_now
	bne @here
	lda menu_on
	cmp #SCREEN_OPTIONS
	beq @page
	cmp #SCREEN_FILES
	bne @lost
@page:	; its text says whether the word is seen (saving_text). But where the page comes over a word of ours, that is what saving_seen tells of; a list to save has no such text
	lda saving_word_row
	beq @away
@lost:
	lda #0
	sta saving_seen
@away:
	jsr word_away
	lda #0
	sta saving_base
	rts
@here:
	lda fade_state
	cmp #FADE_MOVING
	bne :+
	lda #0				; the fade has all rows. The word is back when it is over
	sta saving_seen
	jmp word_away
:
	; The tiles
	lda power_word
	xba
	asl
	ora saving_tile
	sta <u_k
	lda saving_base
	beq :+
	and #.loword(~DARK)
	cmp <u_k
	beq :+
	jsr word_away			; somebody else has their place from now on, or it is another word
	lda #0
	sta saving_base
:
	lda fade_state
	cmp #FADE_DONE
	bne :+
	lda #DARK
	tsb <u_k
:
	lda <u_k
	cmp saving_base
	beq @loaded
	jsr word_of
	lda f:saving_words + WORD_BYTES,x
	sta <up_size
	clc
	adc #JOB_COST + 3 * UI_MAP_ROW + JOB_COST	; and the word's rows
	jsr room
	bcs @wait
	lda #.loword(saving_tiles)
	bit <u_k
	bpl :+
	lda #.loword(saving_tiles_dark)
:
	clc
	adc f:saving_words + WORD_FROM,x
	sta <up_src
	lda #^saving_tiles
	sta <up_bank
	lda saving_tile
	asl
	asl
	asl
	adc #VRAM_BG3_CHR		; carry is clear
	sta <up_dest
	lda #UP_VRAM
	jsl fupload
	bcs @wait
	lda <u_k
	sta saving_base
@loaded:
	lda saving_word_row
	beq @write
	cmp saving_row
	beq @write
	jsr word_away			; it stood elsewhere
@write:
	lda saving_row
	sta saving_word_row
	sta saving_seen
	ldy #0
	jmp cells
@wait:
	rts
.assert .bankbyte(saving_tiles) = .bankbyte(saving_tiles_dark), error

; word_away: the word out of the map, where it still stands. On a faded screen the fade fills its places with its next picture.
; Changes u_a to u_g.
word_away:
	lda saving_word_row
	bne :+
	rts
:
	ldx fade_state
	beq :+
	inc fade_redraw
	bra @it_is_away
:
	ldy #1
	jsr cells
@it_is_away:
	lda #0
	sta saving_word_row
	rts

; cells: the word's cells in the map. In: A = row of its letters, Y = 0: write them, else take them away. A cell that holds what it should, or one that
; is not ours any more, stays. Changes u_a to u_g.
cells:
	sty <u_g
	sta <u_a
	xba				; * 64
	lsr
	lsr
	sta <u_b
	stz <u_d
	lda saving_base
	jsr word_of
	lda f:saving_words + WORD_BYTES,x
	lsr
	lsr
	lsr
	sta <u_f			; two for each tile
	lda f:saving_words + WORD_CELLS,x
	sta <u_e
	ldy #0
	lda saving_base
	and #TILE_BITS
	ora #ATTR
@cell:
	sta <u_c			; the tile: each cell has its own
	tya
	clc
	adc <u_e
	tax
	; u_g = 0: the word comes, its tile goes into the cell. Else it goes, and a cell that still has its tile becomes empty
	lda f:SAVING_BANK,x
	clc
	adc <u_b
	tax
	lda f:BWRAM + UI_MAP,x
	cmp <u_c
	beq @ours
	lda <u_g
	bne @next
	lda <u_c
	bra @put
@ours:
	lda <u_g
	beq @next
	lda #NOTHING
@put:
	sta f:BWRAM + UI_MAP,x
	inc <u_d
@next:
	iny
	iny
	lda <u_c
	inc
	cpy <u_f
	bne @cell
	lda <u_d
	beq @done
	lda <u_a
	dec
	jsr map_touch
	inc
	jsr map_touch
	inc
	jmp map_touch
@done:
	rts

; word_of: which word is that? In: A = saving_base, or one to be. Out: X = that word's row in saving_words. Changes A.
WORD_CELLS	= 0			; address of its cells in the map
WORD_FROM	= 2			; its first tile, in bytes from saving_tiles or saving_tiles_dark on
WORD_BYTES	= 4			; ... and how many bytes they are
SAVING_BANK	= ^saving_words << 16
word_of:
	and #WORD_BITS			; power_word * 512
	xba
	asl
	tax
	rts

; saving_long: for title.s: does a long word stand on the title? Out: carry set = yes; A = line of the screen, X = its lines, Y = the map's line that comes there.
saving_long:
	lda saving_word_row
	cmp #LINE_HIDDEN
	clc
	bne :+
	lda #TITLE_LONG
	ldx #LINES_LONG
	ldy #LINE_HIDDEN * 8 - 1
	sec
:
	rts

; page_word: what a page has to show. Out: A = 1 + power_word, 0 = nothing. Keeps X, Y.
page_word:
	lda power_left
	ora power_read
	beq :+
	lda power_word
	inc
:
	rts

; saving_field: in each step of a page that has the word as a text: its field is drawn again when the word comes or goes. In: A = number of the field.
; Changes A, X.
saving_field:
	tax
	jsr page_word
	eor saving_seen
	beq :+
	txa
	jmp page_touch
:
	rts

; saving_text: the text of that field: the word, or nothing; saving_seen notes which. Out: X = address, A = bank. Keeps Y.
saving_text:
	jsr page_word
	sta saving_seen
	inc				; 1 = nothing, 2, 4, 6 = the words
	and #$FFFE
	tax
	lda f:@texts,x
	tax
	lda #MENU_BANK
	rts
@texts:	.addr t_nothing, t_saving, t_repairing, t_failed
.segment MENU_DATA
SAVING_LETTERS	= 14			; all of them end at the same point, so the shorter ones have blanks before them
.macro ENDS_THERE words
	.repeat SAVING_LETTERS - .strlen(words)
	.byte " "
	.endrepeat
	.byte words, 0
.endmacro
t_saving:	ENDS_THERE "Saving"
t_nothing	= * - 1
t_repairing:	ENDS_THERE "Repairing Save"
t_failed:	ENDS_THERE "Repair Failed"
.segment UI_CODE

; room: may the word take A bytes of this frame's packet? What is sent behind it goes first: the rows of the map that wait, and a line of the text box.
; Without that a screen's new map could come a frame later than its new tiles. Out: carry set = no. Changes A, u_a.
room:
	sta <u_a
	lda map_last
	sec
	sbc map_first
	bcc :+				; no row waits
	inc
	xba				; * 64
	lsr
	lsr
	clc
	adc #JOB_COST
	adc <u_a
	sta <u_a
:
	lda box_on
	beq :+
	lda <u_a
	clc
	adc #UI_LINE_BYTES + JOB_COST
	sta <u_a
:
	lda <up_left
	cmp <u_a
	bcs :+
	sec
	rts
:
	clc
	rts


