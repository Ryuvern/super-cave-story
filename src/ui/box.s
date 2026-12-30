; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The text box: letters one by one or line by line, scrolling, face, cursor, item picture and Yes/No.
; What happens in which step is the original's, read from its script routine (0x422510) and the routine that draws the box
; (0x421F10). The numbers below are steps.
; How it hangs together, in the order of a frame:
;	The script engine calls box_... (all of them end in RTL). They note what is to come: letters in put_letters, a whole line in whole_text. Only
;	box_turn draws at once, and only what has waited too long (draw_due).
;	text_step	from ui_begin, in a step: cursor, face and item picture move.
;	text_begin	from ui_begin: the pictures of face and item come out of the ROM, and their sprites into the list.
;	text_draw	from ui_end: the noted letters into the bitmap, and the rows of the map that have changed (draw_...).
;	text_send	from ui_end, before the map: the columns of the bitmap that have changed.
; The box shows three lines of text; a fourth lies under it and comes up when the text scrolls. The four are a ring (box_ring, ring_line), so a line
; keeps its tiles while it moves up: only the map changes, and what the screen shows of it (ui.s, region_box).
; Rules for all routines: ui.inc.
.include "ui.inc"
.include "../main/clock.inc"
.import box_top, box_side, box_side_turned, box_bottom, item_rows, item_beside_yesno, yesno_rising, yesno_rows, yesno_rows_yes, yesno_rows_no
.import seen_clock			; status.s
.import pause_state : far
.import yesno_rising_tiles, yesno_over_tiles, yesno_over_box
.import letters, letters_edge, letter_widths, empty_line_box, empty_line_bare, faces, pictures
.import narrow_plain, narrow_edge, narrow_shifts, narrow_leads
.import up_left
.global save_state
.import items_behind_prompt, items_question
.export ASK_WAIT : abs

TURN_HURRY	= 4			; added in every step while jump or fire is held: then every step is a turn
LETTER_WIDTH	= 6
LINE_LETTERS	= 35			; after so many letters a line breaks by itself, also beside a face
FIXED_LETTERS	= TEXT_COLS * 8 / LETTER_WIDTH	; letters of a whole line that fit without being moved together
SCROLL_STEP	= 4			; pixels
CURSOR_PERIOD	= 20
CURSOR_HIDDEN	= 13			; the cursor is away in the first steps of its period
CURSOR_WRAP	= 256			; the original counts in one byte, so its first period after each 256 steps begins early
FACE_COLUMNS	= 6			; a face slides in by a tile column per step
FACE_COLS	= FACE_STEP / 8		; tiles the text moves to the right beside a face
FACE_CELLS	= 9
FACE_SIZE	= 48
ASK_RISE	= 8			; Yes/No starts this much lower ...
ASK_RISE_STEP	= 4
ASK_WAIT	= 16			; ... and waits before the hand appears and buttons count
PICTURE_DROP	= 8			; the item picture moves down by a pixel per step
RING_LINES	= 4
BELOW		= RING_LINES - 1	; the line under the box: a new line there makes the text scroll
WHOLE_LINE	= $FFFF			; box_column behind a whole line: too far right for the cursor

; A letter that ui_end has to add to the bitmap: character | column << 8 | line of the ring << 14
PUT_LETTERS	= 9			; most of them in one turn: two numbers of four digits and the letter behind them
PUT_COLUMN	= $3F

.segment "UIRAM"
.export ask_time, ask_choice
box_on:		.res 2
box_high:	.res 2			; BOX_HIGH bit
box_border:	.res 2			; not 0 = with frame
box_edge:	.res 2			; 1 = the words have no box, but a dark edge
box_whole_lines: .res 2			; whole lines instead of letters
box_text:	.res 4			; next letter, long pointer
box_waiting:	.res 2			; not 0: box_text has not reached its end
box_line:	.res 2			; line that is written, 0 = the upper one, at most BELOW
scroll_asked:	.res 2			; a new line of this turn was the one under the box: the text scrolls if this turn writes something
box_column:	.res 2			; letters in the line, or WHOLE_LINE
box_ring:	.res 2			; which of the four lines of the bitmap is the upper one
box_scroll:	.res 2			; pixels the text has moved up
box_scrolling:	.res 2
turn_clock:	.res 2			; steps since the last turn of the script
cursor_on:	.res 2
cursor_time:	.res 2			; steps since the last letter, modulo CURSOR_WRAP
cursor_visible:	.res 2			; in this step
cursor_drawn:	.res 2			; 1 = it is in the bitmap, at cursor_line, cursor_x
cursor_line:	.res 2
cursor_x:	.res 2

put_count:	.res 2			; what ui_end has to add to the bitmap: so many letters ...
whole_count:	.res 2			; ... or a whole line of so many

line_live:	.res RING_LINES * 2	; the map shows this line's tiles
line_from:	.res RING_LINES * 2	; columns that have to be sent: first ...
line_to:	.res RING_LINES * 2	; ... and the one behind the last; 0 = none
letter_base:	.res 2			; bitmap line that letter_put draws to, offset in bank $40
letter_table:	.res 2			; 0 = letters for the box, whose colour 1 they turn into 2; for words that stand on the bare picture: 1 = white with a dark edge, 2 = white alone
LETTERS_EDGE	= 1
LETTERS_PLAIN	= 2
letter_column:	.res 2
box_narrow:	.res 2			; not 0: this text has the narrow letters. The option "Letters", asked when a text begins in an empty box
.export letter_column			; the pause (pause.s) puts it back, as the two above

.export draw_frame
draw_frame:	.res 2			; parts of the map that have to be written again
draw_sides:	.res 2
draw_lines:	.res 2
draw_prompts:	.res 2

box_face:	.res 2
face_columns:	.res 2			; how much of it has slid in, in tiles
face_load:	.res 2			; its tiles have to be sent
picture_on:	.res 2
picture_drop:	.res 2
picture_load:	.res 2
prompt_on:	.res 2			; Yes/No is open
prompt_rise:	.res 2			; pixels below its place
ask_time:	.res 2			; steps since it opened, at most ASK_WAIT
ask_choice:	.res 2			; 1 = the hand is at Yes. Behind the answer also BUTTON_OTHER, when that was held beside it

.segment "BWREST" : far		; what is needed only now and then
box_next_whole:	.res 2
whole_line:	.res 2			; line of the ring
whole_text:	.res 4
picture_number:	.res 2

CURSOR_BYTES	= LETTER_BYTES
; Words without a box are noted, line by line: when their edge comes or goes in a pause, they are drawn again. Cartridge RAM behind the blocks of the
; largest room, between what a pause keeps there (KEEP_UI) and MENU_SPRITES. A line's record: a letter for each column, 0 = none, ...
WORDS_KEPT	= $4147A0
KEPT_WHOLE	= LINE_LETTERS		; ... and for a whole line how many letters, 0 = none, and their address
KEPT_BYTES	= KEPT_WHOLE + 1 + 4
.assert KEPT_BYTES .mod 2 = 0, error
.assert WORDS_KEPT + RING_LINES * KEPT_BYTES <= $414840, error, "cartridge RAM: MENU_SPRITES (menu.inc)"
.segment "BWREST2" : far
put_letters:	.res PUT_LETTERS * 2	; the letters of this turn: column, line of the ring and letter. Written and read once for each letter
.segment "BWREST1" : far
box_own_whole:	.res 2			; not 0: the script itself writes whole lines (<TUR, <SAT), not the player's option: the original has their letters 5 points apart
cursor_under:	.res CURSOR_BYTES	; without a box: what the bitmap has in the tiles that the cursor begins in
again_left:	.res 2			; words_again: so many lines are still to come, ...
again_line:	.res 2			; ... the line that it draws, ...
again_from:	.res 2			; ... and its record

; LETTER_AT: A = the noted letter at Y. Keeps X and Y; the flags are not its own.
.macro LETTER_AT
	phx
	tyx
	lda f:put_letters,x
	plx
.endmacro

.segment UI_CODE
.a16
.i16

; ---------------------------------------------------------------- calls from the script

; box_reset: a script begins or ends: no box, no face, no question, letter by letter. Its first turn comes at once.
; Changes: A, X and the box's variables. Keeps Y.
box_reset:
	stz box_on
	stz box_face
	stz face_load
	stz box_whole_lines
	lda #0
	sta box_next_whole
	stz prompt_on
	stz picture_on
	stz picture_load			; one that is still to come would open its box again
	; fall through

; box_jump: the script goes to another event: the box stays as it is, without its text, and the next turn comes at once.
; Changes: A, X, turn_clock, and what clear changes. Keeps Y.
box_jump:
	lda #TURN_STEPS
	sta turn_clock
	stz cursor_time
	bra box_clear

