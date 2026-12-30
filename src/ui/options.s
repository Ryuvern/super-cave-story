; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The options: a first page, and behind each of its lines a page of its own. A change works at once; it is saved when the hand leaves its line or the screen
; closes.
;
; The tables at the end say everything about a line: `options` its variable, values and explanation, or the page that it opens; `pages` which lines
; belong together; the lists of fields where the words stand. The code above them knows only the few lines that behave in their own way. The rule for
; all routines (registers, D, DB, "Changes") stands at the head of menu.inc.
.include "menu.inc"
.include "version.inc"			; VERSION_NUMBER as a text, VERSION_PLUS "+" or "": src/join/stamp.py makes it from src/VERSION
.export options_step, options_draw, options_sprites, options_text
.export options_open, options_start
.import pause_state : far, pause_options_left
.import title_back, set_block : far, settings_soundtrack
.import saving_field, saving_text
.import sound_test_leave
.import controls_start, layout_before, layout_turned, controls_step, controls_asked, controls_grey, controls_text, controls_ask : far

; Rows of the map: the same on every page, and on that of the sound test (soundtest.s), so the frame never changes. super.s knows those of the title's page
PAGE_TOP	= 1			; the frame's upper edge: as many rows free above it as below its lower one
PAGE_HEAD	= PAGE_TOP + 1
PAGE_OPTION	= PAGE_HEAD + 2
ROW_STEP	= 2
PAGE_HELP	= 24			; what the line of the hand is about
PAGE_BOTTOM	= PAGE_HELP + 2
COL_HAND	= 3
COL_LABEL	= 6
COL_VALUE	= 20
COL_BOXED	= 11			; of a label behind its box
; Our own number, on the first page alone: "SNES Version" and the number, behind it "+" in a build in between. The number stands where it is without the
; "+", which only hangs on
VERSION_ROW	= 20			; in the middle between "Back" and the help, two lines clear of either, so that a second line of help has room
VERSION_MIDDLE	= 128			; under the heading, away from the hand's column and from "Saving"
VERSION_BYTES	= 19			; in the cartridge, whatever it says (stamp.py: SHOWN_MOST)

; The lines, page by page; each page's last one is its "Back". `options` has a row for each in this order, `pages` one for each page, and a page's list of fields two for each
; line.
SOUND		= 0			; the first page: each line opens the page of its name
PICTURE		= 1
TEXTS		= 2
TITLE_SCREEN	= 3
GAMEPLAY	= 4
CONTROLS	= 5
BACK		= 6
SOUNDTRACK	= BACK + 1		; Sound
CREDITS_LINE	= SOUNDTRACK + 1
SOUND_TEST	= SOUNDTRACK + 2	; opens that of soundtest.s
SOUND_BACK	= SOUNDTRACK + 3
WATER_LINE	= SOUND_BACK + 1	; Picture
SKIES_LINE	= WATER_LINE + 1
GLOW_LINE	= WATER_LINE + 2
FLASHES_LINE	= WATER_LINE + 3
PICTURE_BACK	= WATER_LINE + 4
SPEED_LINE	= PICTURE_BACK + 1	; Text
LETTERS_LINE	= SPEED_LINE + 1
EDGE_LINE	= SPEED_LINE + 2
TEXT_BACK	= SPEED_LINE + 3
PAGE_FIRST	= TEXT_BACK + 1		; Title screen
BACKGROUND	= PAGE_FIRST
SUPER_LINE	= PAGE_FIRST + 1	; the three boxes follow
PAGE_BACK	= PAGE_FIRST + 5
PLAY_FIRST	= PAGE_BACK + 1		; Gameplay
NUMBERS_LINE	= PLAY_FIRST
JARS_LINE	= PLAY_FIRST + 1
PLAY_BACK	= PLAY_FIRST + 2
LAYOUT_LINE	= PLAY_BACK + 1		; Controls
JOB_LINE	= LAYOUT_LINE + 1	; the six jobs follow: controls.s
RESET_LINE	= LAYOUT_LINE + 7
CONTROLS_BACK	= LAYOUT_LINE + 8
LINES		= CONTROLS_BACK + 1
ROW_JOBS	= PAGE_OPTION + ROW_STEP
; soundtest.s and super.s write these rows down themselves and stop the build when they are others
.export options_top : far = PAGE_TOP, options_head : far = PAGE_HEAD, options_line : far = PAGE_OPTION, options_step_rows : far = ROW_STEP, options_help : far = PAGE_HELP, options_bottom : far = PAGE_BOTTOM
.export options_columns : far = COL_HAND * 256 + COL_LABEL, options_super : far = PAGE_OPTION + (SUPER_LINE - PAGE_FIRST) * ROW_STEP
.export JOB_LINE : abs, RESET_LINE : abs, ROW_JOBS : abs, FIELD_HELP : abs, FIELD_VALUES : abs

; options_state
OPENING		= 0			; the frame first, so that no text appears in the old tiles
OPEN		= 1
LEAVING		= 2

