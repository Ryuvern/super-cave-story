; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Which button does what: the layouts, the player's own one, and the lines of the options' page "Controls" (options.s) that show and change them.
; The game asks for meanings (src/platform/buttons.inc); here they get their buttons, and the platform does the rest (pads.inc).
; The rule for all routines (registers, D, DB, "Changes") stands at the head of menu.inc.
.include "menu.inc"
.import set_layout : far, set_jobs : far
.import options_at : far, options_dirty : far
.import fgrey_rows : far
.import JOB_LINE : abs, RESET_LINE : abs, FIELD_HELP : abs, FIELD_VALUES : abs, ROW_JOBS : abs
.export layout_sure, layout_tell, button_name
.export controls_start, layout_before, layout_turned, controls_step, controls_asked, controls_grey, controls_text
.export controls_ask

; The jobs, in the order of set_jobs and of the page's lines
JOB_JUMP	= 0
JOB_FIRE	= 1
JOB_ITEMS	= 2
JOB_MAP		= 3
JOB_PREVIOUS	= 4
JOB_NEXT	= 5
JOBS		= 6
.assert JOB_MAP = NAME_MAP && JOB_JUMP = NAME_YES && JOBS = NAME_NO, error, "menu.inc has other numbers"

; The buttons: numbers of set_jobs. START is the pause and nothing else
BY_A		= 1
BY_B		= 2
BY_X		= 3
BY_Y		= 4
BY_L		= 5
BY_R		= 6
BY_SELECT	= 7
ALL_BUTTONS	= 1 + 2 + 3 + 4 + 5 + 6 + 7

; set_layout: 0 to 2 are the rows of `layouts`
CUSTOM		= 3			; the buttons of set_jobs

SCREEN_VARS CONTROLS_AT
SCREEN_VAR controls_ask, 2		; not 0: the hand's line waits for its button
SCREEN_VAR controls_used, 2		; the layout that was in use when the hand came to the line "Layout"
SCREEN_VAR controls_new, 2		; not 0: the player's own layout was made since then, and nothing of it is changed or saved
.assert screen_var - SCREEN_MEMORY <= OPTIONS_BYTES, error, "the pause does not keep so many"

.segment UI_CODE
.a16
.i16

; ---------------------------------------------------------------- the layout in use

; button_of: which button has this job in the layout in use? In: A = job, or JOBS: "back". Out: A = its button, BY_.... Changes X. Keeps Y.
button_of:
	cmp #JOBS
	bne :+
	lda set_layout
	beq @back			; layout 1 alone has a button for "back" and nothing else
	lda #JOB_FIRE			; as in the original
:
	asl
	pha
	lda set_layout
	cmp #CUSTOM
	beq @own
	asl				; * 12
	adc set_layout
	asl
	asl
	adc 1,s
	plx
	tax
	lda f:layouts,x
	rts
@own:
	plx
	lda set_jobs,x
	rts
@back:
	lda #BY_B
	rts

; button_name: what a text calls the button of a job. In: A = job, or JOBS: "back". Out: X = address of its button's name in MENU_BANK. Keeps Y.
button_name:
	jsr button_of
	asl
	tax
	lda f:names - 2,x
	tax
	rts

; layout_tell: the platform learns what each button means (pad_words): a button without a job is free, and START is always the pause.
; In:      A as for fpad_layout: PAD_CHOSEN buttons mean nothing until they are let go, 0 = a held one goes on with its new meaning.
layout_tell:
	pha
	ldx #14
	lda #BUTTON_FREE
:
	sta pad_words,x
	dex
	dex
	bpl :-
	lda #BUTTON_PAUSE
	sta pad_words + 8
	ldy #JOBS
@job:
	tya
	jsr button_of
	asl
	tax
	lda f:places - 2,x
	pha
	tya
	asl
	tax
	lda f:meanings,x
	plx
	cpy #JOBS			; "back" comes first: the button may have another job, too
	beq :+
	ora pad_words,x
	and #.loword(~BUTTON_FREE)
:
	sta pad_words,x
	dey
	bpl @job
	pla
	jsl fpad_layout
	rts

