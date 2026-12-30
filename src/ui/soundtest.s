; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The sound test: a page of the options on which every song and every effect of the game can be heard.
;
; Who has a line for it calls sound_test_open; when the page closes, his own lines are drawn again with the hand where it was. All that it asks of the sound part
; goes through host.inc. Nothing of it is saved. Of the game it changes the music alone, and only once a song was
; tried: then the room's song begins anew when the page closes, and the song before it is the one that it was, for <RMU.
; The rule for all routines (registers, D, DB, "Changes") stands at the head of menu.inc.
.include "menu.inc"
.export sound_test_open, sound_test_step, sound_test_draw, sound_test_text, sound_test_goes_on, sound_test_busy
.import settings_soundtrack
.import saving_field, saving_text
.import words_on, words_button, words_end, is_long		; files.s: a text that names buttons

; Rows: those of the page "Title Screen"
ROW_TOP		= 1
ROW_HEAD	= ROW_TOP + 1
ROW_LINE	= ROW_HEAD + 2
ROW_STEP	= 2
ROW_HELP	= 24
ROW_BOTTOM	= ROW_HELP + 2
COL_HAND	= 3
COL_LABEL	= 6
COL_VALUE	= 15
.import options_top : far, options_head : far, options_line : far, options_step_rows : far, options_help : far, options_bottom : far, options_columns : far
.assert options_top = ROW_TOP .and options_head = ROW_HEAD .and options_line = ROW_LINE .and options_step_rows = ROW_STEP, lderror, "soundtest.s and options.s: the rows of the page"
.assert options_help = ROW_HELP .and options_bottom = ROW_BOTTOM .and options_columns = COL_HAND * 256 + COL_LABEL, lderror, "soundtest.s and options.s: the page's last rows, its columns"

.include "../engine/things.inc"

; Lines
SOUNDTRACK	= 0
MUSIC		= 1
EFFECT		= 2
BACK		= 3

SETS		= 3			; soundtracks that a ROM can have
SONGS		= 41			; numbers 1 to 41, and 42, the reprise of the first one, in a soundtrack that has one: songs_there
FAR_STEP	= 10			; with L and R
HELD_FIRST	= 24			; steps of the options (in the pause every frame has one) until a held button counts again ...
HELD_NEXT	= 5			; ... and again

SCREEN_VARS 16				; behind those of the options and of super.s
SCREEN_VAR test_on, 2			; TEST_...: 0 = the page is not there
SCREEN_VAR test_at, 2			; line of the hand
SCREEN_VAR test_hand, 2			; ... where it is drawn
SCREEN_VAR test_set, 2			; soundtrack of the test. The setting of the game stays as it is
SCREEN_VAR test_song, 2			; number of the song on the line
SCREEN_VAR test_effect, 2		; place of the effect in the list
SCREEN_VAR test_plays, 2		; number of the song that the test plays, 0 = none
SCREEN_VAR test_left, 2			; steps that it still lasts, 0 = it goes round
SCREEN_VAR test_loop, 2			; endless effect that is heard, 0 = none
SCREEN_VAR test_took, 2			; not 0: the game's song was taken away
SCREEN_VAR test_now, 2			; ... it was this one
SCREEN_VAR test_before, 2		; ... and this one the song before it; bit 15: it had been told to fade
SCREEN_VAR test_order, 2		; place in `orders`: what the sound part has still to be told, 0 = nothing
SCREEN_VAR test_held, 2			; steps for which a button is held
SCREEN_VAR test_last, 2			; ... and which
SCREEN_VAR test_room, 2			; the room's endless effect: it waits while the page is there, and goes on behind it
.assert screen_var - SCREEN_MEMORY <= OPTIONS_BYTES, error, "the pause does not keep so many"
.export sound_test_leave
.export test_on, test_order

.segment UI_CODE
.a16
.i16

; ---------------------------------------------------------------- the calls

; sound_test_open: from the step of a page of the options: the page comes in place of its lines (TEST_OPENS). The room's endless effect is silent
; meanwhile.
; Changes: A, X, Y, test_....
sound_test_open:
	PUT TEST_OPENS, test_on
	lda #0
	sta test_plays
	sta test_left
	sta test_loop
	sta test_took
	sta test_held
	sta test_effect
	ldx #SOUNDTRACK
	jsr one_set
	bne :+
	inx				; there is nothing to choose