SCREEN_VARS 0
SCREEN_VAR options_at, 2			; line of the hand
SCREEN_VAR options_state, 2
SCREEN_VAR options_dirty, 2			; not 0: something has changed that is not saved
SCREEN_VAR options_hand, 2			; line where the hand is drawn: it says which page is on the screen
SCREEN_VARS CONTROLS_AT + 6
SCREEN_VAR options_over, 2			; not 0: START in the pause: with the options the whole pause ends
.assert screen_var - SCREEN_MEMORY <= OPTIONS_BYTES, error, "the pause does not keep so many"
SCREEN_VARS 8
.assert screen_var <= super_is, error, "super.s has its variables behind these"
.export options_at, options_dirty, options_over

.segment UI_CODE
.a16
.i16

; options_open: the options as a screen of their own, from the title (title.s). With a room behind the screen it would note the room's sprites first. The hand
; stands on the first line of the first page.
; Changes: u_a to u_f, u_ptr.
; options_start: the same without a screen of its own: in the pause, which has made room for the options. Keeps X, Y.
options_open:
	lda #SCREEN_OPTIONS
	jsr menu_open
	lda menu_alone
	bne options_start
	PUT 6, cover_x0
	PUT 250, cover_x1
	PUT PAGE_TOP * 8, cover_y0
	PUT (PAGE_BOTTOM + 1) * 8, cover_y1
	jsr freeze
options_start:
	lda #0
	sta options_state
	sta options_dirty
	sta test_on
	sta test_order
	sta super_is			; the pause asks for the word's sprites before the page has ever been open
	sta options_at
	sta options_hand
	sta options_over
	jmp controls_start
.assert SOUND = 0, error

; page_of: the page of a line. In: A = line. Out: X = the page's place in `pages`. Keeps A, Y.
page_of:
	ldx #0
@next_page:
	cmp f:pages + PAGES_LAST,x
	beq @found_page
	bcc @found_page
	inx
	inx
	inx
	inx
	inx
	inx
	inx
	inx
	.assert PAGES_BYTES = 8, error
	bra @next_page
@found_page:
	rts

; ---------------------------------------------------------------- a step

; options_step: a step of the open options, whichever page is there. While the sound test is open its own step runs instead (sound_test_step).
; Changes: u_a, u_b, ui_sound, page_any, options_..., the setting of the line (from set_block on), and what controls_step, sound_test_step, settings_save
;          and the host's calls change.
options_step:
	jsr sound_test_goes_on
	lda test_on
	beq @own
	cmp #TEST_OPEN
	bne :+
	jsr ends_pause
	bcc :+
	jsr sound_test_leave
:
	jsr sound_test_step
	lda test_on
	cmp #TEST_CLOSES
	bne :+
	lda options_over
	bne @over
	PUT SOUND_BACK, options_hand	; another line than options_at: all is drawn again
	PUT OPENING, options_state
:
	rts
@over:
	PUT 0, test_on
	PUT LEAVING, options_state
	rts
@own:
	lda options_state
	cmp #OPEN
	beq :+
@none:
	rts
:
	lda #FIELD_SAVING		; the word "Saving" beside "Back"
	jsr saving_field
	lda controls_ask
	beq :+
	jmp controls_asked
:
	jsr ends_pause
	bcs @over
	lda menu_pressed
	bit #BUTTON_BACK | BUTTON_ITEMS
	bne @leave
	ldy #$FFFF
	bit #PAD_UP			; up or down: the hand goes to the next line that can be chosen
	bne @move
	ldy #1
	bit #PAD_DOWN
	beq @value
@move:
	sty <u_a
	lda options_at
@further:
	clc
	adc <u_a
	jsr around
	jsr can
	bcc @further
	sta options_at
	lda #SOUND_CURSOR
	tsb ui_sound
	lda #FIELD_HELP
	jsr page_touch
	lda options_at
	cmp #WATER_LINE
	bcc :+
	cmp #PICTURE_BACK + 1
	bcs :+
	lda #FIELD_NOTE
	jsr page_touch
:
	jmp save
@value:	; no other line: what this one does with left, right and jump. It has values, it opens a page, it is one of the controls' or a "Back"
	lda options_at
	asl
	asl
	asl
	tax
	lda f:options + OPTION_MOST,x
	bne @line
	lda f:options + OPTION_OPENS,x
	bne @opens
	lda options_at
	cmp #JOB_LINE
	bcc :+
	cmp #CONTROLS_BACK
	bcs :+
	jmp controls_step
:
	lda menu_pressed		; "Back"
	bit #BUTTON_JUMP
	beq @stays
@leave:
	lda options_hand
	jsr page_of
	cpx #0
	beq :+
	lda f:pages + PAGES_FROM,x	; one page up, on the line that opened this one
	bra @turn_to
:
	PUT LEAVING, options_state
@stays:
	rts
@opens:
	tax
	lda menu_pressed
	bit #PAD_RIGHT | BUTTON_JUMP
	beq @stays
	cpx #SOUND_TEST
	bne :+
	jsr sound_test_busy
	bne @stays			; the song of the game is still on its way back
	lda #SOUND_CURSOR
	tsb ui_sound
	jsr sound_test_open
	jmp save