; box_open: opens the box, or empties it when it is open. A face stays, but a box without a frame has none.
; In:      A = BOX_... flags: BOX_HIGH = at the top of the screen, BOX_BARE = without the frame.
; Changes: A, X, box_whole_lines (as the player's option or <SAT says), the other variables of the box. Keeps Y.
box_open:
	pha
	and #BOX_HIGH
	sta box_high
	pla
	eor #BOX_BARE
	and #BOX_BARE
	sta box_border
	bne :+
	stz box_face			; <MS2 has none
	jsr words_edge
	bra @edge
:
	lda #0
@edge:
	sta box_edge
	lda #1
	sta box_on
	sta draw_frame
	sta draw_prompts
	lda set_text_speed		; the player's option "whole" is the scripts' <SAT for every box
	lsr
	ora box_next_whole
	sta box_whole_lines
	lda box_next_whole
	sta box_own_whole
	lda box_face
	beq :+
	sta face_load			; the weapon icons may have taken its place
:
	bra box_clear

; box_close: hides the box with everything in it. Face and item picture are not forgotten: they are there again when a box opens.
; Changes: A, X, and what clear changes. Keeps Y.
box_close:
	stz box_on
	stz box_whole_lines
	stz prompt_on
	; fall through

; box_clear: removes the text from the box. Changes A, X, and what clear changes. Keeps Y.
box_clear:
	jsr clear
	rtl

; clear: no line, no letter, no cursor; what is noted and not drawn yet is dropped. The next text begins in the upper line.
; Changes: A, X, all variables of text and cursor, draw_lines, draw_sides. Keeps Y.
clear:
	lda set_narrow			; the letters of the text that begins now
	sta box_narrow
	stz box_waiting
	stz box_line
	stz scroll_asked
	stz box_column
	stz box_ring			; no line is left, so the ring may begin anew: map_send wants the unseen line behind the others
	stz box_scroll
	stz box_scrolling
	stz cursor_on
	stz cursor_visible
	stz cursor_drawn
	stz put_count
	stz whole_count
	ldx #RING_LINES * 2 - 2
:
	stz line_live,x
	stz line_from,x
	stz line_to,x
	dex
	dex
	bpl :-
	lda #1
	sta draw_lines
	sta draw_sides
	rts

; box_turn: the clock that a script and its text share. Call it once in every step in which the script does not wait for
; something else.
; What the last turn wrote may still wait, because the frames were full (text_draw). The clock goes on meanwhile, and when the next turn comes it is drawn at last:
; so no script takes longer because a frame did. Only a line whose place still waits for its upload holds the script up (line_blocked).
; Out:     carry set = the script runs its next commands now; carry clear = the text scrolls, has used the turn, or it is not time yet.
; Changes: A, X, Y, u_a to u_e, u_ptr, turn_clock, and what feed, scroll and draw_due change.
box_turn:
	lda box_scrolling
	beq @count
	jsr scroll
	bra @wait
@count:
	lda set_text_speed		; the option "fast": two steps in one
	lsr
	lda turn_clock
	adc #1
	sta turn_clock
	lda hud_locked			; buttons make it faster only while the player cannot move
	beq :+
	lda <pad_held
	and #BUTTONS_GO_ON
	beq :+
	lda turn_clock
	clc
	adc #TURN_HURRY
	sta turn_clock
:
	lda turn_clock
	cmp #TURN_STEPS
	bcc @wait
	lda put_count
	ora whole_count
	beq :+
	jsr draw_due
	bne @wait
:	stz turn_clock
	stz scroll_asked
	jsr feed
	rtl
@wait:
	clc
	rtl

; box_say: the script has come to a text.
; In:      X = address, A = bank. It ends at 0 or at a command inside it: box_text stays there.
; Out:     carry clear = it has used this turn; carry set = it is nothing but new lines, and the script goes on.
; Changes: A, X, Y, u_ptr, and what feed changes.
box_say:
	stx box_text
	sta box_text + 2
	lda #1
	sta box_waiting
	jsr feed
	rtl

; box_number: write a number in this turn, together with the letter that follows.
; In:      A = number, at most 9999. Zeroes in front are left out.
; Changes: A, X, Y, u_a, u_b, box_column, cursor_time, ui_sound, and what put and full_line change.
box_number:
	sta <u_a
	stz <u_b			; not 0: a digit has been written
	ldx #0
@place:
	ldy #'0'
	lda <u_a
:
	cmp f:number_places,x
	bcc :+
	sbc f:number_places,x
	iny
	inc <u_b
	bra :-
:
	sta <u_a
	lda <u_b
	bne @write
	cpx #3 * 2			; the last digit is always written
	bne @next
@write:
	phx
	tya
	jsr put
	inc box_column
	plx
@next:
	inx
	inx
	cpx #4 * 2
	bne @place
	lda #SOUND_LETTER
	tsb ui_sound
	stz cursor_time
	jsr full_line
	rtl

; box_whole: whole lines from now on, until the next box_open. Changes A.
box_whole:
	lda #1
	sta box_whole_lines
	sta box_own_whole
	rtl

; box_cursor: In: A = 1 while the script waits for a button, 0 when it goes on. Keeps A, X, Y.
box_cursor:
	sta cursor_on
	rtl

; box_set_face: who speaks. A face that is there already does not slide in again.
; In:      A = face, 0 = none.
; Changes: A, box_face, face_load, face_columns, draw_lines. Keeps X, Y.
box_set_face:
	cmp box_face
	beq :+
	sta box_face
	sta face_load			; 0: nothing to load
	stz face_columns
	lda #1
	sta draw_lines
:
	rtl

; box_picture: the item box with its picture above the text box, or away.
; In:      A as <GIT gives it: below 1000 a weapon, above an item, 0 = none.
; Changes: A, picture_number, picture_on, picture_load, picture_drop, draw_prompts. Keeps X, Y.
box_picture:
	cmp #0
	bne :+
	stz picture_on
	stz picture_load
	bra @draw
:
	cmp #1000
	bcc :+
	sbc #1000 - PICTURE_ITEMS
:
	sta picture_number
	stz picture_drop
	lda #PICTURE_ALONE		; load_picture sees whether there is a face
	sta picture_on
	sta picture_load
@draw:
	lda #1
	sta draw_prompts
	rtl

; box_ask: opens Yes/No. It rises for two steps; the hand, on Yes, comes after ASK_WAIT steps.
; Changes: A, prompt_on, ask_choice, ask_time, prompt_rise, draw_prompts, ui_sound. Keeps X, Y.
box_ask:
	lda #1
	sta prompt_on
	sta draw_prompts
	sta ask_choice
	stz ask_time
	jsr rise
	lda #SOUND_PROMPT
	tsb ui_sound
	rtl

; box_asked: one step of the question. Call it in every step after the one with box_ask, before ui_begin.
; Out:     A = $FFFF not answered yet, 0 No, 1 Yes. The script's next turn then comes in the next step.
; Changes: A, X, ask_time, ask_choice, prompt_on, prompt_rise, draw_prompts, cursor_time, turn_clock, ui_sound. Keeps Y.
box_asked:
	lda ask_time
	cmp #ASK_WAIT
	bcs @buttons
	inc
	sta ask_time
	cmp #ASK_WAIT
	bne :+
	inc draw_prompts		; the hand
:
	jsr rise
	bra @open
@buttons:
	lda ui_pressed
	ora <pad_pressed
	bit #BUTTON_JUMP
	bne @answer
	ldx #1				; left is Yes and right is No, wherever the hand is
	bit #PAD_LEFT
	bne @move
	dex
	bit #PAD_RIGHT
	bne @move
	and #BUTTON_BACK | BUTTON_FIRE	; where one button is "no" and nothing else, it answers so at once. Where it shoots, too, it does nothing here, as in the original
	cmp #BUTTON_BACK
	bne @open
	stx ask_choice
	bra @answer
@move:
	stx ask_choice
	inc draw_prompts
	lda #SOUND_MOVE
	tsb ui_sound
@open:
	lda #$FFFF
	rtl
@answer:
	stz prompt_on
	inc draw_prompts
	stz cursor_time
	lda #TURN_STEPS
	sta turn_clock
	lda #SOUND_SELECT
	tsb ui_sound
	lda <pad_held			; SELECT beside a "Yes" of a save disk: <SVP comes one or two frames later, and a short press is over then (files.s, menu_save_own)
	ora ui_pressed
	ora <pad_pressed
	and #BUTTON_OTHER
	ora ask_choice
	sta ask_choice
	and #1
	rtl

; rise: the prompt's place in its first steps. Beside an item box, which stands still, and over the list its rows of the map are drawn anew for each of them.
; In:      ask_time. Changes A, prompt_rise, draw_prompts. Keeps X, Y.
rise:
	lda ask_time
	asl
	asl
	.assert ASK_RISE_STEP = 4, error
	eor #$FFFF
	sec
	adc #ASK_RISE
	bpl :+
	lda #0
:
	cmp prompt_rise
	beq :+
	sta prompt_rise
	inc draw_prompts
:
	rts

; ---------------------------------------------------------------- the text

; feed: what a text does in a turn: the new lines that come first, then a letter, or a line.
; In:      box_text, box_waiting, box_whole_lines.
; Out:     carry set = the text is over, and the script goes on in the same turn; box_text stands on what ended it.
; Changes: A, X, Y, u_ptr, box_text, box_waiting, box_column, box_line, scroll_asked, box_scrolling, cursor_time, ui_sound, and what is
;          noted: put_..., whole_....
feed:
	lda box_waiting
	beq @over
	lda box_text
	sta <u_ptr
	lda box_text + 2
	sta <u_ptr + 2
	ldy #0
@next:
	lda [<u_ptr],y
	and #$00FF
	cmp #CODES
	bcs @show
	cmp #CR
	bne @code
	iny
	stz box_column
	lda box_on
	beq @next			; without a box there are no lines
	jsr next_line
	bra @next
@code:	; the end, or a command inside the text: box_text stays on it, for the script engine
	tya
	clc
	adc box_text
	sta box_text
	stz box_waiting
@over:
	sec
	rts

@show:	; without a box letters take their time and their sound too, as in the original: some scripts have stray ones
	ldx box_whole_lines
	bne @line
	iny
	phy
	jsr put
	ply
	inc box_column
	lda #SOUND_LETTER
	tsb ui_sound
	stz cursor_time
	jsr full_line
	lda scroll_asked
	bra @scroll
@line:	; everything up to the next new line
	tya
	clc
	adc box_text
	sta whole_text
	lda box_text + 2
	sta whole_text + 2
	phy
:
	iny
	lda [<u_ptr],y
	and #$00FF
	cmp #CODES
	bcs :-
	tya
	sec
	sbc 1,s
	plx
	ldx box_on
	beq :+
	sta whole_count
	jsr new_words
	jsr ring_line
	sta whole_line
:
	lda #WHOLE_LINE
	sta box_column
	lda box_line			; a whole line scrolls into the box from below, also when it was not begun in this turn
	cmp #BELOW
	bne :+
	sta scroll_asked
:
	lda scroll_asked
@scroll:
	beq :+
	sta box_scrolling
:
	tya
	clc
	adc box_text
	sta box_text
	clc
	rts

; put: note a letter for ui_end, at box_column of the current line. Only two lines next to each
; other are at hand: a number, two new lines and a letter in one turn would lose the number. The game's four numbers have a letter behind them.
; In:      A = character.
; Changes: A, X, put_letters, put_count, and what new_words changes. Keeps Y. Without a box nothing happens.
put:
	ldx box_on
	beq @done
	pha
	jsr new_words
	jsr ring_line
	clc				; to the two highest bits
	ror
	ror
	ror
	ora 1,s
	sta 1,s
	lda box_column
	and #PUT_COLUMN
	xba
	ora 1,s
	sta 1,s
	lda put_count
	asl
	tax
	inc put_count
	pla
	sta f:put_letters,x
@done:
	rts

; full_line: break the line when it has no place for another letter, inside a word too.
; Changes: A, X, box_line, box_column, scroll_asked, and what empty_line changes. Keeps Y.
full_line:
	lda box_column
	cmp #LINE_LETTERS
	bcs :+
	rts
:
	lda box_line			; a full line under the box scrolls too
	cmp #BELOW
	bne next_line
	sta scroll_asked
	; fall through

; next_line: go to the beginning of the next line. After the line under the box comes the upper one again, as in the original: there
; stands a line until the text has scrolled. The original writes over it; ours empties it with the first letter that comes (new_words), because only the last
; two lines are at hand.
; Changes: A, X, box_line, box_column, scroll_asked, and what empty_line changes. Keeps Y.
next_line:
	stz box_column
	lda box_line
	inc
	and #RING_LINES - 1
	sta box_line
	cmp #BELOW			; only the line that comes from below is a new one. When a script goes on without words nothing scrolls, and the lines behind it are those that
	bne new_words_end		; stand in the box: they stay, as in the original (0x421F10)
	sta scroll_asked
	; fall through

; empty_line: the current line has no words any more. Changes A, X, line_live, draw_lines, cursor_drawn. Keeps Y.
empty_line:
	jsr ring_line
	asl
	tax
	lda line_live,x
	beq new_words_end
	stz line_live,x
	inc draw_lines
	txa
	lsr
	cmp cursor_line
	bne new_words_end
	stz cursor_drawn		; it went with the line
new_words_end:
	rts

; new_words: letters come. When they are the first of their line (box_column = 0), the words that stood in it go. Changes A, X, keeps Y.
new_words:
	lda box_column
	beq empty_line
	rts

; scroll: one step of the text moving up: SCROLL_STEP points, four of them for a line.
; Changes: A, X, box_scroll, box_scrolling (0 at the end), box_ring, box_line, line_live, draw_sides. Keeps Y.
scroll:
	lda box_scroll
	clc
	adc #SCROLL_STEP
	sta box_scroll
	sta draw_sides
	cmp #LINE_H
	bcc @done
	; A whole line further: the upper line leaves, its place in the ring becomes the line below the box
	stz box_scroll
	stz box_scrolling
	lda box_line
	beq :+				; the line that is written leaves: it keeps its letters
	lda box_ring
	asl
	tax
	stz line_live,x
:
	lda box_ring
	inc
	and #RING_LINES - 1
	sta box_ring
	lda box_line
	dec
	and #RING_LINES - 1
	sta box_line
@done:
	rts

; ring_line: which line of the ring box_line stands for. Out: A. Keeps X, Y.
ring_line:
	lda box_line
	clc
	adc box_ring
	and #RING_LINES - 1
	rts

; For each value of cursor_time a byte: bit 0 = the cursor is there.
cursor_shows:
	.repeat CURSOR_WRAP + 1, i
	.byte (i .mod CURSOR_PERIOD) >= CURSOR_HIDDEN
	.endrepeat

; text_step: what the original's drawing routine moves in each step, only while the box is open: the cursor's blinking, the face that slides in,
; the item picture that comes down.
; Changes: A, X, cursor_visible, cursor_time, face_columns, picture_drop, draw_lines. Keeps Y.
text_step:
	lda box_on
	bne :+
	rts
:
	stz cursor_visible
	lda cursor_on
	beq @cursor_time
	ldx cursor_time
	lda f:cursor_shows,x
	lsr
	bcc @cursor_time
	lda box_column
	cmp #LINE_LETTERS
	bcs @cursor_time
	lda box_line			; the line below the box has none
	cmp #BELOW
	bcs @cursor_time
	inc cursor_visible
@cursor_time:
	lda cursor_time
	inc
	and #CURSOR_WRAP - 1
	sta cursor_time

	lda box_face
	beq @picture
	lda face_columns
	cmp #FACE_COLUMNS
	bcs @picture
	inc face_columns
	inc draw_lines
@picture:
	lda picture_on
	beq @done
	lda picture_drop
	cmp #PICTURE_DROP
	bcs @done
	inc picture_drop
@done:
	rts

; ---------------------------------------------------------------- at the start of the frame: pictures from ROM, sprites

; text_begin: once per frame, from ui_begin. Without a box the cells that face and item box have borrowed go back (cells_back, lend.s). With one:
; the pictures that are still to come, then the sprites of face and item box.
; Changes: A, X, Y, u_a, u_b, face_load, picture_load, picture_on, icons_ready, icons_look, draw_lines, cells_lent, the list of sprites. Queues.
text_begin:
	lda box_on
	bne :+
	jmp cells_back
:
	lda face_load
	beq :+
	jsr load_face
:
	lda picture_load
	beq :+
	jsr load_picture
:
	jsr show_face
	; fall through

; show_picture: the item picture, with the box's colour behind it. Changes A, X, Y.
show_picture:
	lda picture_on
	beq @done
	lda picture_load
	bne @done
	lda #PICTURE_Y - PICTURE_DROP
	clc
	adc picture_drop
	tay
	ldx #PICTURE_X
	lda picture_on			; the palette
	ora #CELL_PICTURE
	jsl fsprite16
	ldx #PICTURE_X + 16
	lda picture_on
	ora #CELL_PICTURE + 2
	jsl fsprite16
	.repeat 3, i			; the hole is a little wider: whole tiles
	ldx #FILL_X + 16 * i
	.if i = 2
	ldx #FILL_END - 16
	.endif
	ldy #PICTURE_Y
	lda picture_on
	ora #CELL_FILL
	jsl fsprite16
	.endrepeat
@done:
	rts

; All sprites of the interface are first in the list and never left out: when a line has more than 34 tiles, the picture chip drops
; the first ones, so the platform must count them before the game adds its own.
; show_face: nine sprites behind the hole in the box. What has not slid in yet stays away, because the jagged edge of the
; box has holes too.
; Changes: A, X, Y, u_a.
show_face:
	lda box_face
	beq @done
	lda face_load
	bne @done
	lda face_columns
	asl
	asl
	asl
	clc
	adc #.loword(TEXT_X - FACE_SIZE)
	sta <u_a			; left edge
	ldy #BOX_LOW_Y + WINDOW_Y
	lda box_high
	beq :+
	ldy #BOX_HIGH_Y + WINDOW_Y
:
	ldx #0
@cell:
	phx
	lda f:face_x,x
	clc
	adc <u_a
	bmi @next
	cmp #TEXT_X - 8
	bcc @next
	phy
	pha
	tya
	clc
	adc f:face_y,x
	tay
	lda f:face_tile,x
	plx
	jsl fsprite16
	ply
@next:
	plx
	inx
	inx
	cpx #FACE_CELLS * 2
	bne @cell
@done:
	rts

face_x:		.word 0, 16, 32, 0, 16, 32, 0, 16, 32
face_y:		.word 0, 0, 0, 16, 16, 16, 32, 32, 32
face_tile:
	.repeat 8, i
	.word (CELL_FACE + i * 2) | FACE_ATTR
	.endrepeat
	.word CELL_FACE_LAST | FACE_ATTR

; ROOM_FOR jobs, bytes: return when the packet cannot take that much more; the caller tries again in the next frame.
.macro ROOM_FOR jobs, bytes
	lda <up_left
	cmp #(jobs) * JOB_COST + (bytes)
	bcs :+
	rts
:
.endmacro

; SEND kind, dest, size: queue a part of the picture at up_src. Moves up_src on.
.macro SEND kind, dest, size
	lda #dest
	sta <up_dest
	lda #size
	sta <up_size
	lda #kind
	jsl fupload
	lda <up_src
	clc
	adc #size
	sta <up_src
.endmacro

; load_face: the picture of box_face into the cells CELL_FACE and its palette. These cells belong to the shots (lend.s saves them) and to the weapon
; icons, which are sent again afterwards. When the packet has no room, face_load stays set and the next frame tries again; until then the box has
; no hole.
; Changes: A, X, Y, u_a, u_b, face_load, picture_on, icons_ready, cells_lent, draw_lines. Queues.
load_face:
	lda picture_on			; an item box that has been alone gives the face its palette. Not loaded yet: load_picture sees the face
	cmp #PICTURE_ALONE
	bne @face
	lda picture_load
	bne @face
	ROOM_FOR 1, 32
	jsr picture_source
	adc #PICTURE_BYTES - 32
	sta <up_src
	SEND UP_CGRAM, 128 + PAL_BESIDE * 16, 32
	lda #PICTURE_BESIDE
	sta picture_on
@face:
	lda #LENT_FACE
	jsr lend
	bcc @lent
	lda f:cells_lent		; saved in this very packet? Its jobs run in their order, so the face can follow at once ...
	and #LENT_FACE
	beq @later
	lda draw_frame			; ... into a box that stands and is empty: letters would have to move beside it in this packet, too, which has no room for that
	ora box_ring			; (map_send, @refused); nor for the Nikumaru counter's row
	ora box_scroll
	ora hud_clock_on
	ora line_live
	bne @later
	lda <up_left			; the face, a new line of text, and the rows of the map with the face's hole
	cmp #2 * VRAM_COST + JOB_COST + FACE_BYTES + VRAM_COST + TEXT_COLS * 32 + VRAM_COST + (ROW_BOX_END - 2 - ROW_TEXT) * UI_MAP_ROW
	bcs @lent
@later:	rts
@lent:
	ROOM_FOR 3, FACE_BYTES
	lda box_face
	; * FACE_BYTES = 1184 = 1024 + 128 + 32
	asl
	asl
	asl
	asl
	asl
	sta <u_a
	asl
	asl
	adc <u_a
	sta <u_a
	lda box_face
	xba
	asl
	asl
	adc <u_a
	adc #.loword(faces)
	sta <up_src
	lda #^faces
	sta <up_bank
	.assert CELL_FACE_LAST + 18 = CELL_FACE, error	; so three jobs do: with four there is no room for the map's rows with the hole behind a new line of text
	SEND UP_VRAM, VRAM_OBJ_CHR + (CELL_FACE_LAST + 16) * 16, 64 + 1024
	SEND UP_VRAM, VRAM_OBJ_CHR + CELL_FACE_LAST * 16, 64
	SEND UP_CGRAM, 128 + PAL_FACE * 16, 32
	stz face_load
	inc draw_lines			; now the box gets its hole
	stz icons_ready			; they shared these tiles
	lda f:cells_lent
	and #.loword(~LENT_ICONS)
	sta f:cells_lent
	rts

; load_picture: the picture of picture_number into the cells CELL_PICTURE. Its palette is that of the icons, or, beside a face, PAL_BESIDE. Without
; room picture_load stays set.
; Changes: A, X, Y, u_a, u_b, picture_load, picture_on, icons_ready, cells_lent. Queues.
load_picture:
	lda #LENT_PICTURE
	jsr lend
	bcc :+
	.assert LENT_PICTURE = 1, error
	lda f:cells_lent		; saved in this very packet? Then the picture can follow at once, as a face does: the box has it from its first frame on ...
	lsr
	bcc @later
	lda <up_left			; ... when it leaves room for a line of text and for the rows of the map with both boxes
	cmp #3 * JOB_COST + PICTURE_BYTES + VRAM_COST + TEXT_COLS * 32 + VRAM_COST + (ROW_BOX_END + 2 + PROMPT_ROWS - ROW_TEXT) * UI_MAP_ROW
	bcc @later
:
	ROOM_FOR 3, PICTURE_BYTES
	jsr picture_source
	SEND UP_VRAM, VRAM_OBJ_CHR + CELL_PICTURE * 16, 192
	SEND UP_VRAM, VRAM_OBJ_CHR + (CELL_PICTURE + 16) * 16, 192
	stz picture_load
	lda box_face
	beq @alone
	lda #PICTURE_BESIDE
	sta picture_on
	SEND UP_CGRAM, 128 + PAL_BESIDE * 16, 32
@later:
	rts
@alone:
	lda #PICTURE_ALONE
	sta picture_on
	SEND UP_CGRAM, 128 + PAL_ICONS * 16, 32
	lda icons_ready			; the status display is away as long as a script has the controls
	beq @later
	stz icons_ready
	lda f:cells_lent
	lsr
	bcc @later			; behind the title nothing is lent and nothing comes back
	rol
	ora #LENT_ICONS
	sta f:cells_lent
	rts

; picture_source: where the item box's picture stands. Out: up_src, up_bank, A = up_src, carry clear. Changes X, u_a.
picture_source:
	lda picture_number
	; * PICTURE_BYTES = 416 = 256 + 128 + 32
	asl
	asl
	asl
	asl
	asl
	sta <u_a			; * 32
	asl
	asl
	adc <u_a
	sta <u_a			; * 160
	lda picture_number
	xba
	adc <u_a
	adc #.loword(pictures)
	ldx #^pictures
	stx <up_bank
	sta <up_src
	rts

; ---------------------------------------------------------------- at the end of the frame: bitmap and map

; text_draw: once per frame, from ui_end: what has changed goes into the bitmap and into the rows of the map. Drawing a whole line can be put off
; when the frame is late (draw_text).
; Changes: A, X, Y, u_a to u_e, u_ptr, letter_..., line_..., cursor_..., draw_..., put_count, whole_count, rows_own (a question takes those rows),
;          seen_clock, palettes_lost, late_frames. Queues (colours, tiles of the question); text_send and map_send send the rest.
text_draw:
	lda box_on
	bne :+
	rts
:
	jsr letters_kind
	jsr draw_text
	lda draw_frame
	beq :+
	stz draw_frame
	jsr frame_map			; it may ask for the next frame, too
:
	lda draw_sides
	beq :+
	jsr sides_map
:
	lda draw_lines
	beq :+
	jsr lines_map
:
	stz draw_sides
	stz draw_lines
	lda draw_prompts
	beq :+
	stz draw_prompts
	jsr prompts_map			; it may ask for the next frame, too
:
	rts

; draw_due: what still waits of the last turn, however late the frame is.
; Out:     zero flag clear = some of it has no place yet (line_blocked).
; Changes: A, X, Y, u_a to u_e, u_ptr, put_count, whole_count, cursor_drawn, letter_..., line_..., draw_lines, late_frames.
draw_due:
	IN_TIME
	jsr letters_kind
	lda cursor_drawn
	beq :+
	jsr cursor_away
	stz cursor_drawn
:	lda put_count
	beq :+
	jsr put_all
:	lda whole_count
	beq :+
	jsr put_whole
:	lda put_count
	ora whole_count
	rts

; draw_text: take the cursor away, add what was noted, put the cursor back.
; Changes: A, X, Y, u_a to u_e, u_ptr, put_count, whole_count (0 when they are drawn), cursor_drawn, cursor_line, cursor_x, late_frames.
draw_text:
	lda put_count
	ora whole_count
	sta <u_a
	lda cursor_drawn
	beq @add
	lda <u_a
	bne @erase
	lda cursor_visible
	bne @add
@erase:
	jsr cursor_away
	stz cursor_drawn
@add:
	lda put_count
	beq @line
	jsr put_all
@line:
	lda whole_count
	beq @cursor
	lda save_state			; this frame has a step of saving already
	bne @cursor
	lda menu_on			; behind a list the world stands: there is time for it, and how long the list is open does not go by the clock
	beq :+
	cmp #SCREEN_CREDITS
	bcc @whole
:	UNLESS_LATE CLOCK_LINE, @late
@whole:
	IN_TIME
	jsr put_whole
@cursor:
	lda put_count			; something still waits: the cursor would be at the wrong place
	ora whole_count
	ora cursor_drawn
	bne @done
	lda cursor_visible
	beq @done
	jsr new_words			; its bitmap may be another line's by now: no cursor over the words that stood there
	jsr ring_line
	jsr line_blocked
	bcs @done
	sta cursor_line
	lda box_column
	jsr letter_x
	sta cursor_x
	inc cursor_drawn
	lda letter_table
	cmp #LETTERS_EDGE
	bne cursor_flip
	bra cursor_edged
@late:
	jsr put_off
	bcs @whole
	bra @cursor
@done:
	rts

; cursor_away: remove the cursor that is in the bitmap at cursor_line, cursor_x. Changes A, X, Y, u_a, u_b, u_ptr.
cursor_away:
	ldx letter_table
	cpx #LETTERS_EDGE
	beq cursor_erase
	; fall through

; cursor_flip: draw the cursor at cursor_line, cursor_x, or remove it: letters are added by exclusive-or.
cursor_flip:
	lda cursor_line
	jsr line_ready
	ldx cursor_x
	lda #CURSOR_CHAR
	jsr letter_put
	bra cursor_mark

; Without a box the cursor has an edge, which may lie on that of the letter before it. So what is there is kept and put back; the column behind it is
; always empty.
cursor_edged:
	jsr cursor_place
	ldy #.loword(cursor_under)
	phb
	mvn #^BWRAM, #^cursor_under
	plb
	dec letter_base			; its table begins a row higher than those of the letters: it alone is white in the first row
	dec letter_base
	ldx cursor_x
	lda #CURSOR_CHAR
	jsr letter_put
	bra cursor_mark

; cursor_erase: what was under it comes back, and its last column is empty again.
cursor_erase:
	jsr cursor_place
	txy
	ldx #.loword(cursor_under)
	phb
	mvn #^cursor_under, #^BWRAM
	plb
	tyx				; behind the last row
	lda #0
	.repeat LETTER_BYTES / 2, i
	sta f:BWRAM + 32 - CURSOR_BYTES + i * 2,x
	.endrepeat
cursor_mark:
	lda cursor_line
	jmp line_mark

; cursor_place: where the cursor begins. Out: X = in the bitmap, its first row, A = bytes there - 1 for mvn, letter_base, letter_column.
; Changes Y, u_ptr, and what line_ready changes, too.
cursor_place:
	lda cursor_line
	jsr line_ready
	lda cursor_x
	lsr
	lsr
	lsr
	sta letter_column
	asl
	asl
	asl
	asl
	asl
	adc letter_base
	adc #(GLYPH_Y - 1) * 2
	tax
	lda #CURSOR_BYTES - 1
	rts

; letter_x: pixels from the start of the line. In: A = column. Changes A, u_a.
letter_x:
	.assert LETTER_WIDTH = 6, error
	asl
	sta <u_a
	asl
	adc <u_a
	rts

; line_blocked: may line A of the ring be started? Not while the line that shares its bitmap has not been sent
; completely. That happens only when an upload was refused, or when both change in the same frame.
; Out:     carry set = not yet.
; Changes: X. Keeps A, Y.
line_blocked:
	pha
	asl
	tax
	lda line_live,x
	bne @free
	txa
	eor #(RING_LINES / 2) * 2
	tax
	lda line_to,x
	beq @free
	pla
	sec
	rts
@free:
	pla
	clc
	rts

; put_all: draw the letters of this turn. If one of their lines is blocked, all wait for the next frame, and so does the script.
; Changes: A, X, Y, u_a, u_b, u_c, u_ptr, put_count (0 when they are drawn).
put_all:
	ldy #0
@look:
	jsr put_line
	jsr line_blocked
	bcs @done
	iny
	iny
	tya
	lsr
	cmp put_count
	bne @look
	ldy #0
@letter:
	phy
	jsr put_line
	jsr line_ready
	ldy #0
	; the letter's place in put_letters, from the stack
	lda 1,s
	tay
	ldx box_border
	bne :+
	jsr keep_letter
:
	LETTER_AT
	xba
	and #PUT_COLUMN
	jsr letter_x
	tax
	LETTER_AT
	and #$00FF
	jsr letter_any
	ply
	phy
	jsr put_line
	jsr line_mark
	ply
	iny
	iny
	tya
	lsr
	cmp put_count
	bne @letter
	stz put_count
@done:
	rts

; put_line: line of the ring of a noted letter. In: Y = its place in put_letters. Changes A.
put_line:
	LETTER_AT
	asl
	rol
	rol
	and #RING_LINES - 1
	rts

; put_whole: draw the line that was noted: a letter every six pixels, as everywhere. The original cuts off what then does not
; fit (four lines of the game); we give each letter of such a line its own width.
; whole_draw: the same for a line that is there and ready (line_again).
; In:      whole_text, whole_count, whole_line; whole_draw also letter_base.
; Changes: A, X, Y, u_a to u_e, u_ptr, whole_count (0 when it is drawn). A blocked line waits.
put_whole:
	lda whole_line
	jsr line_blocked
	bcc :+
	rts
:
	jsr line_ready
	lda box_border
	bne :+
	jsr keep_whole
:
whole_draw:
	stz <u_d			; pixels from the start of the line
	ldy #0
	lda box_narrow
	beq :+
	jmp @narrow
:
	lda whole_count
	cmp #FIXED_LETTERS + 1
	bcc @fixed
	; A line that is too long for six points a letter. letter_widths: low byte = empty columns at a letter's left, high byte = its width
@letter:
	lda whole_text
	sta <u_ptr
	lda whole_text + 2
	sta <u_ptr + 2
	lda [<u_ptr],y
	and #$00FF
	phy
	pha
	sec
	sbc #FIRST_CHAR
	asl
	tax
	lda letter_widths,x
	pha
	and #$00FF			; empty columns at the left
	eor #$FFFF
	sec
	adc <u_d
	tax
	pla
	xba
	and #$00FF
	clc
	adc <u_d
	sta <u_d
	pla
	jsr letter_put
	ply
	iny
	cpy whole_count
	bne @letter
@drawn:
	stz whole_count
	lda whole_line
	asl
	tax
	stz line_from,x
	lda #TEXT_COLS
	sta line_to,x
	rts
@fixed:
	lda whole_text
	sta <u_ptr
	lda whole_text + 2
	sta <u_ptr + 2
	lda [<u_ptr],y
	and #$00FF
	phy
	ldx <u_d
	jsr letter_put
	lda <u_d
	clc
	adc #LETTER_WIDTH
	sta <u_d
	ply
	iny
	cpy whole_count
	bne @fixed
	bra @drawn
@narrow:	; The narrow letters: 5 points apart where the script itself writes whole lines, as in the original; 6 where it types and the player's option
	; makes whole lines of that, unless the line is too long for it. A line that the author has set in the middle gets its blanks back.
	lda #LETTER_WIDTH
	sta <u_e
	lda box_own_whole
	bne @close
	lda whole_count
	cmp #FIXED_LETTERS + 1
	bcc @step
	dec <u_e
	bra @step
@close:
	dec <u_e
	.assert LETTER_WIDTH - 1 = NARROW_STEP, error
	lda whole_text
	sta <u_ptr
	lda whole_text + 2
	sta <u_ptr + 2
	; how many blanks stand in front (Y): blanks and length together name the line in narrow_leads, and that says where its first letter begins
:
	lda [<u_ptr],y
	and #$00FF
	cmp #' '
	bne :+
	iny
	cpy whole_count
	bcc :-
:
	tya
	beq @step
	xba
	ora whole_count
	ldx #NARROW_LEADS * 4 - 4
:
	cmp f:narrow_leads,x
	beq :+
	dex
	dex
	dex
	dex
	bpl :-
	bra @step
:
	lda f:narrow_leads + 2,x
	sta <u_d
@step:
	ldy #0
@thin:
	lda whole_text
	sta <u_ptr
	lda whole_text + 2
	sta <u_ptr + 2
	lda [<u_ptr],y
	and #$00FF
	phy
	ldx <u_d
	jsr narrow_put
	lda <u_d
	clc
	adc <u_e
	sta <u_d
	ply
	iny
	cpy whole_count
	bne @thin
	jmp @drawn

; line_ready: select a line of the ring for letter_put; empty it when it has not been used.
; In:      A = line of the ring.
; Out:     letter_base.
; Changes: A, X, Y, u_ptr, line_live, line_from, line_to, draw_lines.
line_ready:
	asl
	tax
	lda f:line_offsets,x
	sta letter_base
	lda line_live,x
	bne line_is
	inc line_live,x
	lda box_border
	bne line_new
	jsr keep_none
; line_new: an empty line, all of which has to be sent. In: X = line * 2, letter_base. Changes A, X, Y, u_ptr, line_from, line_to, draw_lines.
line_new:
	inc draw_lines
	stz line_from,x
	lda #TEXT_COLS
	sta line_to,x
	lda #.loword(empty_line_box)
	ldy box_border
	bne :+
	lda #.loword(empty_line_bare)
:
	sta <u_ptr
	lda #^empty_line_box
	sta <u_ptr + 2
	ldx letter_base
	lda #UI_LINE_BYTES
	.assert .lobyte(empty_line_box) .mod 2 = 0 && .lobyte(empty_line_bare) .mod 2 = 0, lderror, "the SA-1's DMA out of the ROM begins at an even address"
	jmp copy_rom
line_is:
	rts

; ---- what stands in a line without a box

; kept_line: In: A = line of the ring. Out: X = its record, counted from WORDS_KEPT. Changes A.
kept_line:
	asl
	tax
	lda f:@records,x
	tax
	rts
@records:
	.repeat RING_LINES, i
	.word i * KEPT_BYTES
	.endrepeat

; keep_none: the line begins. In: X = line * 2. Keeps X. Changes A.
keep_none:
	phx
	txa
	lsr
	jsr kept_line
	lda #0
	.repeat (KEPT_WHOLE + 1) / 2, i
	sta f:WORDS_KEPT + i * 2,x
	.endrepeat
	plx
	rts

; keep_letter: a letter of this turn into its line's record. In: Y = its place in put_letters. Changes A, X, u_a. Keeps Y.
keep_letter:
	jsr put_line
	jsr kept_line
	LETTER_AT
	xba
	and #PUT_COLUMN
	stx <u_a
	clc
	adc <u_a
	tax
	sep #$20
	.a8
	LETTER_AT
	sta f:WORDS_KEPT,x
	rep #$20
	.a16
	rts

; keep_whole: a whole line into its record: only how many letters, and where they stand. In: whole_line, whole_count, whole_text. Changes A, X.
keep_whole:
	lda whole_line
	jsr kept_line
	lda whole_text
	sta f:WORDS_KEPT + KEPT_WHOLE + 1,x
	lda whole_text + 2
	sta f:WORDS_KEPT + KEPT_WHOLE + 3,x
	sep #$20
	.a8
	lda whole_count
	sta f:WORDS_KEPT + KEPT_WHOLE,x
	rep #$20
	.a16
	rts

; words_differ: the player may have changed "Outline" (page "Text") in a pause (pause.s asks).
; Out:     carry set = words without a box stand there, and their edge is not what the setting says: call words_again in each frame from now on.
; Changes: A, box_edge, again_left. Keeps X, Y.
words_differ:
	lda box_on
	beq @no
	lda box_border
	bne @no
	jsr words_edge
	cmp box_edge
	beq @no
	sta box_edge			; from here on
	lda #RING_LINES
	sta again_left
	sec
	rts
@no:
	clc
	rts

; words_again: then the pause calls this in each frame, until carry is clear: all lines are drawn again and sent. One at a time, as two share a
; bitmap: the line that is being written comes last, the one before it just before that, so both bitmaps then have what they had.
; Out:     carry clear = all are there.
; Changes: A, X, Y, u_a to u_e, u_ptr, letter_..., line_from, line_to, draw_lines.
words_again:
	; one line after the other: only when all of the last one has gone, and the map, too
	ldx #RING_LINES * 2 - 2
:
	lda line_to,x
	bne @wait
	dex
	dex
	bpl :-
	lda draw_lines
	bne @wait
	lda map_first
	cmp #UI_MAP_ROWS
	bcc @wait
	lda again_left
	beq @all
	dec
	sta again_left
	jsr ring_line
	sec
	sbc again_left
	and #RING_LINES - 1
	jsr line_again
@wait:
	sec
	rts
@all:
	clc
	rts

; line_again: line A of the ring from its record, and the cursor when it stands there. Changes A, X, Y, u_a to u_e, u_ptr.
line_again:
	sta again_line
	asl
	tax
	lda line_live,x
	bne :+
	rts
:
	lda f:line_offsets,x
	sta letter_base
	jsr line_new
	jsr letters_kind
	lda again_line
	jsr kept_line
	txa
	sta again_from
	; its single letters, from the right to the left
	ldy #LINE_LETTERS - 1
@column:
	tya
	clc
	adc again_from
	tax
	lda f:WORDS_KEPT,x
	and #$00FF
	beq @next
	phy
	pha
	tya
	jsr letter_x
	tax
	pla
	jsr letter_any
	ply
@next:
	dey
	bpl @column
	lda again_from
	tax
	lda f:WORDS_KEPT + KEPT_WHOLE,x
	and #$00FF
	beq @cursor
	tay
	lda whole_count			; another whole line may still wait
	pha
	lda whole_line
	pha
	lda whole_text
	pha
	lda whole_text + 2
	pha
	; the noted line takes the place of a new one, is drawn, and what waited comes back
	sty whole_count
	lda again_line
	sta whole_line
	lda f:WORDS_KEPT + KEPT_WHOLE + 1,x
	sta whole_text
	lda f:WORDS_KEPT + KEPT_WHOLE + 3,x
	sta whole_text + 2
	jsr whole_draw
	pla
	sta whole_text + 2
	pla
	sta whole_text
	pla
	sta whole_line
	pla
	sta whole_count
@cursor:
	lda cursor_drawn
	beq @done
	lda cursor_line
	cmp again_line
	bne @done
	lda letter_table
	cmp #LETTERS_EDGE
	beq :+
	jmp cursor_flip
:
	jmp cursor_edged
@done:
	rts

; Two lines share a bitmap: only the line that is written changes. The one before it may still lose its cursor or wait for its
; upload, so it has the other bitmap; line_blocked keeps a line from starting while the one two lines before it still waits.
line_offsets:
	.repeat RING_LINES, i
	.word UI_TEXT + (i & 1) * UI_LINE_BYTES
	.endrepeat
line_vram:
	.repeat RING_LINES, i
	.word VRAM_BG3_CHR + (TILE_TEXT + i * 2 * TEXT_COLS) * 8
	.endrepeat

; line_mark: the two columns at letter_column have changed: text_send sends them. In: A = line of the ring. Changes A, X, line_from, line_to.
line_mark:
	asl
	tax
	lda line_to,x
	bne @more
	lda letter_column		; the first change since the last upload
	sta line_from,x
	bra @end
@more:
	lda letter_column
	cmp line_from,x
	bcs @end
	sta line_from,x
@end:
	lda letter_column
	inc
	inc
	cmp #TEXT_COLS
	bcc :+
	lda #TEXT_COLS
:
	cmp line_to,x
	bcc :+
	sta line_to,x
:
	rts

; words_edge: Out: A = letter table for words that stand on the bare picture, as the option "Outline" has it: LETTERS_EDGE, or 0 without an
; edge (letters_kind makes LETTERS_PLAIN of that). A text asks when it begins; for one that stands, the pause does (words_differ).
; Keeps X, Y.
words_edge:
	lda set_edge_off
	eor #1
	rts

.export narrow_put
; letter_any: a letter with the letters of this text, wide or narrow. In, out: as letter_put. Changes A, X, Y, u_a, u_b, u_c.
letter_any:
	ldy box_narrow
	bne narrow_put
	jmp letter_put

; narrow_put: letter_put for the narrow letters of the option "Letters". The ROM has each of them once, 13 rows of a word, and the SA-1's multiplier moves a
; row to its place: its bits stand in both bytes of the word, so the product with a power of two holds the left column twice in its second and third byte
; and the right one twice in its first and second, which are the two bit planes; a mask takes the other column's bits out (convert.py, narrow_rows).
; With letter_table = 1 the low byte is the edge and the high byte the white. Narrow letters stand close, so there the white wins over an edge that lies on it.
; In:      A = character, X = pixel column of its cell, not negative. letter_base, letter_table.
; Out:     letter_column.
; Changes: A, X, Y, u_a, u_b, u_c.
NARROW_BYTES	= LETTER_BYTES
MCNT		= $2250				; SA-1 arithmetic unit: 0 = multiply, and the engine leaves it so
MA		= $2251
MB		= $2253				; writing its high byte starts the calculation
MR		= $2306
; LETTER_MOVE: what puts a letter's rows to their place. In: X = pixel column. Out: the factor in MA, u_a and u_b = what of a product is the left and the right column, X = place in the bitmap, letter_column. Changes A.
.macro LETTER_MOVE shifts, half
	txa
	and #7
	asl
	sta <u_a
	asl
	adc <u_a
	phx
	tax
	stz MCNT
	lda f:shifts,x
	.ifnblank half
	lsr
	.endif
	sta MA
	lda f:shifts + 2,x
	sta <u_a			; what of the product is the left column, ...
	lda f:shifts + 4,x
	sta <u_b			; ... and the right one
	pla
	lsr
	lsr
	lsr
	sta letter_column
	asl
	asl
	asl
	asl
	asl
	clc
	adc letter_base
	tax
.endmacro
narrow_put:
	sec
	sbc #FIRST_CHAR
	bcs :+
	lda #0
:
	cmp #NARROW_LAST + 1 - FIRST_CHAR
	bcc :+
	lda #0
:
	.assert NARROW_BYTES = 26, error	; n * 26 = n * 2 + n * 8 + n * 16
	asl
	sta <u_a
	asl
	asl
	sta <u_b
	asl
	adc <u_b
	adc <u_a
	tay
	LETTER_MOVE narrow_shifts
	lda letter_table
	beq :+
	cmp #LETTERS_EDGE
	bne @white
	jmp narrow_edged
@white:
	jmp narrow_bare
:
	tya
	clc
	adc #.loword(narrow_plain)
	tay
	phb
	pea .loword(^narrow_plain * $0101)
	plb
	plb
letter_plain:				; of a wide letter, too: DB:Y = its rows, B on the stack
	; For each row: nothing in it: on to the next one (":++"). Else what falls into the left column, then what falls into the right one
	.repeat NARROW_BYTES / 2 - 1, i		; the last row is the edge's alone
	lda a:i * 2,y
	beq :++
	sta f:MB
	lda <u_a			; the product is there five cycles after the write: this read comes later
	and f:MR + 1
	beq :+
	eor f:BWRAM + (GLYPH_Y + i) * 2,x
	sta f:BWRAM + (GLYPH_Y + i) * 2,x
:
	lda <u_b
	and f:MR
	beq :+
	eor f:BWRAM + (GLYPH_Y + i) * 2 + 32,x
	sta f:BWRAM + (GLYPH_Y + i) * 2 + 32,x
:
	.endrepeat
	plb
	rts
narrow_edged:
	tya
	clc
	adc #.loword(narrow_edge)
	tay
	phb
	pea .loword(^narrow_edge * $0101)
	plb
	plb
	.repeat NARROW_BYTES / 2, i
	lda a:i * 2,y
	beq :++
	sta f:MB
	lda <u_a			; the product is there five cycles after the write: this read comes later
	and f:MR + 1
	beq :+
	ora f:BWRAM + (GLYPH_Y + i) * 2,x
	sta <u_c
	xba				; the edge (low byte) only where no white (high byte) is
	eor #$00FF
	ora #$FF00
	and <u_c
	sta f:BWRAM + (GLYPH_Y + i) * 2,x
:
	lda <u_b
	and f:MR
	beq :+
	ora f:BWRAM + (GLYPH_Y + i) * 2 + 32,x
	sta <u_c
	xba
	eor #$00FF
	ora #$FF00
	and <u_c
	sta f:BWRAM + (GLYPH_Y + i) * 2 + 32,x
:
	.endrepeat
	plb
	rts
narrow_bare:	; LETTERS_PLAIN: on nothing, so only the second plane: white is colour 2 there, too
	tya
	clc
	adc #.loword(narrow_plain)
	tay
	phb
	pea .loword(^narrow_plain * $0101)
	plb
	plb
letter_bare:				; of a wide letter, too, as letter_plain
	.repeat NARROW_BYTES / 2 - 1, i
	lda a:i * 2,y
	beq :++
	sta f:MB
	lda <u_a			; the product is there five cycles after the write: this read comes later
	and f:MR + 1
	and #$FF00
	beq :+
	eor f:BWRAM + (GLYPH_Y + i) * 2,x
	sta f:BWRAM + (GLYPH_Y + i) * 2,x
:
	lda <u_b
	and f:MR
	and #$FF00
	beq :+
	eor f:BWRAM + (GLYPH_Y + i) * 2 + 32,x
	sta f:BWRAM + (GLYPH_Y + i) * 2 + 32,x
:
	.endrepeat
	plb
	rts

; letters_kind: Out: letter_table = what the text's letters are now: 0 in a box, LETTERS_EDGE or LETTERS_PLAIN without one. Changes A, X.
letters_kind:
	lda box_edge
	bne :+				; LETTERS_EDGE
	lda #0
	ldx box_border
	bne :+
	lda #LETTERS_PLAIN
:	sta letter_table
	rts

; letter_put: add a letter to the bitmap line letter_base. In: A = character, X = pixel column of its cell.
; The wide letters lie in the ROM as the narrow ones do, each once, and are moved in the same way (narrow_put); without an edge they are put in by the same instructions.
; With letter_table = 1 the white of a letter begins at X + 1, its edge at X, so a row is eight points wide and the multiplier half as large. White is colour 2 and the edge
; colour 1, so the letters are added by or: the edges of neighbours lie on each other, in the empty last column of a letter, never on white. Only "=" fills that column, and no text
; without a box has one.
; In:      letter_base, letter_table, A, X.
; Out:     letter_column: the first of the two columns of tiles that have changed.
; Changes: A, X, Y, u_a, u_b.
letter_put:
	sec
	sbc #FIRST_CHAR
	bcs :+
	lda #0
:
	cmp #128 - FIRST_CHAR
	bcc :+
	lda #0
:
	.assert LETTER_BYTES = 26, error
	asl
	sta <u_a
	asl
	asl
	sta <u_b
	asl
	adc <u_b
	adc <u_a
	ldy letter_table
	cpy #LETTERS_EDGE		; carry: only the edge's table is the other one
	beq @with_edge
	clc
	adc #.loword(letters)
	tay
	LETTER_MOVE narrow_shifts
	lda letter_table
	cmp #LETTERS_PLAIN		; the carry stays until the branch below
	phb
	pea .loword(^letters * $0101)
	plb
	plb
	bcs :+
	jmp letter_plain
:	jmp letter_bare
@with_edge:
	clc
	adc #.loword(letters_edge)
	tay
	LETTER_MOVE narrow_shifts, HALF	; the empty left edge of a line's first letter may lie in column -1; nothing is written there
	phb
	pea .loword(^letters_edge * $0101)
	plb
	plb
	.repeat LETTER_BYTES / 2, i
	lda a:i * 2,y
	beq :++
	sta f:MB
	lda <u_a			; the product is there five cycles after the write: this read comes later
	and f:MR + 1
	beq :+
	ora f:BWRAM + (GLYPH_Y + i) * 2,x
	sta f:BWRAM + (GLYPH_Y + i) * 2,x
:
	lda <u_b
	and f:MR
	beq :+
	ora f:BWRAM + (GLYPH_Y + i) * 2 + 32,x
	sta f:BWRAM + (GLYPH_Y + i) * 2 + 32,x
:
	.endrepeat
	plb
	rts

; text_send: queue the changed columns of the lines.
; Out:     carry set = one was refused: it and those behind it stay marked, and the map must not show them yet (ui.s, ui_end).
; Changes: A, X, line_from, line_to. Queues.
text_send:
	lda box_on
	beq @all
	ldx #0
@line:
	lda line_to,x
	beq @next
	sec
	sbc line_from,x
	asl
	asl
	asl
	asl
	asl
	sta <up_size
	lda line_from,x
	asl
	asl
	asl
	asl
	pha				; words: 16 per column
	adc f:line_vram,x
	sta <up_dest
	pla
	asl
	adc f:line_offsets,x
	sta <up_src
	lda #^BWRAM
	sta <up_bank
	phx
	lda #UP_VRAM
	jsl fupload
	plx
	bcs @refused
	stz line_from,x
	stz line_to,x
@next:
	inx
	inx
	cpx #RING_LINES * 2
	bne @line
@all:
	clc
@refused:
	rts

; text_waits: Out: carry set = a line still has something to send. Changes A, X. Keeps Y.
text_waits:
	lda box_on
	beq @none			; then nobody sends it
	ldx #RING_LINES * 2 - 2
@line:
	lda line_to,x
	bne @some
	dex
	dex
	bpl @line
@none:
	clc
	rts
@some:
	sec
	rts

; ---------------------------------------------------------------- the box's rows of the map

; frame_colours: the darker teeth to the right of the frame and below it have the experience bar's palette: the display is away while a box stands. Over an open screen that palette is
; the selectors', and there the frame has the one of the fade (entry_here); before a boss with the room's picture on our layer the picture has that one then (behind.s),
; and the frame the boss bar's. Changes A, X, draw_frame, palettes_lost. Keeps Y. Queues.
OVER_SCREEN	= (2 ^ 6) << 10
OVER_PICTURE	= (2 ^ 7) << 10
frame_colours:
	ldx #2 * 4 + 1
	lda menu_on
	beq @send
	cmp #SCREEN_ITEMS
	bne :+
	lda f:items_held		; the game's last picture still stands, with the room's name in that palette: menu_colours sends them as the list comes
	bne @done
:
	ldx #6 * 4 + 1
	lda f:water_here
	cmp #HERE_BEHIND
	bne @send
	ldx #7 * 4 + 1
@send:
	stx <up_dest
	lda #.loword(question_colours) + 12
	sta <up_src
	lda #^question_colours
	sta <up_bank
	lda #6
	sta <up_size
	lda #UP_CGRAM
	jsl fupload
	bcc :+
	inc draw_frame			; once more in the next frame
:
	lda menu_on			; a screen gives all palettes back when it closes
	bne @done
	lda #FRAME_COLOURS
	tsb palettes_lost
@done:	rts

; entry_here: A = entry of the frame -> the same with the palette that its darker teeth have now. Keeps X, Y.
entry_here:
	pha
	lda menu_on
	beq @same
	lda 1,s
	and #7 << 10
	cmp #2 << 10
	bne @same
	lda f:water_here
	cmp #HERE_BEHIND
	beq :+
	pla
	eor #OVER_SCREEN
	rts
:	pla
	eor #OVER_PICTURE
	rts
@same:
	pla
	rts

; frame_map: top and bottom row of the frame into the map, or nothing for text without it, and the colours of its darker teeth.
; Changes: A, X, Y, draw_frame (when the colours were refused), palettes_lost. Queues (colours).
frame_map:
	ldx #UI_MAP_ROW - 2
@cell:
	lda #NOTHING
	ldy box_border
	beq :+
	lda box_top,x
:
	sta f:BWRAM + UI_MAP + ROW_BOX * UI_MAP_ROW,x
	lda #NOTHING
	cpy #0
	beq :+
	lda box_bottom,x
	jsr entry_here
:
	sta f:BWRAM + UI_MAP + ROW_BOX_END * UI_MAP_ROW,x
	dex
	dex
	bpl @cell
	lda box_border
	beq :+
	jsr frame_colours
:
	lda #ROW_BOX
	jsr map_touch
	lda #ROW_BOX_END
	jmp map_touch

; sides_map: the frame beside the text. Its rows scroll with the text, so while the text stands between two rows
; other tiles, turned by half a tile, keep it in place.
; Changes: A, X, Y, u_ptr; behind_text (behind.s) also u_a, u_b.
sides_map:
	ldy #box_side
	lda box_scroll
	and #SCROLL_STEP
	beq :+
	ldy #box_side_turned
:
	sty <u_ptr
	ldx #0
@column:
	lda #NOTHING
	ldy box_border
	beq :+
	lda (<u_ptr)
	jsr entry_here
:
	.repeat 8, i
	sta f:BWRAM + UI_MAP + (ROW_TEXT + i) * UI_MAP_ROW,x
	.endrepeat
	ldy #2
	inx
	inx
	cpx #TEXT_COL * 2
	bne :+
	ldx #(TEXT_COL + TEXT_COLS) * 2	; jump over the text
	ldy #2 + TEXT_COLS * 2
:
	tya
	clc
	adc <u_ptr
	sta <u_ptr
	cpx #UI_MAP_ROW
	bcc @column
	jsl behind_text			; below the list, with a boss's room behind it
	jmp touch_lines

; blank_cells: cells of empty box, or of nothing without the frame, in two rows.
; In:      Y = how many, X = offset of the first one in bank $40.
; Changes: A, X (behind them), Y.
blank_cells:
	lda box_border
	beq :+
	lda #BOX_EMPTY - NOTHING
:
	ora #NOTHING
@cell:
	sta f:BWRAM,x
	sta f:BWRAM + UI_MAP_ROW,x
	inx
	inx
	dey
	bne @cell
	rts

; lines_map: the text's tiles in lines that are in use, empty box elsewhere, a hole where the face is. Beside a face the text
; starts FACE_COLS further right. The bitmap does not know that, so text that stands when a face comes moves with the map.
; Changes: A, X, Y, u_a.
lines_map:
	ldy #0				; line of the ring * 2
@line:
	tyx
	lda f:line_tiles,x
	ldx box_border
	bne :+
	ora #6 << 10			; without a box the edge has the dark blue of the fade, and its palette has white as colour 2
:
	sta <u_a
	tyx
	lda f:line_rows,x
	tax				; map offset of its upper row
	lda line_live,y
	beq @empty
	phy
	ldy #TEXT_COLS
	lda box_face
	beq @text
	ldy #FACE_COLS
	jsr blank_cells
	ldy #TEXT_COLS - FACE_COLS
@text:
	lda <u_a
@tile:
	sta f:BWRAM,x
	inc
	sta f:BWRAM + UI_MAP_ROW,x
	inc
	inx
	inx
	dey
	bne @tile
	ply
	bra @hole
@empty:
	phy
	ldy #TEXT_COLS
	jsr blank_cells
	ply
@hole:
	lda box_face
	beq @next
	lda face_load
	bne @next			; not there yet
	lda face_columns
	beq @next
	sta <u_a
	tyx
	lda f:line_rows,x
	tax
	lda #NOTHING
@clear:
	sta f:BWRAM,x
	sta f:BWRAM + UI_MAP_ROW,x
	inx
	inx
	dec <u_a
	bne @clear
@next:
	iny
	iny
	cpy #RING_LINES * 2
	beq touch_lines
	jmp @line
; touch_lines: the eight rows of text of the map have changed. Changes A.
touch_lines:
	lda #ROW_TEXT
:
	jsr map_touch
	inc
	cmp #ROW_BOX_END
	bne :-
	rts

line_tiles:
	.repeat RING_LINES, i
	.word (TILE_TEXT + i * 2 * TEXT_COLS) | FRONT
	.endrepeat
line_rows:
	.repeat RING_LINES, i
	.word UI_MAP + (ROW_TEXT + i * 2) * UI_MAP_ROW + TEXT_COL * 2
	.endrepeat

; prompts_map: item box and Yes/No: their rows of the map, and the tiles and colours that they borrow from the display. What finds no room is asked
; for again through draw_prompts, and so is an item box whose picture is not there yet.
; Changes: A, X, Y, u_a, u_b, u_c, rows_own (0), palettes_lost, draw_prompts, seen_clock. Queues.
.global rows_own, palettes_lost	; status.s
.import question_colours
.import water_here : far, behind_text : far	; ui.s, behind.s
.import items_held : far
prompts_map:
	lda menu_on			; the list of items waits for its first picture, and the game's last one stands with the bars' lines in these rows. Nobody asks yet
	cmp #SCREEN_ITEMS
	bne :+
	lda f:items_held
	beq :+
	inc draw_prompts
	rts
:
	stz rows_own			; the display's bars have had these rows
	lda prompt_on
	beq @colours_there
	lda #.loword(question_colours)	; ... and two of its palettes, for the edge of the question and its hand
	ldx #3 * 4 + 1
	jsr @colours
	lda #.loword(question_colours) + 6
	ldx #5 * 4 + 1
	jsr @colours
@colours_there:
	lda menu_on
	beq :+
	jsr items_behind_prompt		; the open screen shows beside the question
	lda prompt_on
	beq @to_touch
	jsr items_question
	bcc @to_touch
	inc draw_prompts		; its tiles have found no room: once more in the next frame
@to_touch:
	jmp @touch
:
	lda picture_on			; an item box has a hole for its picture: before that is there the room would be seen in it
	beq :+
	lda picture_load
	beq :+
	inc draw_prompts
	rts
:
	ldx #PROMPT_ROWS * UI_MAP_ROW - 2
	lda #NOTHING
@empty:
	sta f:BWRAM + UI_MAP + ROW_PROMPT * UI_MAP_ROW,x
	dex
	dex
	bpl @empty
	lda picture_on
	beq @ask
	ldx #UI_MAP + ROW_PROMPT * UI_MAP_ROW + ITEM_COL * 2
	ldy #item_rows
	lda #ITEM_COLS
	jsr cells
@ask:
	lda prompt_on
	bne @asked
	jmp @touch
@asked:
	lda picture_on
	beq :+
	lda prompt_rise
	bne @rising
:
	; the question: without the hand until buttons count, then with the hand at Yes or at No
	ldy #yesno_rows
	lda ask_time
	cmp #ASK_WAIT
	bcc :+
	ldy #yesno_rows_yes
	lda ask_choice
	bne :+
	ldy #yesno_rows_no
:
	ldx #UI_MAP + (ROW_PROMPT + YESNO_ROW) * UI_MAP_ROW + YESNO_COL * 2
	lda #YESNO_COLS
	jsr cells
	lda picture_on
	beq @touch
	ldx #0				; the item box's right edge lies under the question's first column
	lda ask_time
	cmp #ASK_WAIT
	bcc :+
	ldx #4
	lda ask_choice
	bne :+
	ldx #8
:
	lda a:item_beside_yesno,x
	sta f:BWRAM + UI_MAP + (ROW_PROMPT + YESNO_ROW) * UI_MAP_ROW + YESNO_COL * 2
	lda a:item_beside_yesno + 2,x
	sta f:BWRAM + UI_MAP + (ROW_PROMPT + YESNO_ROW + 1) * UI_MAP_ROW + YESNO_COL * 2
@touch:
	lda #ROW_PROMPT
:
	jsr map_touch
	inc
	cmp #ROW_PROMPT + PROMPT_ROWS
	bne :-
	jmp over_box
@colours:
	sta <up_src
	stx <up_dest
	lda #^question_colours
	sta <up_bank
	lda #6
	sta <up_size
	lda #UP_CGRAM
	jsl fupload
	bcc :+
	inc draw_prompts		; once more in the next frame
:	lda #QUESTION_COLOURS
	tsb palettes_lost
	rts
@rising:	; beside an item box: a row lower, then half a row, for which it has tiles of its own. Its first column has nothing of it yet
	cmp #ASK_RISE_STEP
	bne @low
	jsr words_there
	bcs @low
	lda #.loword(yesno_rising_tiles)
	sta <up_src
	lda #^yesno_rising_tiles
	sta <up_bank
	lda #YESNO_RISING_BYTES
	sta <up_size
	lda #VRAM_BG3_CHR + TILE_QUESTION * 8
	sta <up_dest
	lda #UP_VRAM
	jsl fupload
	bcs @low			; no room for them: it comes up in one step
	ldy #yesno_rising
	lda #YESNO_COLS - 1
	ldx #UI_MAP + (ROW_PROMPT + YESNO_ROW) * UI_MAP_ROW + (YESNO_COL + 1) * 2
	jsr cells
	bra @touch
@low:	; only its upper three rows: the text box covers the last one, and here the rows of the map end
	.assert ASK_RISE = 8 .and YESNO_ROW + 1 + 3 = PROMPT_ROWS, error
	ldx #0
:
	lda a:yesno_rows + 2,x
	sta f:BWRAM + UI_MAP + (ROW_PROMPT + YESNO_ROW + 1) * UI_MAP_ROW + (YESNO_COL + 1) * 2,x
	lda a:yesno_rows + YESNO_COLS * 2 + 2,x
	sta f:BWRAM + UI_MAP + (ROW_PROMPT + YESNO_ROW + 2) * UI_MAP_ROW + (YESNO_COL + 1) * 2,x
	lda a:yesno_rows + 2 * YESNO_COLS * 2 + 2,x
	sta f:BWRAM + UI_MAP + (ROW_PROMPT + YESNO_ROW + 3) * UI_MAP_ROW + (YESNO_COL + 1) * 2,x
	inx
	inx
	cpx #(YESNO_COLS - 1) * 2
	bne :-
	jmp @touch

; pause_prompts: once in each frame of the pause, before the picture is drawn: a question gives the window the tiles it has beside those that stand, and has them again
; when the window goes. Changes A.
.export pause_prompts : far
pause_prompts:
	lda prompt_on
	beq @done
	lda f:pause_state
	cmp #PAUSE_SHOWN
	beq @done
	cmp #PAUSE_AWAY + 1
	bcs @done
	inc draw_prompts
@done:	rtl

; over_box: the question's end lies on the box below it. The frame's first row of the map then has its red, its orange line and its teeth in its first two steps, and the last two lines
; of its teeth when it has come to rest, with three tiles for each: in a room behind those that the question itself needs beside an item box while it rises, over the list in
; the place of the race's counter, which is not there then.
; Changes: A, X, Y, u_a, seen_clock, draw_prompts. Queues.
TILE_OVER	= TILE_QUESTION + YESNO_RISING_BYTES / 16
.assert TILE_OVER + OVER_BYTES / 16 <= TILE_WATER, error, "the Core's water has the tiles behind them"
over_box:
	lda box_border
	beq @nothing
	lda box_high
	beq :+
@nothing:
	rts
:
	stz <u_a			; what the numbers of the tiles are too high by
	ldy #box_top + OVER_COL * 2
	lda prompt_on
	beq @draw
	lda menu_on
	bne :+
	jsr words_there
	bcs @draw
:
	lda prompt_rise
	beq @rest
	ldy #yesno_over_box
	ldx #.loword(yesno_over_tiles)
	cmp #ASK_RISE_STEP
	bne :+
	ldy #yesno_over_box + OVER_COLS * 2
	ldx #.loword(yesno_over_tiles) + OVER_BYTES
	bra :+
@rest:
	ldy #yesno_over_box + 2 * OVER_COLS * 2
	ldx #.loword(yesno_over_tiles) + 2 * OVER_BYTES
:
	.assert ASK_RISE = 2 * ASK_RISE_STEP, error
	stx <up_src
	lda #^yesno_over_tiles
	sta <up_bank
	lda #OVER_BYTES
	sta <up_size
	lda menu_on
	bne :+
	lda #TILE_CLOCK - TILE_OVER
	sta <u_a
	lda #VRAM_BG3_CHR + TILE_OVER * 8
	bra @place
:
	lda #$FFFF			; the counter sends all its tiles when it comes again
	sta seen_clock + 2
	sta seen_clock + 4
	sta seen_clock + 6
	lda #VRAM_BG3_CHR + TILE_CLOCK * 8
@place:
	sta <up_dest
	phy
	lda <u_a
	pha
	lda #UP_VRAM
	jsl fupload
	pla
	sta <u_a
	ply
	bcc @draw
	inc draw_prompts		; no room for them: once more in the next frame
	ldy #box_top + OVER_COL * 2
@draw:
	ldx #0
@cell:
	lda a:0,y
	and #$03FF
	cmp #TILE_CLOCK
	lda a:0,y
	bcc :+
	sbc <u_a
:
	jsr entry_here
	sta f:BWRAM + UI_MAP + ROW_BOX * UI_MAP_ROW + OVER_COL * 2,x
	iny
	iny
	inx
	inx
	cpx #OVER_COLS * 2
	bne @cell
	lda #ROW_BOX
	jmp map_touch

; cells: copy four rows of map entries.
; In:      X = offset in bank $40, Y = address in bank 0, A = columns.
; Changes: A, X, Y, u_a, u_b, u_c.
cells:
	sta <u_a
	lda #4
	sta <u_b
@row:
	phx
	lda <u_a
	sta <u_c
@cell:
	lda a:0,y
	sta f:BWRAM,x
	iny
	iny
	inx
	inx
	dec <u_c
	bne @cell
	pla
	clc
	adc #UI_MAP_ROW
	tax
	dec <u_b
	bne @row
	rts
