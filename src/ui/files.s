; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The three saved games: load one, or save. One frame: the list, and below it what the chosen game holds. The title's list can also erase one, and the
; counter's record.
; Behind it stands the saving without a list (menu_save_own), and how a saved game is entered (enter_saved, menu_load_used).
; The rule for all routines (registers, D, DB, "Changes") stands at the head of menu.inc.
.include "menu.inc"
.include "../main/clock.inc"
.export files_step, files_draw, files_sprites, files_text
.export words_on, words_button, words_end, is_long
.export load_open, save_open, save_failed, enter_saved
.import title_back, title_load, title_other, title_at : far
.import ask_choice, text_draw
.import settings_sure, saving_field, saving_text, set_slot_kept : far, power_copy, power_written, power_quiet : far, power_saving : far

SLOTS		= SAVE_SLOTS
ROW_HEAD	= 2
ROW_SLOT	= 5			; first saved game ...
ROW_STEP	= 3			; ... and rows from one to the next
COL_HAND	= 3
COL_NAME	= 6
COL_TIME	= 24
ROW_ICONS	= 15
COL_PICTURES	= 4
COL_NUMBERS	= 20
ROW_THINGS	= 18
ROW_BOTTOM	= 21
ROW_RECORD	= 21			; behind the title: the counter's record, when there is one, and ...
ROW_HINT	= 23			; ... which button erases; one line higher without a record
HINT_STEP	= 2
COLS_HEAD	= 26			; the text above: columns of its field, and ...
HEAD_LETTERS	= (COLS_HEAD * 8 - 4) / 6	; ... as many letters: "Overwrite file? SELECT: Yes  Y: No", the longest one. soundtest.s has some of the same length
THINGS		= 6			; items that are shown: the last ones that the player got

; What is kept of each saved game while the list is open
.struct INFO
	Used		.word		; 0 = empty
	Stage		.word		; of an empty one: not 0 = there was a game, and both copies of it are damaged
	Health		.word
	Most		.word		; most health
	Time		.word 2		; steps
	Level		.word		; of the weapon in use
	Weapons		.word ::HUD_WEAPONS_MAX + 1	; 0 ends the list
	Things		.word ::THINGS + 1
.endstruct

; files_state
READING		= 0			; one saved game in each frame
CHOOSING	= 2
ASKING		= 4			; "overwrite?"
SAVING		= 6
FAILED		= 8			; the cartridge does not keep data
LEAVING		= 10
ASKING_ERASE	= 12			; "erase?"
ERASING		= 14			; as soon as nothing is being written any more

; files_mode, and FOR_NOTHING (menu.inc). (files_text counts on the numbers)
FOR_LOADING	= 0
FOR_SAVING	= 1

.segment "BWREST1" : far
files_erased:	.res 2			; not 0: something was erased: the title may look different now
.segment "BWREST" : far
files_mode:	.res 2			; what the screen is for: FOR_...
files_at:	.res 2			; chosen one
files_own:	.res 2			; the saved game that the game in play came from or went to, bit 15 = none: a new game
files_words:	.res HEAD_LETTERS + 2		; a text that names a button

.segment "UIDP"
files_string:	.res 10			; a time, while it is written

SCREEN_VARS 0
SCREEN_VAR files_state, 2
SCREEN_VAR files_read, 2			; saved games that were looked at
SCREEN_VAR files_heading, 2			; number of the text above
SCREEN_VAR files_ready, 2			; pictures: 0 none, 1 colours, 2 the chosen game's icons, 3 its items as well
SCREEN_VAR files_place, 2			; next picture
SCREEN_VAR files_done, 2			; saved, for host_saved
SCREEN_VAR files_changed, 2			; the map must be drawn again
SCREEN_VAR files_box, 2			; the text box was open: 1 + flags
SCREEN_VAR files_info, SLOTS * .sizeof(INFO)
SCREEN_VAR files_none, 2			; an INFO that is empty: the line of the record
SCREEN_VAR files_record, 2			; not 0: that line is there
SCREEN_VAR files_bottom, 2			; the frame's last row
.export files_own : far, files_mode : far

.segment UI_CODE
.a16
.i16

; load_open, save_open, save_failed: the openers of the list: to load, to save, or only to say that this cartridge keeps no data. Over a room, or from
; the title screen (menu_alone is not 0). The saved games are read afterwards, one in each frame. Change u_a to u_f, u_ptr.
load_open:
	lda #FOR_LOADING
	bra open
save_failed:
	lda #FOR_NOTHING
	bra open
save_open:
	lda #FOR_SAVING
open:
	sta files_mode
	; The text box makes room; it was open when a script saves
	lda #0
	ldx box_on
	beq @box
	lda box_high
	ldx box_border
	bne :+
	ora #BOX_BARE
:
	inc
@box:
	sta files_box
	jsl box_close
	stz box_scroll
	lda #SCREEN_FILES
	jsr menu_open
	lda menu_alone
	bne @title
	lda #0				; all of the room's sprites are noted, and those behind the frame hidden: they are there again in the picture in which it closes
	sta cover_x1
	jsr freeze
	PUT 6, cover_x0
	PUT 250, cover_x1
	PUT 8, cover_y0
	PUT (ROW_BOTTOM + 1) * 8, cover_y1
	lda #FROZEN_HIDDEN
	jsr frozen_cover
	lda #2
	tax
	jsr borrow
	bra @rest