:
	lda #SOUND_CURSOR
	tsb ui_sound
	txa
@first:
	jsr can				; the first line that is there
	bcs @turn_to
	inc
	bra @first
@turn_to:
	sta options_at
	PUT OPENING, options_state
	jmp save
@line:	; it has values, 0 to u_b: round and round
	sta <u_b
	ldy #1
	lda menu_pressed
	bit #PAD_RIGHT | BUTTON_JUMP
	bne :+
	ldy #$FFFF
	bit #PAD_LEFT
	beq @stays
:
	; One further, or one back
	sty <u_a
	lda f:options + OPTION_VARIABLE,x
	tax
	cpx #.loword(set_soundtrack - set_block)
	bne @turn
	jsr settings_soundtrack		; what plays, not what was chosen on another cartridge
	ldx #.loword(set_soundtrack - set_block)
	sta set_block,x
@turn:
	cpx #.loword(set_layout - set_block)
	bne @value_on
	jsr layout_before
@value_on:
	lda set_block,x
	clc
	adc <u_a
	bpl :+
	lda <u_b
:
	cmp <u_b
	beq :+
	bcc :+
	lda #0
:
	sta set_block,x
	cpx #.loword(set_soundtrack - set_block)
	bne :+
	phx
	jsr settings_soundtrack		; a set that this ROM does not have is left out
	plx
	cmp set_block,x
	bne @turn
:
	lda #SOUND_CURSOR
	tsb ui_sound
	lda options_at
	cmp #LAYOUT_LINE
	bne :+
	jmp layout_turned
:
	; it has changed: its word is drawn again, and the game takes it over at once
	PUT 1, options_dirty
	lda options_at
	cmp #SUPER_LINE + 1
	bcc :+
	cmp #PAGE_BACK
	bcc @box
:
	jsr on_page
	clc
	adc #FIELD_VALUES
	jsr page_touch
	lda options_at
	cmp #SOUNDTRACK
	beq @soundtrack
	jsl host_settings
	rts
@soundtrack:
	jsr settings_soundtrack
	jsl host_soundtrack
	lda #FIELD_HELP			; each set has its own explanation
	jsr page_touch
	jsr no_reprise			; the credits' song turns white or grey with it, in the same picture
	beq :+
	lda #FIELD_CREDITS
	jsr page_touch
	lda #FIELD_CREDITS_LABEL
	jmp page_touch
:
	rts
@box:	; no text of it changes: super.s draws it
	PUT 1, page_any
	rts

; ends_pause: is START new in the pause? Then all of it ends, wherever he is in the options. Out: carry set = yes, options_over is set. Keeps X, Y.
ends_pause:
	clc
	lda pause_state
	beq @no
	lda menu_pressed
	bit #BUTTON_PAUSE
	beq @no
	PUT 1, options_over
	sec
@no:
	rts

; around: behind the last line of a page follows its first one, and in front of the first the last. In: A = the line in which the hand would come to
; stand, options_at = the one from which it comes: it says which page. Out: A = the line. Changes X.
around:
	pha
	lda options_at
	jsr page_of
	pla
	bmi @last			; in front of the first of all
	cmp f:pages + PAGES_FIRST,x
	bcc @last
	cmp f:pages + PAGES_LAST,x
	beq @done
	bcc @done
	lda f:pages + PAGES_FIRST,x
@done:
	rts
@last:
	lda f:pages + PAGES_LAST,x
	rts

; on_page: how many lines stand above this one on its page? In: A = line. Out: A. Changes X. Keeps Y.
on_page:
	jsr page_of
	sec
	sbc f:pages + PAGES_FIRST,x
	cpx #PAGE_OF_SOUND
	bne @done
	tax				; a line that is not there leaves no gap
	beq @done
	jsr one_soundtrack
	bne :+
	dex
:
	jsr no_reprise
	bne :+
	dex
:
	txa
@done:
	rts

; one_soundtrack: Out: zero flag = this ROM has the Original soundtrack alone. no_reprise: Out: zero flag = no soundtrack of it has a reprise for the
; credits.
; Then there is nothing to choose, and the line is not there: the page has another list of fields, and the hand passes by. Both keep X, Y.
one_soundtrack:
	lda host_sets
	lsr
	rts
no_reprise:
	lda f:host_reprises
	rts

; reprise_plays: Out: carry set = the soundtrack that plays has a reprise. Without one the credits have the original's song whatever is chosen: their line is grey
; and says so. The choice stays for the other soundtracks. Keeps A, X, Y.
reprise_plays:
	pha
	phx
	jsr settings_soundtrack
	tax
	lda f:host_reprises
:
	dex
	bmi :+
	lsr
	bra :-
:
	lsr
	plx
	pla
	rts