:
	txa
	sta test_at
	sta test_hand
	jsr settings_soundtrack
	sta test_set
	jsl host_song_state		; the song that plays is the first one on the line
	tya
	sta test_song
	jsl host_loop_state
	sta test_room
	cmp #0
	beq :+
	lda #0
	jsl host_loop
:
	lda test_song
	beq song_first
; song_sure: a song that the test's soundtrack does not have is the first one there. Out: carry clear = so it was, test_song is 1 now. Changes A, X.
song_sure:
	jsr songs_there
	cmp test_song
	bcs :+
song_first:
	lda #1
	sta test_song
	clc
:
	rts

; songs_there: Out: A = number of the last song that the test's soundtrack has: SONGS, or one more with a reprise. Changes X.
songs_there:
	lda test_set
	tax
	lda f:host_reprises
:
	dex
	bmi :+
	lsr
	bra :-
:
	lsr
	lda #SONGS
	adc #0
	rts

; one_set: Out: zero flag = the ROM has the Original soundtrack alone.
one_set:
	lda host_sets
	lsr
	rts

; sound_test_busy: Out: zero flag clear = the sound part has still to be told something: the page may not open, and the options may not close. Keeps X,
; Y.
sound_test_busy:
	lda test_order
	rts

; sound_test_goes_on: in each step of the options, with or without the page: the next order for the sound part. One in a step, so that they never wait
; in its queue, where a fourth one would be lost.
sound_test_goes_on:
	lda test_order
	beq @done
	tax
	inc
	sta test_order
	lda f:orders,x
	and #$00FF
	tax
	jmp (order_list,x)
@done:
	rts

; The orders, offsets in order_list. A list of them (orders_...) is carried out one in each step, from test_order on
ORDER_END	= 0
ORDER_QUIET	= 2			; all music stands still, and silence begins as well
ORDER_SILENCE	= 4			; song 0
ORDER_TEST_SET	= 6
ORDER_TEST_SONG	= 8
ORDER_GAME_SET	= 10
ORDER_BEFORE	= 12
ORDER_NOW	= 14
ORDER_AGAIN	= 16			; <RMU
ORDER_FADE	= 18			; if the song had been told to
ORDER_LOUD	= 20
order_list:	.addr order_end, order_quiet, order_silence, order_test_set, order_test_song, order_game_set, order_before, order_now, order_again, order_fade, order_loud
orders:	.byte ORDER_END
; Another soundtrack is told while there is silence: with a song it would load that one first.
orders_play:	.byte ORDER_SILENCE, ORDER_TEST_SET, ORDER_TEST_SONG, ORDER_END
orders_stop:	.byte ORDER_SILENCE, ORDER_END
; The game's song, and behind it the song before: this one is asked for first, and nobody hears it, because the music waits.
orders_back:	.byte ORDER_QUIET, ORDER_GAME_SET, ORDER_BEFORE, ORDER_NOW, ORDER_FADE, ORDER_LOUD, ORDER_END
; ... when both are the same, as behind a jingle: only <RMU leaves it so.
orders_same:	.byte ORDER_QUIET, ORDER_GAME_SET, ORDER_NOW, ORDER_SILENCE, ORDER_AGAIN, ORDER_FADE, ORDER_LOUD, ORDER_END

; order_...: one order each for the sound part (host.inc). They change A, X, Y.
;	end		the list is through: test_order is 0
;	quiet		all music stands still, and at once `silence` as well
;	silence		song 0
;	test_set	the soundtrack of the test; game_set: the one of the setting again
;	test_song	the song that the test plays; before, now: the two that the game had
;	again		the song before goes on, as with <RMU
;	fade		the song fades out, but only when the game's had been told to (bit 15 of test_before)
;	loud		the music goes on
order_end:
	lda #0
	sta test_order
	rts
order_quiet:
	lda #1
	jsl host_song_waits
order_silence:
	lda #0
