; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The settings of the cartridge: what the options screen changes. They belong to no saved game.
; And the clock of the word "Saving", which is seen whenever something is written of which no text tells.
; The rule for all routines (registers, D, DB, "Changes") stands at the head of menu.inc.
; Those that are exported `far` end in RTL.
.include "menu.inc"
.export set_block : far
.export settings_load : far, settings_save : far, settings_soundtrack
.export power_saving : far, power_left : far, power_wait : far, power_early : far, power_copy, power_written, power_told, power_quiet : far
.export power_word : far, power_read : far
.export set_slot_kept : far
.import layout_sure, layout_tell
.import files_own : far, files_mode : far
.import fxpak_key
.import screen_wanted

FIRST		= SETTINGS_LAST_SLOT		; the block's part that is ours ...
WORDS		= (set_end - set_block) / 2	; ... in the same order as the variables

.segment "BWREST" : far
set_block:	; a copy of the block from FIRST on
set_last_slot:	.res 2
set_soundtrack:	.res 2
set_water:	.res 2
set_language:	.res 2			; always 0: one language. The main program gives it to the scripts
set_layout:	.res 2			; 0 to 2: the layouts 1 to 3, 3 = the player's own (controls.s)
set_jobs:	.res 6 * 2		; ... whose buttons are these: a number for each job, 1 to 7; all 0 = he has never had one
set_jars:	.res 2			; 0 = one jar at a time, 1 = several
set_best_time:	.res 4
		.res 2			; free: nobody reads it
set_soft_flashes: .res 2
set_text_speed:	.res 2
set_numbers_off: .res 2
set_gradients:	.res 2
set_glow:	.res 2
set_title_plain: .res 2
set_super:	.res 2			; 0 = White, as without settings
set_super_gradient: .res 2
set_super_shadow: .res 2
set_super_outline: .res 2
set_edge_off:	.res 2			; 0 = with the edge
set_narrow:	.res 2			; 0 = the wide letters
set_credits_song: .res 2		; 0 = the reprise, 1 = the original's song
set_end:
.segment "BWREST1" : far		; not beside the settings: that area is full, and no frame asks for more than power_early
set_slot_kept:	.res 2			; set_last_slot as the cartridge has it, $FFFF: it has no settings. Loading changes the variable alone
power_left:	.res 2			; frames for which the word "Saving" still stands, 0 = none
power_wait:	.res 2			; the cartridge: frames for which that time still stands still while nothing shows the word
power_early:	.res 2			; frames in which the device does not know the key yet, 0 = it does, or the ROM has no key
power_word:	.res 2			; which word: WORD_..., the order of convert/saving.py times 2
power_read:	.res 2			; frames for which "Repairing Save" or "Repair Failed" has still to be seen, whatever power_left says
power_quiet:	.res 2			; not 0: what is written now is a game that the player saves: without the word (files.s)
.assert SETTINGS_SOUNDTRACK = FIRST + 2 && SETTINGS_COLOUR_EFFECTS = FIRST + set_water - set_block && SETTINGS_LANGUAGE = FIRST + 6, error, "the block's order"
.assert SETTINGS_BUTTONS = FIRST + set_layout - set_block && SETTINGS_BEST_TIME = FIRST + 24, error, "the block's order"
.assert FIRST + set_credits_song - set_block = $40, error, "the block's order"

.segment UI_CODE
.a16
.i16

; settings_load: once after power-on, before the first song is asked for. Without settings, or with damaged ones: the defaults. The game is told at
; once: soundtrack, buttons and everything that host_settings hands on.
; Changes: u_a, u_b, u_ptr, SAVE_IMAGE, all of set_..., set_slot_kept, files_own, power_early.
settings_load:
	lda #KIND_SETTINGS
	jsl fsave_load
	ldx #0
	bcs @read
@default:
	txy
	lda f:defaults,x
	sta set_block,x
	inx
	inx
	cpx #WORDS * 2
	bne @default
	lda #$FFFF			; the cartridge has none: settings_sure
	bra @kept
@read:
	lda f:SAVE_IMAGE + FIRST,x
	cmp f:most,x			; a value that the game never writes: the default
	bcc :+
	beq :+
	lda f:defaults,x
:
	sta set_block,x
	inx
	inx
	cpx #WORDS * 2
	bne @read
	lda set_last_slot