; can: may the hand stand on line A? Out: carry set = it is there, and not grey: on the original's background there is no SUPER, without SUPER there are
; no boxes; only a layout of his own has buttons that he can change; and see reprise_plays. Keeps A, X, Y.
can:
	pha
	; the page "Sound": the soundtrack when there are several, the credits' song when one with a reprise plays
	cmp #SOUNDTRACK
	beq @soundtrack
	cmp #CREDITS_LINE
	beq @credits
	cmp #SUPER_LINE
	bcc @yes
	cmp #PAGE_BACK
	bcs @job
	; SUPER's lines: none on the grey background, and the boxes only with SUPER
	lda set_title_plain
	bne @no
	lda 1,s
	cmp #SUPER_LINE
	beq @yes
	lda set_super
	cmp #SUPER_OFF
	bne @yes
@no:
	pla
	clc
	rts
@credits:
	jsr reprise_plays
	bcs @yes
	bra @no
@job:
	cmp #JOB_LINE
	bcc @yes
	cmp #CONTROLS_BACK
	bcs @yes
	; a job's button: only in the layout of his own
	lda set_layout
	cmp #LAYOUTS - 1
	beq @yes
	bra @no
@soundtrack:
	jsr one_soundtrack
	beq @no
@yes:
	pla
	sec
	rts

; save: when something has changed since the last time, the settings go into the cartridge (settings_save). Changes A, X, options_dirty = 0.
save:
	lda options_dirty
	beq :+
	PUT 0, options_dirty
	jsl settings_save
:
	rts

; ---------------------------------------------------------------- drawing

; title_shown: Out: carry set = the page of the title is on the screen, which super.s draws on.
title_shown:
	lda options_hand
	cmp #PAGE_FIRST
	bcc :+
	lda #PAGE_BACK
	cmp options_hand
:
	rts

; controls_shown: Out: carry set = that of the buttons is.
controls_shown:
	lda options_hand
	cmp #LAYOUT_LINE
	.assert CONTROLS_BACK = LINES - 1, error, "the last page"
	rts

; options_sprites: SUPER on the page of the title, then the room's noted sprites. Changes u_a to u_e, spr_who.
options_sprites:
	jsr title_shown
	bcc :+
	jsl super_page_sprites
:
	jmp frozen_draw

; options_draw: draws what has changed: the hand and the texts; the whole page when it opens (OPENING); and it takes the screen down when it is left
; (LEAVING).
; Changes: u_a to u_g, u_j, u_k, u_ptr.
options_draw:
	lda test_on
	beq :+
	cmp #TEST_CLOSES
	beq :+
	jmp sound_test_draw
:
	lda options_state
	beq @opening
	cmp #LEAVING
	bne :+
	jmp @leaving
:
	; has the hand moved?
	lda options_at
	cmp options_hand
	beq @hand_drawn
	lda options_hand
	jsr row_of
	ldx #COL_HAND
	jsr no_hand
	lda options_at
	sta options_hand
	jsr row_of
	ldx #COL_HAND
	jsr hand
@hand_drawn:
	lda page_any
	pha
	jsr page_draw
	pla				; were there texts to draw? Then the grey lines are white now
	cmp #1
	php
	jsr title_shown
	bcs @title
	plp
	bcc @wait			; no text was drawn: it is grey or white as it was
	jsr controls_shown
	bcc @wait
	jmp controls_grey
@title:
	plp
	jsl super_page_draw
@wait:
	rts
@opening:
	lda options_at
	cmp options_hand
	beq @first
	jsr title_shown			; from one page to the other
	bcc :+
	jsl super_page_close
	bcs @wait
:
	ROOM_OR 4, SCREEN_MAP_ROWS * UI_MAP_ROW + PAGE_TILES * 16 + 22, @wait
	lda options_at
	sta options_hand
@first:	; a page from the beginning: colours, frame, hand, and the list of its fields
	PUT 0, test_on
	lda #PAGE_GREY			; palette 2: the lines that cannot be chosen, and our number on the first page
	ldx #PAGE_GREY_SHADOW
	jsr menu_colours
	lda #PAGE_TOP
	ldx #PAGE_BOTTOM
	jsr menu_frame_rows
	lda #0
	ldx #PAGE_TOP
	jsr menu_clear
	lda #PAGE_BOTTOM + 1
	ldx #SCREEN_MAP_ROWS
	jsr menu_clear
	lda options_hand
	jsr row_of
	ldx #COL_HAND
	jsr hand
	jsr title_shown
	bcc :+
	jsl super_page
:
	; the page "Sound" has four lists of fields: with and without the soundtrack's line, with and without that of the credits' song
	lda options_hand
	jsr page_of
	cpx #PAGE_OF_SOUND
	beq :+
	lda f:pages + PAGES_FIELDS,x
	tax
	bra @fields
:
	ldx #0
	jsr one_soundtrack
	beq :+
	inx
	inx
:
	jsr no_reprise
	beq :+
	inx
	inx
	inx
	inx
:
	lda f:sound_lists,x
	tax
@fields:
	jsr page_start
	PUT OPEN, options_state
	rts
@leaving:
	jsr sound_test_busy
	beq :+
	rts				; the song of the game is on its way back
:
	jsr title_shown
	bcc :+
	jsl super_page_close
	bcc :+
	rts
:
	jsr save
	lda pause_state
	beq :+
	jmp pause_options_left
:
	lda menu_alone
	beq :+
	jmp title_back
:
	jmp menu_close