@title:	; nothing is in sprite memory that must stay
	PUT 6 * 32, block_tiles
	PUT 7 * 32, block_tiles + 2
	PUT 4, borrowed_palettes
	PUT 5, borrowed_palettes + 2
	lda #ROW_BOTTOM + 1		; the title's lines below the frame
	ldx #UI_MAP_ROWS
	jsr menu_clear
@rest:
	lda #0
	ldx #1
	jsr menu_clear
	lda #0
	sta files_state
	sta files_read
	sta files_ready
	sta files_place
	sta files_done
	sta files_heading
	sta files_none
	sta files_erased
	sta page_any
	inc
	sta files_changed
	jsr lines
	lda files_mode
	beq @last
	lda files_own			; to save: the game in play, when it has a place
	bpl :+
@last:
	lda set_last_slot
:
	sta files_at
	jsl fsave_finish
	rts

; lines: is the record in the list, and how large is the frame? Out: files_record, files_bottom. Changes A, X.
lines:
	lda #0
	sta files_record
	jsr erases
	ldx #ROW_BOTTOM
	bcc @done
	ldx #ROW_HINT
	lda set_best_time
	ora set_best_time + 2
	beq @done
	PUT 1, files_record
	ldx #ROW_HINT + HINT_STEP
@done:
	txa
	sta files_bottom
	rts

; erases: Out: carry set = this list can erase: the title's, to load. Changes A.
erases:
	lda files_mode
	bne :+
	lda menu_alone
	cmp #1
	rts
:
	clc
	rts

; ---------------------------------------------------------------- a step

; files_step: a step of the list, by files_state. Changes u_a to u_c, and everything that saving changes.
files_step:
	lda files_state
	tax
	jmp (@states,x)
@states:	.addr wait, choose, answer, wait, failed, wait, answer, wait
wait:	; reading, saving, erasing, leaving: files_draw goes on with those
	rts

; choose: the hand goes up and down (behind the last line comes the first), jump takes the chosen game, "back" leaves, SELECT asks whether to erase.
; Changes u_a to u_c.
choose:
	jsr erases
	bcc :+
	lda #FIELD_SAVING
	jsr saving_field
:
	lda menu_pressed
	bit #BUTTON_BACK
	beq :+
	jmp leave
:
	bit #BUTTON_JUMP
	bne @take
	bit #BUTTON_ERASE
	beq :+
	jmp ask_erase
:
	bit #PAD_UP
	beq @down
	lda files_at
	dec
	bpl @moved
	lda #SLOTS - 1
	clc
	adc files_record
	bra @moved
@down:
	bit #PAD_DOWN
	beq @done
	lda files_at
	cmp #SLOTS
	bcs @first			; the record is the last line
	inc
	cmp #SLOTS
	bcc @moved
	lda files_record
	beq @first
	lda #SLOTS
	bra @moved
@first:
	lda #0
@moved:
	sta files_at
	lda #SOUND_CURSOR
	tsb ui_sound
	lda files_ready
	beq :+
	PUT 1, files_ready
:
	PUT 0, files_place
	PUT 1, files_changed
@done:
	rts
@take:
	jsr info
	lda files_mode
	bne @save
	lda files_info + INFO::Used,x
	beq @done			; an empty one cannot be loaded
	lda #SOUND_START
	tsb ui_sound
	PUT 1, files_done
	bra leaving
@save:	; another game than the player's own would be lost: ask first
	lda files_info + INFO::Used,x
	beq save
	lda files_at
	cmp files_own
	beq save
	PUT ASKING, files_state
	lda #HEAD_SURE
	bra heading

; leave: away, and nothing was done. leaving: the same after a choice, files_done says which.
leave:
	PUT 0, files_done
leaving:
	PUT LEAVING, files_state
	PUT 1, files_changed
	jmp give_back_start

; answer: a question stands there: jump is yes, "back" is no and leads to the list again. Changes as write_game.
answer:
	lda menu_pressed
	bit #BUTTON_JUMP
	bne @yes
	bit #BUTTON_BACK
	beq :+
	PUT CHOOSING, files_state
	lda #0
	bra heading
:
	rts
@yes:
	lda files_state
	cmp #ASKING_ERASE
	bne save
	PUT ERASING, files_state
	rts
save:	; the game goes into the chosen place: after the "yes", or at once when nothing is lost there
	lda #SOUND_START
	tsb ui_sound
	jsr write_game
	PUT SAVING, files_state
	rts

; write_game: the game in play begins to go into place files_at; ui_end does the steps. The word "Saving" does not come for it: the player has asked for
; this, and the story says "Game saved.".
; Changes: u_a to u_c, SAVE_IMAGE, power_quiet = 1, and what settings_sure changes.
; without_word: what is being written now shows no word. Keeps X, Y.
write_game:
	jsl fsave_finish
	jsr settings_sure
	jsl host_gather
	lda files_at
	jsl fsave_start
without_word:
	lda #1
	sta power_quiet
	rts
; failed: "This cartridge keeps no data." stands until he presses a button.
failed:
	lda menu_pressed
	bit #BUTTONS_GO_ON
	bne leave
	rts

; heading: another text above the list. In: A = HEAD_..., or 0 for what the screen is for. Changes A, X.
heading:
	sta files_heading
	lda #FIELD_HEAD
	jmp page_touch