; layout_sure: the settings were read. A layout of the player's own in which a job has no button, or a button two jobs, is none: then it is layout 1.
; Changes u_a, set_layout, set_jobs.
layout_sure:
	stz <u_a			; a bit for each button that has a job already
	ldx #(JOBS - 1) * 2
@job:
	lda set_jobs,x
	beq @none
	cmp #BY_SELECT + 1
	bcs @none
	tay
	lda #1
:
	asl
	dey
	bne :-
	; no two jobs may have the same button
	bit <u_a
	bne @none
	tsb <u_a
	dex
	dex
	bpl @job
	rts
@none:
	jsr jobs_none
	lda set_layout
	cmp #CUSTOM
	bne :+
	lda #0
	sta set_layout
:
	rts

; jobs_none: the player has no layout of his own (any more). Changes A, X.
jobs_none:
	ldx #(JOBS - 1) * 2
	lda #0
:
	sta set_jobs,x
	dex
	dex
	bpl :-
	rts

; jobs_of: the player's own layout begins as a copy of another one. In: A = that one, 0 to 2. Changes u_a.
jobs_of:
	sta <u_a			; * 12
	asl
	adc <u_a
	asl
	asl
	adc #(JOBS - 1) * 2
	tay
	ldx #(JOBS - 1) * 2
@copy_job:
	phx
	tyx
	lda f:layouts,x
	plx
	sta set_jobs,x
	dey
	dey
	dex
	dex
	bpl @copy_job
	rts

; ---------------------------------------------------------------- the line "Layout"

; controls_start: the options open: no line waits for a button, and no layout is new. Keeps X, Y.
controls_start:
	lda #0
	sta controls_ask
	sta controls_new
	rts

; layout_before: the line is about to change. Which layout was in use, before he went through the others? Keeps X, u_a, u_b.
layout_before:
	lda options_dirty
	bne :+
	sta controls_new
	lda set_layout
	sta controls_used
:
	rts

; layout_turned: the line has another layout now. The player's own one is made when he comes to it for the first time, and forgotten again when he only
; passed by.
; Changes: u_a, controls_new, set_jobs, options_dirty.
layout_turned:
	lda set_layout
	cmp #CUSTOM
	bne @preset
	lda set_jobs
	bne changed
	lda controls_used		; the first time: the layout that he has played with
	jsr jobs_of
	PUT 1, controls_new
	bra changed
@preset:
	lda controls_new		; he has only passed by
	beq changed
	jsr jobs_none
	PUT 0, controls_new
; changed: another button for at least one job: the platform is told, and the page draws its texts again. The buttons count at once, but none that is
; held now.
changed:
	lda #PAD_A | PAD_B | PAD_X | PAD_Y | PAD_L | PAD_R | PAD_SELECT
	jsr layout_tell
	PUT 1, options_dirty
; all_again: every text of the page that can change.
all_again:
	ldy #JOBS
:
	tya
	clc
	adc #.loword(FIELD_VALUES)
	jsr page_touch
	dey
	bpl :-
	lda #.loword(FIELD_HELP)
	jmp page_touch

; ---------------------------------------------------------------- the other lines, in the player's own layout

; controls_step: a step in which the hand stands on one of them: jump makes the line wait for its button, or the last line gives all of them layout 1's
; again.
; Changes: u_a, ui_sound, controls_ask, or for the last line set_jobs, controls_new, options_dirty.
controls_step:
	lda menu_pressed
	bit #BUTTON_JUMP
	bne :+
	rts
:
	lda #SOUND_SELECT
	tsb ui_sound
	lda options_at
	cmp #.loword(RESET_LINE)
	beq @reset
	PUT 1, controls_ask
	bra all_again
@reset:
	lda #0
	jsr jobs_of
	PUT 0, controls_new
	bra changed