; row_of: the row of the map in which a line stands. In: A = line. Out: A = row, carry clear. Changes X. Keeps Y.
row_of:
	jsr on_page
	asl
	.assert ROW_STEP = 2, error
	adc #PAGE_OPTION
	rts

; ---------------------------------------------------------------- texts

TEXT_VALUE	= 1			; + line: numbers of the texts that change
TEXT_HELP	= TEXT_VALUE + LINES
TEXT_SAVING	= TEXT_HELP + 1
TEXT_NOTE	= TEXT_HELP + 2			; what the original has there
.assert TEXT_NOTE < TEXT_TEST, error, "the numbers of the sound test's texts"
OPTION_VARIABLE	= 0			; offset from set_block
OPTION_OPENS	= 0			; ... or, when the highest value is 0: the first line of the page that it opens, 0 = it is a "Back"
OPTION_MOST	= 2			; highest value
OPTION_VALUES	= 4			; address of its list of words
OPTION_HELP	= 6			; address of the explanation

; options_text: a text of the page that changes, for field_draw (menu.s): the word for a line's value (TEXT_VALUE + line), the explanation of the hand's
; line (TEXT_HELP), what the original has there (TEXT_NOTE), the word "Saving", or one of the sound test's. In: A = its number without TEXT_OWN. Out: X = address, A = bank. Changes Y.
options_text:
	cmp #TEXT_TEST
	bcc :+
	jmp sound_test_text
:
	cmp #TEXT_HELP
	beq @help
	bcc :+
	cmp #TEXT_NOTE
	beq @note
	jmp saving_text
:
	; a value: the list of the line's words, and which of them. The jobs' lines have the names of the buttons
	dec
	cmp #JOB_LINE
	bcc :+
	sbc #JOB_LINE
	jmp controls_text
:
	asl
	asl
	asl
	tax
	lda f:options + OPTION_VALUES,x
	pha
	; the variable says it, but for two lines: the soundtrack that is heard, and the credits' song as it is played
	lda f:options + OPTION_VARIABLE,x
	tax
	cpx #.loword(set_soundtrack - set_block)
	bne :+
	jsr settings_soundtrack
	bra @number
:
	cpx #.loword(set_credits_song - set_block)
	bne :+
	jsr reprise_plays
	lda #CREDITS_ORIGINAL
	bcc @number
:
	lda set_block,x
@number:
	asl
	clc
	adc 1,s
	plx
@word:	; A = where the text's address stands
	tax
	lda f:MENU_LONG,x
	tax
	lda #MENU_BANK
	rts
@help:	; of the line, but for the question for a button, and for the soundtrack and the layout that are chosen
	lda controls_ask
	bne @ask
	lda options_at
	cmp #SOUNDTRACK
	beq @soundtrack
	cmp #LAYOUT_LINE
	beq @layout
	asl
	asl
	asl
	clc
	adc #.loword(options) + OPTION_HELP
	bra @word
@ask:
	ldx #.loword(h_ask)
	lda #MENU_BANK
	rts
@note:	; of the hand's line on the page "Picture"
	lda options_at
	asl
	adc #.loword(n_picture) - WATER_LINE * 2
	bra @word
@layout:
	lda set_layout
	asl
	clc
	adc #.loword(h_layouts)
	bra @word
@soundtrack:
	jsr settings_soundtrack
	asl
	clc
	adc #.loword(h_soundtracks)
	bra @word

; ---------------------------------------------------------------- tables

.segment MENU_DATA
	.define TEXT(name, words) name: .byte words, 0
	TEXT t_options, "Options"
	TEXT t_sound, "Sound"
	TEXT t_picture, "Picture"
	TEXT t_texts, "Text"
	TEXT t_title, "Title Screen"
	TEXT t_play, "Gameplay"
	TEXT t_back, "Back"
	TEXT t_page, ">"			; the line opens a page