song_asked:
	jsl host_song
	rts
order_test_set:
	lda test_set
	bra set_asked
order_game_set:
	lda #$FFFF
set_asked:
	jsl host_song_set
	rts
order_test_song:
	lda test_plays
	bra song_asked
order_before:
	lda test_before
	and #$00FF
	bra song_asked
order_now:
	lda test_now
	bra song_asked
order_again:
	jsl host_song_back
	rts
order_fade:
	lda test_before
	bmi :+
	rts
:
	lda #SONG_FADES
	bra song_asked
order_loud:
	lda #0
	jsl host_song_waits
	rts

; ---------------------------------------------------------------- a step

; sound_test_leave: the page closes. START in the pause leaves it, too (options.s). What sounds of the test ends, and the game gets back its soundtrack,
; its song and the one before, when a song was tried. Changes A, X, test_....
sound_test_leave:
	jsr loop_ends
	PUT TEST_CLOSES, test_on	; the options draw their lines
	lda test_room
	beq :+
	jsl host_loop
:
	lda test_took
	beq @done
	jsr song_forget
	lda test_before
	and #$00FF
	cmp test_now
	beq :+
	PUT orders_back - orders, test_order
	rts
:
	PUT orders_same - orders, test_order
	rts
@done:
	rts

; sound_test_step: a step of the open page. Nothing happens until it is drawn. Each line has its part below (@lines).
; Changes: A, X, Y, u_a, u_b, test_..., menu_pressed.
sound_test_step:
	lda test_on
	cmp #TEST_OPEN
	beq :+
@done:
	rts
:
	lda #FIELD_SAVING
	jsr saving_field
	jsr song_ends
	jsr held_again			; into menu_pressed
	lda menu_pressed
	bit #BUTTON_BACK | BUTTON_ITEMS
	bne @leave
	ldx #.loword(-1)
	bit #PAD_UP
	bne @move
	ldx #1
	bit #PAD_DOWN
	bne @move
	lda test_at
	asl
	tax
	jmp (@lines,x)
@lines:	.addr @soundtrack, @music, @effect, @back

@back:
	lda menu_pressed
	bit #BUTTON_JUMP
	beq @done
@leave:
	jmp sound_test_leave

@move:
	txa
	clc
	adc test_at
	and #3				; behind the last line comes the first
	.assert BACK = 3, error
	sta test_at
	cmp #SOUNDTRACK
	bne :+
	jsr one_set
	beq @move			; (it is not chosen; one further)
:
	lda #SOUND_CURSOR
	tsb ui_sound
	lda #FIELD_HELP
	jmp page_touch

@soundtrack:
	jsr way
	beq @no
	stx <u_a
	jsr one_set
	beq @no
	lda test_set
@next:
	clc
	adc <u_a
	bpl :+
	lda #SETS - 1
:
	cmp #SETS
	bcc :+
	lda #0
:
	tax				; is it in this ROM?
	tay
	lda host_sets
:
	dex
	bmi :+
	lsr
	bra :-
:
	lsr
	tya
	bcc @next
	sta test_set
	jsr song_sure
	bcs :+
	lda #FIELD_SONG
	jsr page_touch
:
	lda #FIELD_SET
	jsr turned
	jsr songs_there
	cmp test_plays			; the same song in the other one, so that they can be compared
	bcs :+
	lda #1				; its reprise is the first one there
	sta test_plays
:
	lda test_plays
	beq @no
	jmp song_plays
@no:
	rts

@music:
	lda menu_pressed
	bit #BUTTON_JUMP
	bne @play
	jsr further
	beq @no
	jsr songs_there
	tay
	lda test_song
	dec
	jsr around
	inc
	sta test_song
	lda #FIELD_SONG
	jmp turned
@play:	; the song on the line starts, or it stops when it is the one that plays
	jsr loop_ends
	lda test_song
	cmp test_plays
	bne song_starts
	jsr song_forget			; it plays: then it stops
	PUT orders_stop - orders, test_order
	rts