; ask_erase: SELECT on a file or the record: "Erase file?" or "Erase record?". In a list that cannot erase, and on an empty place, nothing happens.
; Changes A, X.
ask_erase:
	jsr erases
	bcc @done
	lda files_at
	cmp #SLOTS
	bcs :+
	jsr info
	lda files_info + INFO::Used,x
	ora files_info + INFO::Stage,x
	beq @done			; nothing there
:
	lda #SOUND_SELECT
	tsb ui_sound
	PUT ASKING_ERASE, files_state
	lda files_at
	cmp #SLOTS			; carry: the record
	lda #HEAD_ERASE
	bcc :+
	lda #HEAD_RECORD
:
	bra heading
@done:
	rts

; info: Out: X = offset of the chosen game in files_info; for the record's line one that is empty. info_of: the same for game A. Both change A. Keep Y.
info:
	lda files_at
info_of:
	asl
	tax
	lda f:@offsets,x
	tax
	rts
@offsets:
	.repeat SLOTS, i
	.word i * .sizeof(INFO)
	.endrepeat
	.word .loword(files_none - files_info)
.assert files_none > files_info && ^files_none = ^files_info, lderror, "info_of: X reaches it only in the same bank"

; ---------------------------------------------------------------- reading

; read: look at the next saved game and note in files_info what the list shows. Changes u_a, u_b, u_ptr, SAVE_IMAGE, files_read.
read:
	lda files_read
	jsr info_of
	phx
	lda files_read
	jsl fsave_load
	plx
	lda #0
	bcs :+
	sta files_info + INFO::Used,x
	jsr damaged
	sta files_info + INFO::Stage,x
	jmp @next
:
	; a whole game: what the list shows of it
	inc
	sta files_info + INFO::Used,x
	.macro NOTE from, to
	lda f:SAVE_IMAGE + from
	sta files_info + to,x
	.endmacro
	NOTE SAVE_STAGE, INFO::Stage
	NOTE SAVE_HEALTH, INFO::Health
	NOTE SAVE_MAX_HEALTH, INFO::Most
	NOTE SAVE_TIME, INFO::Time
	NOTE SAVE_TIME + 2, INFO::Time + 2
	phx
	; the level is that of the weapon in his hand
	lda f:SAVE_IMAGE + SAVE_WEAPON
	asl
	tax
	lda f:SAVE_IMAGE + SAVE_WEAPON_LEVEL,x
	plx
	sta files_info + INFO::Level,x
	; Weapons
	txa
	clc
	adc #INFO::Weapons
	sta <u_a			; where they go
	ldx #0
@weapon:
	lda f:SAVE_IMAGE + SAVE_WEAPON_TYPE,x
	jsr @store
	beq @weapons_done
	inx
	inx
	cpx #HUD_WEAPONS_MAX * 2
	bne @weapon
	lda #0
	jsr @store
@weapons_done:
	; Items: the last ones
	lda files_read
	jsr info_of
	txa
	clc
	adc #INFO::Things
	sta <u_a
	ldx #0
:
	lda f:SAVE_IMAGE + SAVE_INVENTORY,x
	beq :+
	inx
	inx
	cpx #32 * 2
	bne :-
:
	; the last ones that he has, as many as the list has places
	txa
	sec
	sbc #THINGS * 2
	bcs :+
	lda #0
:
	tax
	ldy #THINGS
@thing:
	lda f:SAVE_IMAGE + SAVE_INVENTORY,x
	jsr @store
	beq @next
	inx
	inx
	dey
	bne @thing
	lda #0
	jsr @store
@next:
	MORE files_read
	rts
@store:	; A into the list at u_a. Out: zero = A was 0
	phx
	ldx <u_a
	sta files_info,x
	inx
	inx
	stx <u_a
	plx
	cmp #0
	rts

; damaged: saved game files_read cannot be loaded. Was there one? A copy that was written to its end has its mark; erasing takes both away, and
; so does a power cut before the first save was complete. Out: A = 1 yes, 0 no. Keeps X, Y.
damaged:
	phx
	lda files_read
	asl
	tax
	lda f:@places,x
	tax
	lda f:SAVE_AREA + SAVE_MAGIC,x
	cmp #SAVE_MAGIC_VALUE
	beq @yes
	lda f:SAVE_AREA + SAVE_SIZE + SAVE_MAGIC,x
	cmp #SAVE_MAGIC_VALUE
	beq @yes
	lda #0
	bra :+
@yes:
	lda #1
:
	plx
	rts
@places:
	.repeat SLOTS, i
	.word SAVE_FIRST + i * 2 * SAVE_SIZE
	.endrepeat

; ---------------------------------------------------------------- drawing

; files_draw: first what the state asks for (a saved game is read, one is written to its end, the screen closes), then the picture: frame and hand when
; something has changed, texts, and when they are all there the pictures of the chosen game. Changes everything that loading and closing change.
files_draw:
	jsr @state
	lda menu_on
	cmp #SCREEN_FILES
	beq :+				; it has closed in this frame: the picture is the title's or the room's
	rts
:
	lda #0
	tax
	jsr menu_colours
	lda files_changed
	beq :+
	jsr draw_list
	PUT 0, files_changed
:
	jsr page_draw
	bcs @done
	lda files_state
	beq @done
	cmp #LEAVING
	beq @done
	jmp pictures