t_version:
	.byte .concat("SNES Version ", VERSION_NUMBER, VERSION_PLUS)
	.assert * < t_version + VERSION_BYTES, error, "src/VERSION: the number is too long"
	.res t_version + VERSION_BYTES - *, 0
	TEXT t_soundtrack, "Soundtrack"
	TEXT t_credits, "Credits Song"
	TEXT t_test, "Sound Test"
	TEXT t_water, "Water Tint"
	TEXT t_shades, "Shaded Skies"
	TEXT t_glow, "Glow"
	TEXT t_flashes, "Flashes"
	TEXT t_speed, "Speed"
	TEXT t_letters, "Letters"
	TEXT t_outline, "Outline"		; of the words without a box, and of SUPER
	TEXT t_background, "Background"
	TEXT t_super, "SUPER"
	TEXT t_gradient, "Gradient"
	TEXT t_shadow, "Shadow"
	TEXT t_numbers, "Damage Numbers"
	TEXT t_jars, "Jellyfish Juice"
	TEXT t_controls, "Controls"
	TEXT t_layout, "Layout"
	TEXT t_jump, "Jump"
	TEXT t_shoot, "Shoot"
	TEXT t_items, "Items"
	TEXT t_map, "Map"
	TEXT t_before, "Previous Weapon"
	TEXT t_after, "Next Weapon"
	TEXT t_reset, "Reset"
	; values
	TEXT t_original, "Original"
	TEXT t_snes, "Retro"
	TEXT t_final, "Modern"
	TEXT t_reprise, "Reprise"
	TEXT t_on, "On"
	TEXT t_off, "Off"
	TEXT t_hard, "Hard"
	TEXT t_soft, "Soft"
	TEXT t_normal, "Normal"
	TEXT t_fast, "Fast"
	TEXT t_whole, "Whole Lines"
	TEXT t_wide, "Wide"
	TEXT t_narrow, "Narrow"
	TEXT t_moon, "Moon"
	TEXT t_plain, "Plain"
	TEXT t_white, "White"
	TEXT t_red, "Red"
	TEXT t_one, "One"
	TEXT t_several, "Several"
	TEXT t_1, "1"
	TEXT t_2, "2"
	TEXT t_3, "3"
	TEXT t_custom, "Custom"
	; explanations
	TEXT h_sound, "The music and the sound effects."
	TEXT h_picture, "Water, skies, light and flashes."
	TEXT h_texts, "Its speed, letters and outline."
	TEXT h_title, "Its background, and the word SUPER."
	TEXT h_play, "Damage numbers, and Jellyfish Juice."
	TEXT h_original, "The original game's music."
	TEXT h_snes, "As if it were released in the 90s."
	TEXT h_final, "Best I could get the SPC700 @ 64K."
	TEXT h_credits, "Second song in the credits."
	TEXT h_test, "Hear every song and every effect."
	TEXT h_water, "Adds a tint to things underwater."
	TEXT h_shades, "Skies and backdrops in more shades."
	TEXT h_glow, "Light around fires and screens."
	TEXT h_flashes, "Soft flashes are easier on the eyes."
	TEXT h_speed, "Speed that text is shown."
	TEXT h_letters, "Thickness of text."
	TEXT h_edge, "A dark edge on words without a box."
	TEXT h_background, "Moonlit sky, or grey without SUPER."
	TEXT h_super, "The word over the name of the game."
	TEXT h_gradient, "The letters get darker downwards."
	TEXT h_shadow, "A shadow behind the letters."
	TEXT h_outline, "A thin line around the letters."
	TEXT h_numbers, "Show how much life every hit takes."
	TEXT h_jars, "Carry one jar, or up to four."
	TEXT h_controls, "Which button does what."
	TEXT h_layout_1, "A jumps, X shoots, B goes back."
	TEXT h_layout_2, "B jumps, Y shoots and goes back."
	TEXT h_layout_3, "A jumps, B shoots and goes back."
	TEXT h_custom, "Choose a button for each line below."
	TEXT h_jump, "In menus the same button says yes."
	TEXT h_shoot, "In menus the same button goes back."
	TEXT h_items, "Opens your weapons and items."
	TEXT h_map, "Shows the map, once you have it."
	TEXT h_before, "Takes the weapon before this one."
	TEXT h_after, "Takes the weapon after this one."
	TEXT n_off, "Original: Off"		; on the page "Picture", below the explanation: what the original game does
	TEXT n_hard, "Original: Hard"
	TEXT h_reset, "The buttons of layout 1 again."
	TEXT h_ask, "Press the new one. START: no change."
t_none:	.byte 0
v_soundtrack:	.addr t_original, t_snes, t_final
n_picture:	.addr n_off, n_off, n_off, n_hard, t_none	; its lines from WATER_LINE to PICTURE_BACK
h_soundtracks:	.addr h_original, h_snes, h_final	; the explanation of the one that plays
v_credits:	.addr t_reprise, t_original
CREDITS_ORIGINAL = 1			; of these two
v_on_off:	.addr t_on, t_off
v_off_on:	.addr t_off, t_on
v_flashes:	.addr t_hard, t_soft
v_speed:	.addr t_normal, t_fast, t_whole
v_letters:	.addr t_wide, t_narrow
v_background:	.addr t_moon, t_plain
v_jars:	.addr t_one, t_several
v_super:	.addr t_white, t_red, t_off	; SUPER_...
v_layout:	.addr t_1, t_2, t_3, t_custom
LAYOUTS		= (* - v_layout) / 2
h_layouts:	.addr h_layout_1, h_layout_2, h_layout_3, h_custom