; controls_asked: a step in which the line waits for its button. The next one that he presses has the job. If it had another job, the two change places: so every job
; has a button, and no button has two. START and the cross leave it as it is. From the title START is never new, because no pause can open there (src/main/modes.s, @not_now): it is
; seen by being held.
; Changes: u_a, set_jobs, controls_ask, controls_new, options_dirty.
controls_asked:
	lda <pad_held
	and #BUTTON_PAUSE
	ora menu_pressed
	bit #BUTTON_PAUSE | PAD_UP | PAD_DOWN | PAD_LEFT | PAD_RIGHT
	bne @ends
	ldx #JOBS * 2
:
	lda f:asked,x
	and menu_pressed
	bne @found
	dex
	dex
	bpl :-
	rts
@found:	; X = the job that this button has, * 2; behind the last one: none
	lda options_at
	sec
	sbc #.loword(JOB_LINE)
	asl
	sta <u_a
	cpx <u_a
	beq @ends			; its own
	cpx #JOBS * 2
	bne @both
	lda #ALL_BUTTONS		; the button that no job has
	ldx #(JOBS - 1) * 2
:
	sec
	sbc set_jobs,x
	dex
	dex
	bpl :-
	ldx <u_a
	sta set_jobs,x
	bra @done
@both:	; the line gets that button, and the other job the one that the line had
	phx
	lda set_jobs,x
	ldx <u_a
	pha
	lda set_jobs,x
	sta <u_a
	pla
	sta set_jobs,x
	plx
	lda <u_a
	sta set_jobs,x
@done:
	lda #SOUND_SELECT
	tsb ui_sound
	lda #0
	sta controls_ask
	sta controls_new
	jmp changed
@ends:
	lda #SOUND_CURSOR
	tsb ui_sound
	PUT 0, controls_ask
	jmp all_again

; controls_grey: behind the page's texts: lines that only show what the layout does are grey, those of the player's own layout white. Changes u_a.
controls_grey:
	lda #.loword(ROW_JOBS)
@row:
	pha
	ldx #0
	lda set_layout
	cmp #CUSTOM
	beq :+
	inx
:
	lda 1,s
	jsl fgrey_rows
	pla
	inc
	inc
	cmp #.loword(ROW_JOBS) + (JOBS + 1) * 2
	bne @row
	rts

; controls_text: what stands beside a job on the page: its button's name, or "Button?" while the line waits. In: A = job. Out: X = address, A = bank.
; Changes Y.
controls_text:
	tay
	lda controls_ask
	beq @name
	tya
	clc
	adc #.loword(JOB_LINE)
	cmp options_at
	bne @name
	ldx #.loword(t_ask)
	bra @bank
@name:
	tya
	jsr button_name
@bank:
	lda #MENU_BANK
	rts

; ---------------------------------------------------------------- tables
.segment MENU_DATA
layouts:	;	jump	shoot	items	map	  before  after
	.word	BY_A,	BY_X,	BY_Y,	BY_SELECT, BY_L, BY_R	; B is "back" and nothing else
	.word	BY_B,	BY_Y,	BY_X,	BY_SELECT, BY_L, BY_R	; "back" is the button that shoots, here and in the others
	.word	BY_A,	BY_B,	BY_Y,	BY_SELECT, BY_L, BY_R
.assert * - layouts = CUSTOM * JOBS * 2, error, "a button for each job"
meanings:	.word BUTTON_JUMP, BUTTON_FIRE, BUTTON_ITEMS, BUTTON_MAP, BUTTON_PREVIOUS, BUTTON_NEXT, BUTTON_BACK
asked:		.word BUTTON_JUMP, BUTTON_FIRE, BUTTON_ITEMS, BUTTON_MAP, BUTTON_PREVIOUS, BUTTON_NEXT, BUTTON_FREE
places:		.word 6, 14, 4, 12, 2, 0, 10	; of the buttons in pad_words
names:		.addr n_a, n_b, n_x, n_y, n_l, n_r, n_select
n_a:		.byte "A", 0
n_b:		.byte "B", 0
n_x:		.byte "X", 0
n_y:		.byte "Y", 0
n_l:		.byte "L", 0
n_r:		.byte "R", 0
n_select:	.byte "SELECT", 0
t_ask:		.byte "Button?", 0