@done:
	rts

@state:
	lda files_state
	cmp #SAVING
	beq @saving
	cmp #LEAVING
	beq @leaving
	cmp #ERASING
	beq @erasing
	cmp #READING
	bne @kept
	lda save_state
	cmp #SAVE_PROOF			; a damaged copy of the last one was written again: it is read back in a frame of its own
	beq @kept
	lda files_read
	cmp #SLOTS
	beq :+
	jmp read
:
	jsr first_line
	jsr all_fields
	lda files_mode
	cmp #FOR_NOTHING
	beq @failed
	PUT CHOOSING, files_state
@kept:	; the borrowed cells are saved as soon as there is room
	rts
@erasing:
	lda save_state
	bne @kept			; the settings are being written
	jmp erase
@saving:	; ui_end does the steps
	lda save_state
	bne @kept
	lda save_result
	bne @failed
	PUT 1, files_done
	jsr saved
	jmp leaving
@failed:
	PUT FAILED, files_state
	lda #HEAD_FAILED
	jmp heading

@leaving:
	lda menu_alone
	beq @over
	lda files_done
	beq :+
	jmp title_load
:
	lda files_erased
	beq :+
	jmp erased_title
:
	jmp title_back
@over:
	jsr give_back
	bcs @kept
	jsr room_whole
	bcs @kept
	lda files_mode
	bne @saved
	lda files_done
	beq @back
	jsr close			; load it
	bcs @kept
	jmp enter_saved
@saved:
	jsr close
	bcs @kept
	lda files_done
	jsl host_saved
	rts
@back:
	jmp close

; saved: the game in play is in place files_at now: this is its own place from now on, and the one that was used last. Changes A, X, SAVE_IMAGE.
saved:
	lda files_at
	sta files_own
	sta set_last_slot
	cmp set_slot_kept
	beq :+				; the settings on the cartridge said so already: nothing to write. Otherwise save.s has changed one copy, and both are written now
	jsl settings_save
	jmp without_word		; they belong to the save
:
	rts

; ---------------------------------------------------------------- saving without the list
; The game in play has a place already: it is written there and nowhere else, and nobody is asked.
; The main program lets the world stand still for these frames (MODE_SAVES): menu_save_own begins, menu_save_write comes behind the picture of each of them,
; menu_save_done before the next one.

; menu_save_own: <SVP. Out: carry set = it is being written; clear = nothing happened, the list has to be asked: the game has no place yet (files_own),
; or the player holds SELECT beside his "Yes", because he wants another place. Ends in RTL. Changes u_a to u_c, files_at, SAVE_IMAGE.
.export menu_save_own : far
menu_save_own:
	lda <pad_held
	ora ask_choice			; ... or held it when he answered
	bit #BUTTON_OTHER
	bne @list
	lda files_own
	bmi @list
	sta files_at
	jsr write_game
	sec
	rtl
@list:
	clc
	rtl

; menu_save_write: ui_end has done one step of it in this frame. More of them, while there is time: the frame does nothing else, and the player waits.
; Ends in RTL. Changes A, X.
.export menu_save_write : far
menu_save_write:
	.ifndef CLOCK_STANDS		; there one in each frame
	lda save_state
	beq @done
	UNLESS_LATE CLOCK_SAVE, @done
	jsl power_saving
	bra menu_save_write
	.endif
@done:
	rtl

; menu_save_done: Out: A = 0: not yet, 1: written and read back, 2: this memory does not keep it, and the list opens to say so (menu_next). Ends in RTL.
; Changes X; with 1 also files_own, set_last_slot, SAVE_IMAGE.
.export menu_save_done : far
menu_save_done:
	lda save_state
	bne @writes
	lda save_result
	bne @failed
	jsr saved
	lda #1
	rtl
@writes:
	lda #0
	rtl
@failed:
	lda #SCREEN_FILES_FAILED
	sta menu_next
	lda #2
	rtl

; first_line: a new game has no place yet, so the hand starts on the first empty one when the screen saves. Without an empty one it
; stays where it is, and every game asks before it is written over. To load, the hand starts on the game that was used last, or the first one there is.
; Out: files_at. Changes u_b.
first_line:
	lda files_mode
	beq @load
	lda files_own
	bpl done
	lda #0				; Used of an empty one
	bra first_with
@load:
	jsr info
	lda files_info + INFO::Used,x
	bne done
	lda #1
; first_with: the hand goes to the first line with A in INFO::Used, if there is one.
first_with:
	sta <u_b
	lda #0
@slot:
	pha
	jsr info_of
	lda files_info + INFO::Used,x
	cmp <u_b
	beq found
	pla
	inc
	cmp #SLOTS
	bne @slot
done:
	rts
found:
	pla
	sta files_at
	rts

; all_fields: the list from the beginning: its texts, and in the next draw_list its frame. Changes A, X.
all_fields:
	ldx #.loword(fields)
	jsr erases
	bcc :+
	ldx #.loword(fields_hint)
	lda files_record
	beq :+
	ldx #.loword(fields_record)
:
	jsr page_start
	PUT 1, files_changed
	rts