options:	; in the order of the lines
	.macro CHOICE variable, most, values, help
	.word .loword(variable - set_block), most
	.addr values, help
	.endmacro
	.macro OPENS line, help
	.word line, 0
	.addr 0, help
	.endmacro
	.define BACK_LINE OPENS 0, t_none
	.define JOB(help) OPENS 0, help	; its text and its step: controls.s
	OPENS SOUNDTRACK, h_sound
	OPENS WATER_LINE, h_picture
	OPENS SPEED_LINE, h_texts
	OPENS PAGE_FIRST, h_title
	OPENS PLAY_FIRST, h_play
	OPENS LAYOUT_LINE, h_controls
	BACK_LINE
	; Sound. The explanation of its first one: options_text
	CHOICE set_soundtrack, 2, v_soundtrack, h_original
	CHOICE set_credits_song, 1, v_credits, h_credits
	OPENS SOUND_TEST, h_test
	BACK_LINE
	; Picture
	CHOICE set_water, 1, v_off_on, h_water
	CHOICE set_gradients, 1, v_off_on, h_shades
	CHOICE set_glow, 1, v_off_on, h_glow
	CHOICE set_soft_flashes, 1, v_flashes, h_flashes
	BACK_LINE
	; Text
	CHOICE set_text_speed, 2, v_speed, h_speed
	CHOICE set_narrow, 1, v_letters, h_letters
	CHOICE set_edge_off, 1, v_on_off, h_edge
	BACK_LINE
	; Title screen
	CHOICE set_title_plain, 1, v_background, h_background
	CHOICE set_super, 2, v_super, h_super
	CHOICE set_super_gradient, 1, v_off_on, h_gradient
	CHOICE set_super_shadow, 1, v_off_on, h_shadow
	CHOICE set_super_outline, 1, v_off_on, h_outline
	BACK_LINE
	; Gameplay
	CHOICE set_numbers_off, 1, v_on_off, h_numbers
	CHOICE set_jars, 1, v_jars, h_jars
	BACK_LINE
	; Controls. The explanation of its first one: options_text
	CHOICE set_layout, LAYOUTS - 1, v_layout, h_layout_1
	JOB h_jump
	JOB h_shoot
	JOB h_items
	JOB h_map
	JOB h_before
	JOB h_after
	JOB h_reset
	BACK_LINE
.assert * - options = LINES * 8, error, "a row for each line"

PAGES_FIRST	= 0			; first line
PAGES_LAST	= 2			; ... and last one, its "Back"
PAGES_FROM	= 4			; the line that opens it, on the page above
PAGES_FIELDS	= 6			; its list of fields
PAGES_BYTES	= 8
PAGE_OF_SOUND	= PAGES_BYTES
pages:	.word SOUND, BACK, 0, .loword(first_fields)
	.word SOUNDTRACK, SOUND_BACK, SOUND, 0	; (it has four lists: sound_lists)
	.word WATER_LINE, PICTURE_BACK, PICTURE, .loword(picture_fields)
	.word SPEED_LINE, TEXT_BACK, TEXTS, .loword(text_fields)
	.word PAGE_FIRST, PAGE_BACK, TITLE_SCREEN, .loword(title_fields)
	.word PLAY_FIRST, PLAY_BACK, GAMEPLAY, .loword(play_fields)
	.word LAYOUT_LINE, CONTROLS_BACK, CONTROLS, .loword(controls_fields)
.assert * - pages = (BACK + 1) * PAGES_BYTES, error, "a page for each line of the first one, and that itself"

FIELD_HELP	= 0			; numbers of the fields
FIELD_SAVING	= 1
FIELD_VALUES	= 2			; from here on the values, in the order of the lines that are there
FIELD_CREDITS	= FIELD_VALUES + 1	; on the page "Sound", where it has a line for the soundtrack and one for the credits' song
FIELD_CREDITS_LABEL = FIELD_VALUES + 4
FIELD_NOTE	= FIELD_VALUES + 10	; on the page "Picture"
	.define ROW_AT(n) PAGE_OPTION + (n) * ROW_STEP
	; What every page has. n: lines above "Back"; help: row of the explanation, when it is another one. Then VALUE for its values, HEADING, LABEL for its labels, and PAGE_DONE, which has "Back"
	.macro PAGE_WITH n, help
	PAGE
	.ifblank help
	PAGE_FIELD TEXT_OWN + TEXT_HELP, 27, COL_HAND, PAGE_HELP, FIELD_LIGHT
	.else
	PAGE_FIELD TEXT_OWN + TEXT_HELP, 27, COL_HAND, help, FIELD_LIGHT
	.endif
	PAGE_FIELD TEXT_OWN + TEXT_SAVING, SAVING_COLS, COL_SAVING, ROW_AT(n), 3
	page_lines .set n
	.endmacro
	.macro VALUE n, line, columns
	PAGE_FIELD TEXT_OWN + TEXT_VALUE + line, columns, COL_VALUE, ROW_AT(n), 0
	.endmacro
	.macro HEADING text, columns, col, xpos
	PAGE_FIELD text, columns, col, PAGE_HEAD, xpos
	.endmacro
	.macro LABEL n, text, columns
	PAGE_FIELD text, columns, COL_LABEL, ROW_AT(n), 0
	.endmacro
	.macro OPENING_LABEL n, text, columns
	LABEL n, text, columns
	PAGE_FIELD t_page, 1, COL_VALUE, ROW_AT(n), 0
	.endmacro
	; Its columns may lie in tiles that the page of the title has for its window: super_page sends those each time it opens, with the whole map
	.macro PAGE_DONE more
	PAGE_FIELD t_back, 4, COL_LABEL, ROW_AT(page_lines), 0
	.ifnblank more
	more
	.endif
	PAGE_END
	.assert TILE_FREE + page_column * 2 <= PAGE_TILE, error, "the page's texts and its own tiles"
	.endmacro
	.macro VERSION_FIELD
	.local at
	at = VERSION_MIDDLE - (.strlen(VERSION_NUMBER) + 13) * 3
	PAGE_FIELD t_version, (((at & 7) + (.strlen(VERSION_NUMBER) + 14) * 6 + 7) / 8), at / 8, VERSION_ROW, (at & 7) | FIELD_GREY
	.endmacro