@kept:
	sta set_slot_kept
	lda set_last_slot
	sta files_own			; until the title says otherwise, the game in play is the one that was used last
	jsr layout_sure
	lda #0				; a button that is held at power-on stays held
	jsr layout_tell
	jsl settings_tell
	jsr power_copy
	beq :+
	lda #POWER_EARLY
:
	sta power_early
	rtl

; settings_tell: the game takes them over: the soundtrack, and what host_settings hands on.
settings_tell:
	jsr settings_soundtrack
	jsl host_soundtrack
	jml host_settings

; settings_soundtrack: which soundtrack plays? Out: A = the chosen one, or 0, the original's, when the ROM does not have that. Changes X. Keeps Y.
settings_soundtrack:
	lda set_soundtrack
	tax
	lda host_sets
:
	dex
	bmi :+
	lsr
	bra :-
:
	lsr
	lda set_soundtrack
	bcs :+
	lda #0
:
	rts

; settings_sure: before a game is saved: the cartridge has settings, for save.s changes the game that was used last in them, in the same moment in which
; the game is there (step_first). A cartridge that never had any gets them here, at once: written to the end in this frame. Changes A, X, SAVE_IMAGE.
.export settings_sure
settings_sure:
	lda set_slot_kept
	bpl :+
	jsl settings_save
	jsl fsave_finish
:
	rts

; settings_save: begin to write them; ui_end does the rest in the next frames. What is still being written goes to its end first (fsave_finish).
; The block's work space is SAVE_IMAGE. The word "Saving" shows with it. Changes: A, X, SAVE_IMAGE, set_slot_kept, power_quiet = 0.
settings_save:
	jsl fsave_finish
	lda #0
	sta power_quiet
	lda set_last_slot
	sta set_slot_kept
	ldx #SETTINGS_SIZE - 2
	lda #0
:
	sta f:SAVE_IMAGE,x
	dex
	dex
	bpl :-
	ldx #0				; an empty block, and in it our part
:
	lda set_block,x
	sta f:SAVE_IMAGE + FIRST,x
	inx
	inx
	cpx #WORDS * 2
	bne :-
	lda #KIND_SETTINGS
	jsl fsave_start
	rtl