; erase: the question was answered with yes, and nothing is being written: the file files_at goes, or the record. Then the list is drawn anew.
; Changes: u_a, u_b, u_ptr; with the record SAVE_IMAGE, for the settings are written.
erase:
	lda #SOUND_START
	tsb ui_sound
	PUT 1, files_erased
	PUT CHOOSING, files_state
	lda #0
	sta files_heading
	sta files_place
	lda files_at
	cmp #SLOTS
	bcs @record
	jsl fsave_erase
	jsr power_written
	jsr info
	lda #0
	sta files_info + INFO::Used,x
	sta files_info + INFO::Stage,x
	lda files_ready
	beq all_fields
	PUT 1, files_ready
	bra all_fields
@record:
	lda #0
	sta set_best_time
	sta set_best_time + 2
	sta files_at
	jsl settings_save
	lda files_bottom		; the frame becomes shorter
	pha
	jsr lines
	pla
	tax
	inx
	lda #ROW_RECORD
	jsr menu_clear
	jsr first_line
	jmp all_fields

; erased_title: back to the title, where "Load" may lead nowhere now, and another one may walk to another song.
; Changes u_b to u_d.
erased_title:
	lda #0
	jsr info_of
	lda files_info + INFO::Used,x
	ora files_info + .sizeof(INFO) + INFO::Used,x
	ora files_info + 2 * .sizeof(INFO) + INFO::Used,x
	.assert SLOTS = 3, error
	bne :+
	sta title_at			; "New"
:
	jmp title_other

; enter_saved: the chosen game is loaded and becomes the one in play and the one used last. Nothing is written for that: the settings on the cartridge
; learn it with the next save or changed option. A write that still runs, an option's, is finished by fsave_load. So SAVE_IMAGE holds the game when
; host_enter comes, and afterwards until the next save.
; In:      files_at = the game.
; Changes: u_a to u_c, u_ptr, and everything that the game sets when it enters a room (host_enter).
enter_saved:
	lda files_at
	sta files_own
	sta set_last_slot
	jsl fsave_load
	jsl cells_forget		; its room comes with all sprite cells
	jsl host_enter
	rts

; menu_load_used: <LDP. The game that was used last is loaded and entered, without a screen. Out: carry clear = there is none, nothing happened.
; It is the game's own place, files_own: game_saved (src/main/entries.s) lets nobody come here who has none. Changes as menu_load_seen.
.export menu_load_used : far
menu_load_used:
	lda set_last_slot
	jsl fsave_load
	bcs entered
	rtl
; menu_load_seen: the same, when fsave_look has just found the game of set_last_slot: it is not checked again. Out: carry set.
; START between the two opens the pause, and an option changed there saves the settings, whose block is then the one that was looked at: so all from the beginning.
; Changes u_a to u_c, u_ptr, and what entering the game changes (host_enter).
.export menu_load_seen : far
menu_load_seen:
	lda save_state
	bne menu_load_used
	lda save_size
	cmp #SAVE_SIZE
	bne menu_load_used
	jsl fsave_take
entered:
	jsl cells_forget		; its room comes with all sprite cells
	jsl host_enter
	sec
	rtl

; close: the room is there again, and the text box, empty as after <CLR. Out: carry set = not yet, again in the next frame. Changes u_a to u_g, u_ptr.
close:
	jsr menu_close
	bcs :+
	lda files_box
	beq :+
	dec
	jsl box_open
	jsr text_draw			; in this picture: its rows and its frame's colours are still the list's, and the words of the question stand in it
	clc
:
	rts

; draw_list: frame, hand and what the chosen game holds: level and life as numbers, and the holes for its icons and items, once these have been sent
; (files_ready).
; Changes u_a to u_f, u_ptr.
draw_list:
	lda files_bottom
	tax
	lda #1
	jsr menu_frame_rows
	jsr page_map			; its fields' map entries were under the frame
	lda files_at
	cmp #SLOTS
	beq @record
	sta <u_c
	asl
	adc <u_c
	adc #ROW_SLOT
	bra :+
@record:
	lda #ROW_RECORD
:
	ldx #COL_HAND
	jsr hand
	lda files_state
	bne :+
	jmp @done
:
	cmp #LEAVING
	bne :+
	jmp @done
:
	jsr info
	lda files_info + INFO::Used,x
	bne :+
	jmp @done
:
	stx <u_e
	; Level and health
	lda f:menu_level
	sta f:BWRAM + UI_MAP + ROW_ICONS * UI_MAP_ROW + COL_NUMBERS * 2
	lda f:menu_level + 2
	sta f:BWRAM + UI_MAP + ROW_ICONS * UI_MAP_ROW + COL_NUMBERS * 2 + 2
	lda files_info + INFO::Level,x
	ldx #UI_MAP + ROW_ICONS * UI_MAP_ROW + COL_NUMBERS * 2 + 6
	ldy #.loword(menu_digits)
	jsr menu_number
	lda #MENU_HEART
	sta f:BWRAM + UI_MAP + (ROW_ICONS + 1) * UI_MAP_ROW + COL_NUMBERS * 2
	lda #MENU_SLASH
	sta f:BWRAM + UI_MAP + (ROW_ICONS + 1) * UI_MAP_ROW + COL_NUMBERS * 2 + 8
	ldx <u_e
	lda files_info + INFO::Health,x
	ldx #UI_MAP + (ROW_ICONS + 1) * UI_MAP_ROW + COL_NUMBERS * 2 + 6
	ldy #.loword(menu_digits)
	jsr menu_number
	ldx <u_e
	lda files_info + INFO::Most,x
	ldx #UI_MAP + (ROW_ICONS + 1) * UI_MAP_ROW + COL_NUMBERS * 2 + 14
	ldy #.loword(menu_digits)
	jsr menu_number
	; Holes
	lda files_ready
	cmp #2
	bcc @done
	; the weapons: two by two cells without a point, through which the sprites show
	ldy #0
	ldx <u_e