@effect:	; the same buttons for the effects
	lda menu_pressed
	bit #BUTTON_JUMP
	bne @hear
	jsr further
	beq @no
	lda test_effect
	ldy #EFFECTS
	jsr around
	sta test_effect
	jsr loop_ends
	lda #FIELD_EFFECT
	jmp turned
@hear:
	; an effect without an end lasts until the button is pressed again, any other is heard once
	jsr endless
	cmp #0
	beq @once
	cmp test_loop
	bne :+
	jmp loop_ends
:
	sta test_loop
	jsl host_loop
	lda #FIELD_HELP
	jmp page_touch
@once:
	jsr effect_number
	jsl host_effect
	rts

; song_starts: the song on the line, from its beginning. The first time the game's own song goes: which one it is, and which one was before, is noted
; for the way back.
; In: A = number of the song. Changes X, Y.
song_starts:
	sta test_plays
	lda test_took
	bne song_plays
	jsl host_song_state
	sta test_now
	txa
	sta test_before
	PUT 1, test_took
song_plays:	; the song test_plays, also anew in another soundtrack: how long does it last, and the orders for the sound part
	lda test_plays
	ldx #0
:
	cmp f:songs_that_end,x
	beq :+
	inx
	inx
	inx
	inx
	cpx #SONGS_THAT_END
	bne :-
:
	lda f:songs_that_end + 2,x	; (behind the last one: 0)
	sta test_left
	PUT orders_play - orders, test_order
	lda #FIELD_HELP
	jmp page_touch

; song_ends: a jingle is over: the button plays it again instead of stopping it.
song_ends:
	lda test_left
	beq :+
	dec
	sta test_left
	beq song_forget
:
	rts
; song_forget: the test plays no song any more; its help says "plays it" again. The sound part is not told here.
song_forget:
	lda #0
	sta test_plays
	sta test_left
	lda #FIELD_HELP
	jmp page_touch

; loop_ends: the test's endless effect stops, if there is one. Changes A, X.
loop_ends:
	lda test_loop
	beq :+
	lda #0
	sta test_loop
	jsl host_loop
	lda #FIELD_HELP
	jmp page_touch
:
	rts

; way: which way does he change the line? Out: X = 1 for right, -1 for left; zero flag = none of them. The confirm button goes on as in the options.
way:
	lda menu_pressed
	ldx #1
	bit #PAD_RIGHT | BUTTON_JUMP
	bne :+
	ldx #.loword(-1)
	bit #PAD_LEFT
:
	rts

; further: Out: u_a = how far left, right, L and R lead; zero flag = none of them. Changes A, X.
further:
	lda menu_pressed
	ldx #1
	bit #PAD_RIGHT
	bne :+
	ldx #.loword(-1)
	bit #PAD_LEFT
	bne :+
	ldx #FAR_STEP
	bit #BUTTON_NEXT
	bne :+
	ldx #.loword(-FAR_STEP)
	bit #BUTTON_PREVIOUS
:
	stx <u_a			; (keeps the flag)
	rts

; around: A + u_a on a ring of Y places, 0 to Y - 1. Out: A. Changes u_b. Keeps X, Y.
around:
	sty <u_b
	clc
	adc <u_a
	bpl :+
	clc
	adc <u_b
:
	cmp <u_b
	bcc :+
	sbc <u_b
:
	rts

; turned: field A has another value: it and the help are drawn again, with the cursor's sound. Changes A, X.
turned:
	jsr page_touch
	lda #FIELD_HELP
	jsr page_touch
	lda #SOUND_CURSOR
	tsb ui_sound
	rts

; held_again: a button that is held counts as pressed again and again: first after HELD_FIRST steps, then every HELD_NEXT. Not on the line of the
; soundtrack. Out: menu_pressed. Changes A, test_held, test_last.
HELD		= PAD_LEFT | PAD_RIGHT | BUTTON_PREVIOUS | BUTTON_NEXT
held_again:
	lda test_at			; a soundtrack at a time
	beq @new
	.assert SOUNDTRACK = 0, error
	lda <pad_held
	and #HELD
	beq @new
	cmp test_last
	bne @new
	lda test_held
	inc
	cmp #HELD_FIRST
	bcc :+
	lda menu_pressed
	ora test_last
	sta menu_pressed
	lda #HELD_FIRST - HELD_NEXT