first_fields:
	PAGE_WITH BACK
	HEADING t_options, 6, 13, 3
	OPENING_LABEL SOUND, t_sound, 4
	OPENING_LABEL PICTURE, t_picture, 6
	OPENING_LABEL TEXTS, t_texts, 3
	OPENING_LABEL TITLE_SCREEN, t_title, 9
	OPENING_LABEL GAMEPLAY, t_play, 6
	OPENING_LABEL CONTROLS, t_controls, 6
	PAGE_DONE VERSION_FIELD		; the last one: nothing else comes later because of it
; Sound. music: 1 = there is a soundtrack to choose; reprise: 1 = ... and the credits' song
	.macro SOUND_PAGE music, reprise
	PAGE_WITH music + reprise + 1
	.if music
	VALUE 0, SOUNDTRACK, 6
	.endif
	.if reprise
	.assert music = 0 || * = both_fields + FIELD_CREDITS * FIELD_BYTES, error, "the number of this field"
	PAGE_FIELD TEXT_OWN + TEXT_VALUE + CREDITS_LINE, 6, COL_VALUE, ROW_AT(music), FIELD_REPRISE
	.endif
	HEADING t_sound, 5, 14, 1
	.if music
	LABEL 0, t_soundtrack, 8
	.endif
	.if reprise
	.assert music = 0 || * = both_fields + FIELD_CREDITS_LABEL * FIELD_BYTES, error, "the number of this field"
	PAGE_FIELD t_credits, 9, COL_LABEL, ROW_AT(music), FIELD_REPRISE
	.endif
	OPENING_LABEL music + reprise, t_test, 8
	PAGE_DONE
	.endmacro
sound_lists:	.addr neither_fields, music_fields, reprise_fields, both_fields
neither_fields:	SOUND_PAGE 0, 0
music_fields:	SOUND_PAGE 1, 0
reprise_fields:	SOUND_PAGE 0, 1			; (no ROM has it)
both_fields:	SOUND_PAGE 1, 1
	.macro NOTE_FIELD
	.assert * = picture_fields + FIELD_NOTE * FIELD_BYTES, error, "the number of this field"
	PAGE_FIELD TEXT_OWN + TEXT_NOTE, 11, COL_HAND, PAGE_HELP, FIELD_LIGHT
	.endmacro
picture_fields:
	PAGE_WITH 4, PAGE_HELP - 2
	VALUE 0, WATER_LINE, 3
	VALUE 1, SKIES_LINE, 3
	VALUE 2, GLOW_LINE, 3
	VALUE 3, FLASHES_LINE, 3
	HEADING t_picture, 6, 13, 3
	LABEL 0, t_water, 8
	LABEL 1, t_shades, 9
	LABEL 2, t_glow, 3
	LABEL 3, t_flashes, 6
	PAGE_DONE NOTE_FIELD
text_fields:
	PAGE_WITH 3
	VALUE 0, SPEED_LINE, 9
	VALUE 1, LETTERS_LINE, 5
	VALUE 2, EDGE_LINE, 3
	HEADING t_texts, 4, 14, 4
	LABEL 0, t_speed, 4
	LABEL 1, t_letters, 6
	LABEL 2, t_outline, 6
	PAGE_DONE
title_fields:
	PAGE_WITH 5
	VALUE 0, BACKGROUND, 4
	VALUE 1, SUPER_LINE, 4
	HEADING t_title, 10, 11, 4
	LABEL 0, t_background, 8
	LABEL 1, t_super, 4
	PAGE_FIELD t_gradient, 6, COL_BOXED, ROW_AT(2), 0
	PAGE_FIELD t_shadow, 5, COL_BOXED, ROW_AT(3), 0
	PAGE_FIELD t_outline, 6, COL_BOXED, ROW_AT(4), 0
	PAGE_DONE
play_fields:
	PAGE_WITH 2
	VALUE 0, NUMBERS_LINE, 3
	VALUE 1, JARS_LINE, 6
	HEADING t_play, 6, 13, 0
	LABEL 0, t_numbers, 11
	LABEL 1, t_jars, 12
	PAGE_DONE
controls_fields:
	PAGE_WITH 8
	VALUE 0, LAYOUT_LINE, 5
	.repeat 6, i
	VALUE i + 1, JOB_LINE + i, 6
	.endrepeat
	HEADING t_controls, 6, 13, 0
	LABEL 0, t_layout, 5
	LABEL 1, t_jump, 3
	LABEL 2, t_shoot, 4
	LABEL 3, t_items, 4
	LABEL 4, t_map, 3
	LABEL 5, t_before, 12
	LABEL 6, t_after, 9
	LABEL 7, t_reset, 4
	PAGE_DONE