@icon:
	lda files_info + INFO::Weapons,x
	beq @icons_done
	phx
	jsr icon_column
	tax
	lda #NOTHING
	sta f:BWRAM + UI_MAP + ROW_ICONS * UI_MAP_ROW,x
	sta f:BWRAM + UI_MAP + ROW_ICONS * UI_MAP_ROW + 2,x
	sta f:BWRAM + UI_MAP + (ROW_ICONS + 1) * UI_MAP_ROW,x
	sta f:BWRAM + UI_MAP + (ROW_ICONS + 1) * UI_MAP_ROW + 2,x
	plx
	inx
	inx
	iny
	bra @icon
@icons_done:
	lda files_ready
	cmp #3
	bcc @done
	; the items: four by two each
	ldx <u_e
	ldy #COL_PICTURES * 2
@thing:
	lda files_info + INFO::Things,x
	beq @done
	phx
	tyx
	lda #NOTHING
	.repeat 4, i
	sta f:BWRAM + UI_MAP + ROW_THINGS * UI_MAP_ROW + i * 2,x
	sta f:BWRAM + UI_MAP + (ROW_THINGS + 1) * UI_MAP_ROW + i * 2,x
	.endrepeat
	tya
	clc
	adc #8
	tay
	plx
	inx
	inx
	bra @thing
@done:
	rts
; icon_column: where a weapon's icon stands, three columns from one to the next. In: Y = its number. Out: A = 2 * column. Changes u_a. Keeps X, Y.
icon_column:
	sty <u_a
	tya
	asl
	adc <u_a
	adc #COL_PICTURES
	asl
	rts

; pictures: the chosen game's icons and items, as many as there is room for: files_ready says what is there, files_place which one is next. Over a room
; the borrowed cells are saved before. Changes u_a, u_b, u_e.
pictures:
	lda files_ready
	bne @some
	; over a room its cells and colours are saved first; behind the title nobody has them
	lda menu_alone
	bne @colours
	jsr borrow_send
	bcc @colours
	jmp @full
@colours:
	jsr item_colours
	bcc :+
	jmp @full
:
	PUT 1, files_ready
@some:
	cmp #3
	bcc :+
	jmp @full
:
	; the icons of the chosen game, then its items: files_place is the next one
	jsr info
	stx <u_e
	lda files_info + INFO::Used,x
	beq @full
	lda files_ready
	cmp #2
	beq @things
@icon:
	lda files_place
	asl
	adc <u_e
	tax
	lda files_info + INFO::Weapons,x
	beq @icons_done
	pha
	lda files_place
	tax
	pla
	jsr icon_send
	bcs @full
	MORE files_place
	bra @icon
@icons_done:
	; all icons are there: the list is drawn anew with the holes for them
	PUT 0, files_place
	PUT 2, files_ready
	PUT 1, files_changed
@things:
	lda files_place
	asl
	adc <u_e
	tax
	lda files_info + INFO::Things,x
	beq @things_done
	pha
	jsr thing_tile
	tax
	pla
	jsr item_send
	bcs @full
	MORE files_place
	bra @things
@things_done:
	PUT 3, files_ready
	PUT 1, files_changed
@full:
	rts

; thing_tile: Out: A = first tile of picture files_place: four of them lie side by side in each borrowed block. Changes X, u_a.
thing_tile:
	lda files_place
tile_of:	; the same for A
	asl
	sta <u_a			; cell
	lsr
	lsr
	lsr
	asl
	tax
	lda <u_a
	and #7
	asl
	clc
	adc block_tiles,x
	rts

; files_sprites: the icons and items in their holes, then the room's noted sprites. Changes u_a, u_b, u_e, u_f, spr_who.
files_sprites:
	; the room's alone while the list closes, or before the icons have come
	lda files_state
	cmp #LEAVING
	beq @room
	lda files_ready
	cmp #2
	bcc @room
	jsr info
	stx <u_e
	ldy #0
@icon:
	lda files_info + INFO::Weapons,x
	beq @icons_done
	phx
	phy
	jsr icon_column
	asl
	asl
	tax
	tya
	asl
	adc #CELL_ICONS | PAL_ICONS << 9 | 3 << 12
	ldy #ROW_ICONS * 8
	jsl fsprite16
	ply
	plx
	inx
	inx
	iny
	bra @icon
@icons_done:
	lda files_ready
	cmp #3
	bcc @room
	; the items' pictures lie in the borrowed blocks
	stz <u_f
	ldx <u_e
@thing:
	lda files_info + INFO::Things,x
	beq @room
	phx
	jsr item_attr
	sta <u_b
	lda <u_f
	jsr tile_of
	ora <u_b
	pha
	lda <u_f
	xba				; * 32
	lsr
	lsr
	lsr
	clc
	adc #COL_PICTURES * 8
	tax
	pha
	lda 3,s
	ldy #ROW_THINGS * 8
	jsl fsprite16
	pla
	clc
	adc #16
	tax
	pla
	inc
	inc
	ldy #ROW_THINGS * 8
	jsl fsprite16
	inc <u_f
	plx
	inx
	inx
	bra @thing