; ---------------------------------------------------------------- the word "Saving"
; Whenever something is written into the memory of the saved games of which no text on the screen tells (an erased game, a changed setting, a record), the word "Saving" stands in the lower right corner: saving.s shows it wherever the player is, power_left says for how long. Nothing waits for it: the game goes on at once.
; A game that the player saves is written without it, for the story says "Game saved." (power_quiet). A time that runs already goes on as if nobody had saved.
; On a cartridge the memory keeps a byte in the moment it is written, so the word is only there to be read: a little less than a second (POWER_CART),
; counted from the last byte.
; The FXPak Pro writes its card about two seconds after the last byte, and whoever switches off before loses all three games. A
; ROM with the FXPak key, as src/join/finish.sh makes it, may be in this device, and with the key the word stands three seconds from the last byte (POWER_FRAMES): the device
; was done after 2.4 at the latest in everything that was measured. After a start the device writes at two times only, the last one 37 seconds later,
; whatever is saved: so what is written in the first 40 seconds (POWER_EARLY) keeps the word to their end.
; The program cannot tell a start from a press of reset, behind which the three seconds would do: the word stands longer than it has to then.
; When a saved game was loaded or listed of which one of the two copies was damaged, save.s has written that copy again and read it back (save_mended). Then "Repairing Save"
; stands there in place of "Saving", or "Repair Failed" when it still is not right. The player is to know of it, so these two have a time of their own beside that of the
; device (power_read): only frames count in which the word can be seen and no fade lies over the room, however long that takes.
POWER_CART	= 58			; 0.97 s. (Two turns of a save point's disk: 48 steps of 1/50 s)
POWER_FRAMES	= 3 * 60
POWER_EARLY	= 40 * 60
POWER_WAIT	= 2 * 60		; the cartridge: for so long the line's time stands still while nothing shows it (a list over a room, a fade)
POWER_REPAIRED	= 150			; "Repairing Save": 2.5 s
POWER_FAILED	= 210			; "Repair Failed": 3.5 s
WORD_FAILED	= MENDED_FAILED		; power_word: 0 = "Saving", MENDED_WHOLE = "Repairing Save"
.assert MENDED_WHOLE = 2 && MENDED_FAILED = 4, error, "the words' numbers"

; power_copy: does the ROM have the FXPak key? Out: zero flag set = no. Changes A.
power_copy:
	lda f:fxpak_key
	ora f:fxpak_key + 2
	rts

; power_saving: for ui.s: a step of saving. The word's time begins again with each of them, so it counts from the last byte; but not with a game that the player saves.
; Changes: A, X, power_left, power_wait, power_word.
power_saving:
	lda save_state
	cmp #SAVE_PROOF
	beq @proof			; a repaired copy is only read
	jsl fsave_step
	lda power_quiet
	bne :+
	jsr power_written
:
	rtl
@proof:
	lda menu_on
	bne :+
	lda screen_wanted
	and #$0080			; no picture: a room is loaded, and its frames are the fullest of all. The copy can wait
	bne @waits
:
	jsl fsave_step
@waits:
	rtl

; power_written: something was written into the memory of the saved games. A time that runs is never made shorter. Changes A. Keeps X, Y.
; "Repairing Save" and "Repair Failed" keep the corner until their own time is over.
power_written:
	lda power_read
	bne :+
	sta power_word
:
	jsr power_copy
	bne @device
	lda #POWER_WAIT
	sta power_wait
	lda #POWER_CART
	bra @time
@device:
	lda power_early
	cmp #POWER_FRAMES
	bcs @time
	lda #POWER_FRAMES
@time:
	cmp power_left
	bcc @runs
	pha
	pla
	sta power_left
@runs:
	rts

; power_told: for saving.s: a repaired copy of a saved game was read back: "Repairing Save" or "Repair Failed" shows in the corner, unless a word of
; more weight stands there. In: A = save_mended, not 0. Changes A, X, save_mended = 0, power_word, power_read, power_left, power_wait.
power_told:
	tax
	lda #0
	sta save_mended
	lda menu_on
	cmp #SCREEN_FILES
	bne :+
	lda files_mode
	cmp #FOR_NOTHING		; the list that says "This cartridge keeps no data." is enough
	beq @told
:
	lda power_read
	beq :+				; what stands there has had its time (on the device it stands longer)
	txa
	cmp power_word
	bcc @told			; "Repair Failed" stands there, of another game: it stays
:
	txa
	sta power_word
	cmp #WORD_FAILED
	lda #POWER_REPAIRED
	bcc :+
	lda #POWER_FAILED
:
	sta power_read
	jmp power_written
@told:
	rts

; menu_counter_save: the time on the counter becomes the record when it is shorter (<STC). The title shows the record. In: hud_minutes and those
; behind it. A counter that has not run is no record. Changes: A, X, u_a, u_b, the arithmetic unit; with a record SAVE_IMAGE.
MCNT		= $2250				; SA-1 arithmetic unit, as in status.s
MA		= $2251
MB		= $2253
MR		= $2306
STEPS_PER_MINUTE = 50 * 60
.export menu_counter_save : far
menu_counter_save:
	stz MCNT
	lda hud_minutes
	sta MA
	lda #STEPS_PER_MINUTE
	sta MB
	lda hud_seconds
	asl
	sta <u_a
	asl
	asl				; carry is clear in all of this: less than one minute
	adc <u_a
	adc hud_tenths
	sta <u_a			; tenths of a second
	asl
	asl
	adc <u_a
	adc hud_clock_part
	adc MR
	sta <u_a
	lda MR + 2
	adc #0
	sta <u_b
	ora <u_a
	beq @done			; the counter has not run
	lda set_best_time
	ora set_best_time + 2
	beq @save			; no record yet
	lda <u_a
	cmp set_best_time
	lda <u_b
	sbc set_best_time + 2
	bcs @done			; not shorter than the record: nothing to write
@save:
	lda <u_a
	sta set_best_time
	lda <u_b
	sta set_best_time + 2
	jsl settings_save
@done:
	rtl

; In the order of the variables from set_block on: the first value of each, and the highest that it can have
defaults:	.word 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 1, 1, 0, SUPER_WHITE, 0, 0, 0, 0, 0, 0
most:		.word SAVE_SLOTS - 1, 2, 1, 0, 3, $FFFF, $FFFF, $FFFF, $FFFF, $FFFF, $FFFF, 1, $FFFF, $FFFF, 1, 1, 2, 1, 1, 1, 1, SUPER_OFF, 1, 1, 1, 1, 1, 1
.assert most - defaults = WORDS * 2 && * - most = WORDS * 2, error, "a word for each variable"