:
	sta test_held
	rts
@new:
	sta test_last
	lda #0
	sta test_held
	rts

; ---------------------------------------------------------------- drawing

; sound_test_draw: draws the page: all of it when it opens and the packet has room, then the hand and the texts that have changed. Changes u_a to u_f,
; u_ptr.
sound_test_draw:
	lda test_on
	cmp #TEST_OPENS
	beq @opening
	lda test_at
	cmp test_hand
	beq @hand_drawn
	lda test_hand
	jsr row_of
	ldx #COL_HAND
	jsr no_hand
	lda test_at
	sta test_hand
	jsr row_of
	ldx #COL_HAND
	jsr hand
@hand_drawn:
	jsr page_draw
@wait:
	rts
@opening:
	ROOM_OR 4, SCREEN_MAP_ROWS * UI_MAP_ROW + 22, @wait
	; the page from its beginning: empty rows above and below, frame, hand, and all its fields
	lda #0
	tax
	jsr menu_colours
	lda #0
	ldx #ROW_TOP
	jsr menu_clear
	lda #ROW_BOTTOM + 1
	ldx #SCREEN_MAP_ROWS
	jsr menu_clear
	lda #ROW_TOP
	ldx #ROW_BOTTOM
	jsr menu_frame_rows
	lda test_hand
	jsr row_of
	ldx #COL_HAND
	jsr hand
	ldx #.loword(test_fields)
	jsr page_start
	PUT TEST_OPEN, test_on
	rts

; row_of: In: A = line. Out: A = its row of the map. Keeps X, Y.
row_of:
	asl
	.assert ROW_STEP = 2, error
	adc #ROW_LINE			; carry is clear
	rts

; ---------------------------------------------------------------- texts

; sound_test_text: a text of the page that changes: help, "Saving", or the name on one of its three lines. In: A = number, TEXT_TEST and on. Out: X =
; address, A = bank.
; Changes Y; the help is put together in files_words (files.s).
sound_test_text:
	and #.loword(~TEXT_TEST)
	asl
	tax
	jmp (@texts,x)
@texts:	.addr help, saving_text, @set, @song, @effect
@set:
	lda test_set
	ldx #.loword(names_sets)
	bra text_of
@song:
	lda test_song
	dec
	ldx #.loword(names_songs)
	bra text_of
@effect:
	lda test_effect
	ldx #.loword(names_effects)
; text_of: text number A of a list whose texts follow one another, each with a 0 behind it. In: A, X = the list in the bank of the names. Out: X =
; address, A = bank. Changes Y.
text_of:
	tay
	beq @here
	sep #$20
	.a8
@letter:
	lda f:NAMES_LONG,x
	inx
	cmp #0
	bne @letter
	dey
	bne @letter
	rep #$20
	.a16
@here:
	lda #^names_sets
	rts

; help: the line at the bottom: what the hand's line does. Out: X = address, A = bank. Changes Y.
help:
	lda test_at
	asl
	tax
	jmp (@lines,x)
@lines:	.addr @soundtrack, @music, @effect, @back
@soundtrack:
	ldx #.loword(help_set)
	bra @this
@back:
	ldx #.loword(help_back)
@this:
	lda #^names_sets
	rts
; What the page's three buttons are called in the player's layout: "A plays it. L and R: ten further." Three names of one letter each, or SELECT among them: then "L/R", because the line
; and files_words have room for 34 letters.
@music:
	ldx #.loword(help_plays)
	lda test_song
	cmp test_plays
	bne @names
	bra @stop
@effect:
	ldx #.loword(help_plays)
	lda test_loop
	beq @names
@stop:
	ldx #.loword(help_stops)
@names:
	phx
	ldy #0
	lda #NAME_YES
	jsr words_button
	plx
	jsr words_on
	lda #NAME_BEFORE
	jsr words_button
	lda #NAME_AFTER
	jsr is_long
	ldx #.loword(help_or)
	bcs :+
	cpy #ALL_SHORT			; carry set = one of the two before it is long
	bcs :+
	ldx #.loword(help_and)