@room:
	jmp frozen_draw

; ---------------------------------------------------------------- texts

TEXT_HEAD	= 1			; numbers of the texts that change
TEXT_NAME	= 2			; + slot
TEXT_TIME	= 5
TEXT_RECORD	= 8
TEXT_SAVING	= 9
TEXT_HINT	= 10
FIELD_HEAD	= 0			; number of the field with the heading
FIELD_SAVING	= 1 + 2 * SLOTS		; ... and of the word "Saving", in the title's list
HEAD_SURE	= 2
HEAD_FAILED	= 4
HEAD_ERASE	= 6
HEAD_RECORD	= 8

; Texts that name buttons: those that the player has now.
; Each of them is put together in files_words, piece by piece: Y = how many letters are there.
; words_sure: a question and its two answers. In: X = the question. Out: X = address, A = bank. Changes Y.
words_sure:
	ldy #0
	jsr words_on
	ldx #.loword(text_blanks)
	phx
	lda #NAME_YES
	jsr is_long
	bcs :+
	lda #NAME_NO
	jsr is_long
	bcc @both_short
:
	lda 1,s				; there is room for one blank only
	inc
	sta 1,s
@both_short:
	plx
	jsr words_on
	lda #NAME_YES
	jsr words_button
	ldx #.loword(text_yes)
	jsr words_on
	lda #NAME_NO
	jsr words_button
	ldx #.loword(text_no)
	bra words_end
; words_hint: the line below the list: which button erases. Out: X = address, A = bank. Changes Y.
words_hint:
	ldy #0
	lda #NAME_MAP
	jsr words_button
	ldx #.loword(text_hint)
; words_end: the last piece of such a text. In: X = the piece in MENU_BANK, Y. Out: X = address of the whole, A = bank. Changes Y.
words_end:
	jsr words_on
	ldx #.loword(files_words)
	lda #^files_words
	rts
; is_long: Out: carry set = the name of the button of A = NAME_... has more than one letter. Changes A, X. Keeps Y.
is_long:
	jsr button_name
	lda f:MENU_LONG + 1,x
	and #$00FF
	cmp #1
	rts
; words_button: the name of a button behind the letters that are there. In: A = NAME_..., Y. Out: Y. Changes A, X.
words_button:
	jsr button_name
; words_on: the text at X in MENU_BANK behind the Y letters that are there. Out: Y = letters now. Changes A, X.
words_on:
	lda f:MENU_LONG,x
	and #$00FF
	phx
	tyx
	sta f:files_words,x		; with a 0 behind it
	plx
	inx
	iny
	cmp #0
	bne words_on
	dey
	rts

; files_text: a text of the list that changes, for field_draw (menu.s): the heading or question, a game's place and time, the record, "Saving", the
; hint.
; In: A = its number (TEXT_...) without TEXT_OWN. Out: X = address, A = bank. Changes Y, u_a, u_b, u_ptr, files_string, files_words.
files_text:
	cmp #TEXT_RECORD
	bcc @no_record
	bne :+
	jmp record_text
:
	cmp #TEXT_HINT
	bne :+
	jmp words_hint
:
	jmp saving_text
@no_record:
	cmp #TEXT_TIME
	bcc :+
	jmp @time
:
	cmp #TEXT_NAME
	bcs @name
	lda files_heading
	bne :+
	lda files_mode
	asl
	.assert FOR_NOTHING * 2 = HEAD_FAILED + 2 && FOR_SAVING * 2 = 2, error, "files_text: the headings"
	bra @heading_number
:
	inc
	inc
@heading_number:
	tax
	cpx #HEAD_SURE + 2
	beq @sure
	cpx #HEAD_ERASE + 2
@sure:					; carry set: a question
	lda f:@headings,x
	tax
	lda #MENU_BANK
	bcc @heading
	jmp words_sure
@heading:
	rts
@headings:	.addr text_load, text_save, text_sure, text_failed, text_erase, text_erase_record
@name:
	sbc #TEXT_NAME
	jsr info_of
	lda files_info + INFO::Used,x
	bne @game
	lda files_info + INFO::Stage,x
	beq @empty
	jsr power_copy
	bne :+
	ldx #.loword(text_damaged)
	lda #MENU_BANK
	rts
:
	ldx #.loword(text_damaged_card)	; no battery there
	lda #MENU_BANK
	rts
@empty:
	ldx #.loword(text_empty)
	lda #MENU_BANK
	rts
@game:
	lda files_info + INFO::Stage,x
	phx
	jsl host_stage_name
	ply
	rts
@time:	; hours and minutes
	sbc #TEXT_TIME
	jsr info_of
	lda files_info + INFO::Used,x
	bne :+
	ldx #.loword(text_nothing)
	lda #MENU_BANK
	rts
:
	jmp time_text
.segment MENU_DATA
	.define TEXT(name, words) name: .byte words, 0
	TEXT text_load, "Load which file?"
	TEXT text_save, "Save to which file?"
	TEXT text_sure, "Overwrite file?"		; behind this one, text_erase and text_erase_record stand the two buttons: words_sure
	TEXT text_failed, "This cartridge keeps no data."
	TEXT text_erase, "Erase file?"
	TEXT text_erase_record, "Erase record?"
	TEXT text_record, "Counter's Record"
	TEXT text_hint, ": Erase"		; behind the name of the button
	TEXT text_yes, ": Yes  "
	TEXT text_no, ": No"
	TEXT text_blanks, "  "
	TEXT text_empty, "Empty"
	TEXT text_damaged, "Damaged. Battery low?"
	TEXT text_damaged_card, "Damaged"