:
	jsr words_on
	lda #NAME_AFTER
	jsr words_button
	ldx #.loword(help_ten)
	jmp words_end

; effect_number: Out: A = the original's number of the effect on the line. Changes X.
effect_number:
	lda test_effect
	tax
	lda f:effect_numbers,x
	and #$00FF
	rts

; endless: Out: A = what host_loop has to be told to hear the effect on the line (1 river, 2 Core, 3 helicopter), 0 = it ends by itself. Changes X.
endless:
	jsr effect_number
	ldx #0
	cmp #40
	beq @river
	cmp #41
	beq @core
	cmp #58
	bne @none
	inx
@core:
	inx
@river:
	inx
@none:
	txa
	rts

; The names. Whoever draws a text gets its bank with it, so they need not lie in the code's. Numbers of the songs and effects are the original's
.segment "PACKED"
NAMES_LONG	= ^names_sets << 16
.macro NAME words
	.byte words, 0
.endmacro
names_sets:
	NAME "Original"
	NAME "Retro"
	NAME "Modern"
.include "soundtest.inc"
help_set:	.byte "Here only. The game keeps its own.", 0
help_back:	.byte 0
; Songs that do not go round, and how long they last in frames: the longest of the soundtracks and a little more
songs_that_end:	.word SONG_GAME_OVER, 19 * 60, SONG_FANFARE_1, 6 * 60, SONG_FANFARE_2, 330, SONG_FANFARE_3, 7 * 60, SONG_TOROKO, 95 * 60
SONGS_THAT_END	= * - songs_that_end
	.word 0, 0

.segment MENU_DATA
	.define TEXT(name, words) name: .byte words, 0
	TEXT t_head, "Sound Test"
	TEXT t_soundtrack, "Soundtrack"
	TEXT t_music, "Music"
	TEXT t_effect, "Effect"
	TEXT t_back, "Back"
	TEXT help_plays, " plays it. "	; behind the name of a button, and both as long: ALL_SHORT
	TEXT help_stops, " stops it. "
	TEXT help_and, " and "
	TEXT help_or, "/"
	TEXT help_ten, ": ten further."
ALL_SHORT	= help_stops - help_plays + 2	; letters of "A plays it. L", and one: a name was longer
.assert help_stops - help_plays = help_and - help_stops, error, "both begin the line in the same length"
FIELD_HELP	= 0			; numbers of the fields
FIELD_SAVING	= 1
FIELD_SET	= 2
FIELD_SONG	= 3
FIELD_EFFECT	= 4
.define ROW_IN_TEST(line) ROW_LINE + (line) * ROW_STEP
test_fields:
	PAGE
	PAGE_FIELD TEXT_OWN + TEXT_TEST, 27, COL_HAND, ROW_HELP, FIELD_LIGHT
	PAGE_FIELD TEXT_OWN + TEXT_TEST + 1, SAVING_COLS, COL_SAVING, ROW_IN_TEST(BACK), 3
	PAGE_FIELD TEXT_OWN + TEXT_TEST + 2, 6, COL_VALUE, ROW_IN_TEST(SOUNDTRACK), 0
	PAGE_FIELD TEXT_OWN + TEXT_TEST + 3, 15, COL_VALUE, ROW_IN_TEST(MUSIC), 0
	PAGE_FIELD TEXT_OWN + TEXT_TEST + 4, 15, COL_VALUE, ROW_IN_TEST(EFFECT), 0
	PAGE_FIELD t_head, 8, 12, ROW_HEAD, 2
	PAGE_FIELD t_soundtrack, 8, COL_LABEL, ROW_IN_TEST(SOUNDTRACK), 0
	PAGE_FIELD t_music, 4, COL_LABEL, ROW_IN_TEST(MUSIC), 0
	PAGE_FIELD t_effect, 5, COL_LABEL, ROW_IN_TEST(EFFECT), 0
	PAGE_FIELD t_back, 4, COL_LABEL, ROW_IN_TEST(BACK), 0
	PAGE_END
	.assert TILE_FREE + page_column * 2 <= PAGE_TILE, error, "the page's texts and its own tiles"