text_nothing:	.byte 0
record_most:	.byte "100:00.0", 0
.macro GAMES
	PAGE
	PAGE_FIELD TEXT_OWN + TEXT_HEAD, COLS_HEAD, 4, ROW_HEAD, 4
	.repeat SLOTS, i
	PAGE_FIELD TEXT_OWN + TEXT_NAME + i, 17, COL_NAME, ROW_SLOT + ROW_STEP * i, 0
	PAGE_FIELD TEXT_OWN + TEXT_TIME + i, 4, COL_TIME, ROW_SLOT + ROW_STEP * i, 0
	.endrepeat
.endmacro
fields:
	GAMES
	PAGE_END
fields_hint:	; the title's: which button erases
	GAMES
	PAGE_FIELD TEXT_OWN + TEXT_SAVING, SAVING_COLS, COL_SAVING, ROW_HINT - HINT_STEP, 3
	PAGE_FIELD TEXT_OWN + TEXT_HINT, 10, COL_NAME, ROW_HINT - HINT_STEP, 0
	PAGE_END
fields_record:	; ... and with the counter's record
	GAMES
	PAGE_FIELD TEXT_OWN + TEXT_SAVING, SAVING_COLS, COL_SAVING, ROW_HINT, 3
	PAGE_FIELD text_record, 12, COL_NAME, ROW_RECORD, 0
	PAGE_FIELD TEXT_OWN + TEXT_RECORD, 7, COL_TIME - 3, ROW_RECORD, 6	; its last digit stands below the others'
	PAGE_FIELD TEXT_OWN + TEXT_HINT, 10, COL_NAME, ROW_HINT, 0
	PAGE_END
.segment UI_CODE

; time_text: steps as hours, colon, minutes, right-justified in five places. In: X = game in files_info. Out: X = address, A = bank. Changes Y, u_a,
; u_b, u_ptr, files_string.
STEPS_HOUR	= 50 * 3600
STEPS_MINUTE	= 50 * 60
time_text:
	lda files_info + INFO::Time,x
	sta <u_a
	lda files_info + INFO::Time + 2,x
	sta <u_b
	ldy #0
@hour:
	lda <u_a
	sec
	sbc #.loword(STEPS_HOUR)
	tax
	lda <u_b
	sbc #^STEPS_HOUR
	bcc @minutes
	sta <u_b
	stx <u_a
	iny
	cpy #99
	bne @hour
	stz <u_a			; more than 99 hours: 99:00
	stz <u_b
@minutes:
	tya
	jsr two_digits
	cpy #10
	bcs :+
	eor #'0' ^ ' '			; no zero in front
:
	sta files_string
	lda #':'
	sta files_string + 2
	ldy #0
@minute:
	lda <u_a
	sec
	sbc #STEPS_MINUTE
	tax
	lda <u_b
	sbc #0
	bcc :+
	sta <u_b
	stx <u_a
	iny
	bra @minute
:
	tya
	jsr two_digits
	sta files_string + 3
	lda #0
	sta files_string + 5
	ldx #.loword(files_string)
	lda #^files_string
	rts

; record_text: the counter's record as minutes, colon, seconds, point, tenth, right-justified in eight places. Out, Changes: as time_text.
STEPS_SECOND	= 50
STEPS_TENTH	= 5
record_text:
	lda set_best_time
	sta <u_a
	lda set_best_time + 2
	sta <u_b
	ldy #0
@minute:
	lda <u_a
	sec
	sbc #STEPS_MINUTE
	tax
	lda <u_b
	sbc #0
	bcc @minutes
	sta <u_b
	stx <u_a
	iny
	cpy #100
	bne @minute
	ldx #.loword(record_most)	; here the counter stops, and <STC writes it
	lda #^record_most
	rts
@minutes:
	tya
	jsr two_digits
	cpy #10
	bcs :+
	eor #'0' ^ ' '
:
	sta files_string + 1
	xba				; the first place stays empty
	and #$FF00
	ora #' '
	sta files_string
	lda #':'
	sta files_string + 3
	; seconds by counting, then the tenths
	ldy #0
	lda <u_a
:
	cmp #STEPS_SECOND
	bcc :+
	sbc #STEPS_SECOND
	iny
	bra :-
:
	ldx #'0'
:
	cmp #STEPS_TENTH
	bcc :+
	sbc #STEPS_TENTH
	inx
	bra :-
:
	phx
	tya
	jsr two_digits
	sta files_string + 4
	lda #'.'
	sta files_string + 6
	pla
	sta files_string + 7
	ldx #.loword(files_string)
	lda #^files_string
	rts

; two_digits: In: A = a number, 0 to 99. Out: A = its two digits as letters, the first in the low byte. Changes X, u_ptr. Keeps Y.
two_digits:
	ldx #'0'
:
	cmp #10
	bcc :+
	sbc #10
	inx
	bra :-
:
	xba
	ora #'0' << 8
	stx <u_ptr
	ora <u_ptr
	rts
