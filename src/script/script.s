; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The script interpreter: start, step, and all commands that change nothing but the text box, the flow and the flags of the game.
; The order and the timing are those of the original's script routine (0x422510).
;
; A step is one of the original's 50 per second. The commands run in turns: a turn is one letter, or all commands up to the next
; that ends the turn (MSG, NOD, WAI, FAO, ...). box_turn is the clock for it.
; script.inc has the names for others. The rule for all routines of src/script stands there too:
; SA-1, A16, X16, D = $3000, DB = 0; A, X, Y and the interface's scratch u_... are lost, and what others call ends in RTL. command.inc
; has the macros with which a command reads its numbers and goes on.
.include "script.inc"
.import op_ae_add, op_am_add, op_am_sub, op_amj, op_eq_add, op_eq_sub, op_it_add, op_it_sub, op_itj, op_li_add, op_ml_add
.import op_mp_add, op_mpj, op_ps_add, op_tam, op_zam
.import op_anp, op_boa, op_bsl, op_cmp, op_cmu, op_cnp, op_cps, op_dna, op_dnp, op_fla, op_fmu, op_fob, op_fom, op_fon
.import op_hmc, op_mm0, op_mnp, op_mov, op_myb, op_myd, op_ncj, op_qua, op_rmu, op_smc, op_smp, op_sou, op_sss, op_sps, op_uni, op_unj
.import op_cil, op_cre, op_esc, op_ini, op_ldp, op_mlp, op_sil, op_slp, op_stc, op_svp, op_tra, op_xx1
.import op_ach, op_ecj, op_inp, op_snp
.export script_next, script_command, script_over, script_busy, script_breaks, script_enters, op_jump, flag_bits, turn_kept
.include "command.inc"

; Scratch: the interface's, which nobody needs from one call to the next
s_ptr		= u_ptr
s_end		= u_b
s_blocks	= u_c

.segment "SCRIPTRAM"
script_mode:	.res 2
turn_kept:	.res 2			; while something else is on the screen: turn_clock as the turn finds it when it goes on, -1 = a turn of its own begins, less = so many steps later
script_at:	.res 2
script_value:	.res 2			; steps to wait (<WAI); where "No" goes (<YNJ); event that starts when the room is there (<TRA)
script_text:	.res 2			; not 0: in the middle of a text
.export script_page, script_value
script_page:	.res 2			; the room's place in the directory of the scripts, number * 2
script_dirparam: .res 2
script_direction: .res 2
script_stopped:	.res 2

.segment "BWREST" : far
weapon_type:	.res WEAPONS * 2	; from here on in the order of a saved game (tools/data/savegame.py)
weapon_level:	.res WEAPONS * 2
weapon_xp:	.res WEAPONS * 2
weapon_max_ammo: .res WEAPONS * 2
weapon_ammo:	.res WEAPONS * 2
inventory:	.res ITEMS * 2
teleporter:	.res TELEPORTS * 4
seen_maps:	.res MAP_BYTES
new_game_end:				; what a new game clears, and the flags

.segment "SCRIPTBW"			; $40:EC00, 1,024 bytes
story_flags:	.res FLAG_BYTES
skip_flags:	.res SKIP_BYTES
item_selected:	.res 2

.segment "BWREST2" : far		; those 1,024 bytes are full
script_number:	.res 2
script_strings:	.res 4			; the language's table of texts, long pointer
jars_more:	.res 2

.segment "SCRIPT"
.a16
.i16

; ---------------------------------------------------------------- start and end

; script_init: once after power-on, behind ui_init: no script, nothing skipped yet, the values of a new game, the first language.
; Changes skip_flags, script_mode, script_text, script_page, script_stopped, game_flags, hud_locked, and what script_new_game and script_language change
script_init:
	lda #0
	ldx #SKIP_BYTES - 2
:
	sta f:skip_flags,x
	dex
	dex
	bpl :-
	stz script_mode
	stz script_text
	stz script_page
	stz script_stopped
	lda #GAME_MOVES | GAME_CONTROL
	sta game_flags
	stz hud_locked
	jsl script_new_game
	lda #0
	; fall through

; script_language: the texts come from this language from now on. In: A = its number in DATA_LANGUAGES. Changes script_strings, A, X. Keeps Y
script_language:
	.assert LANGUAGE_SIZE = 8, error
	asl
	asl
	asl
	tax
	lda f:DATA_LANGUAGES + LANGUAGE_STRINGS,x
	sta f:script_strings
	lda f:DATA_LANGUAGES + LANGUAGE_STRINGS + 2,x
	and #$00FF
	sta f:script_strings + 2
	rtl

; script_new_game: what the original's <INI clears: weapons, items, places of the teleporter, maps, story flags, equipment. Life is 3. The skip flags stay.
; Changes weapon_type to seen_maps, story_flags, item_selected, script_number, jars_more, p_equipment, p_hp, p_hp_most, hud_weapon, and the display's copy
script_new_game:
	phb
	pea ^weapon_type * $0101	; its bank for absolute addresses, which are faster
	plb
	plb
	ldx #new_game_end - weapon_type - 16
:
	.repeat 8, i
	stz a:.loword(weapon_type) + 2 * i,x
	.endrepeat
	txa
	sec
	sbc #16
	tax
	bcs :-
	ldx #FLAG_BYTES - 8 - 16
:
	.repeat 8, i
	stz a:.loword(story_flags) + 8 + 2 * i,x
	.endrepeat
	txa
	sec
	sbc #16
	tax
	bcs :-
	.assert FLAG_BYTES .mod 16 = 8 && (new_game_end - weapon_type) .mod 16 = 0, error
	.repeat 4, i
	stz a:.loword(story_flags) + 2 * i
	.endrepeat
	plb
	lda #0
	sta f:item_selected
	sta f:script_number
	sta f:jars_more
	stz p_equipment
	stz hud_weapon
	lda #3
	sta p_hp
	sta p_hp_most
	jml weapons_show

; script_room: events are looked for in the scripts of this room from now on. In: A = room. Changes script_page, A. Keeps X, Y
script_room:
	asl
	sta script_page
	rtl

; script_start_event: a script begins, from outside or from <TRA; one that runs is over. In: A = event number. Its first turn comes with the next script_step.
; Changes script_mode, script_at, script_text, script_dirparam, turn_kept, player_shock, game_flags (GAME_MOVES and GAME_SCRIPT are set), and whom the camera
; goes with (camera_event). The box closes, and its face and its picture are gone
script_start_event:
	pha
	ldx script_page
	jsl camera_event		; whom the camera goes with in this scene
	pla
	jsr script_find
	stx script_at
	lda #SCRIPT_RUNS
	sta script_mode
	stz script_text
	stz script_dirparam		; <LDP asks whether it is GAME_FOUND
	stz player_shock
	lda #$FFFF			; a turn of its own
	sta turn_kept
	lda game_flags
	ora #GAME_MOVES | GAME_SCRIPT
	sta game_flags
	jsl box_reset
	rtl

; script_find: the address of an event: in the scripts of the room, or in those that all rooms share, or else that of an empty one.
; In: A = number. Out: X = address. Changes A, Y, s_a, s_end, s_blocks.
script_find:
	sta <s_a
	ldx script_page
	jsr search
	bcs :+
	ldx #PAGE_HEAD * 2
	jsr search
	bcs :+
find_nothing:
	stz <s_a			; event 0 of that file is <END
	ldx #PAGE_HEAD * 2
	jsr search
:
	rts

; script_locks: does this event take the player's controls with its first command, or with the first one behind jumps for a flag, and keep them beyond this step? The original's scripts run behind the
; world of a step, ours at the head of the next one: the status display asks for the event that has just been asked for, so it goes in the original's step. Ten events take the controls and end in the same turn
; (<KEY<DNP0220 ... <END in the Waterway): then nobody has seen the display go. In: A = number. Out: carry set = yes. Changes A, X, Y and the scratch.
script_locks:
	jsr script_find
	txy
	stz <s_end			; not 0: it has taken them
@command:
	NUMBER 0
	and #$00FF
	cmp #OP_FLJ
	bne @other
	NUMBER 1
	FLAG_PLACE
	lda f:story_flags,x
	and <s_a
	beq @behind
	NUMBER 3
	tay
	bra @command
@behind:
	lda #OPSIZE_FLJ
@further:
	sta <s_a
	tya
	clc
	adc <s_a
	tay
	bra @command
@other:	cmp #OP_KEY
	beq @takes
	cmp #OP_PRI
	beq @takes
	ldx <s_end
	beq @no
	cmp #OP_END
	beq @no
	ldx #lights_end - lights - 4
:	cmp f:lights,x
	beq @light
	dex
	dex
	dex
	dex
	bpl :-
	sec				; a wait, a text, a jump: it keeps them
	rtl
@light:	lda f:lights + 2,x
	bra @further
@takes:	sta <s_end
	lda #1
	bra @further
@no:	clc
	rtl
lights:	; commands that such an event has before its <END: they take no time and give the controls to nobody
	.word OP_DNP, OPSIZE_DNP, OP_ANP, OPSIZE_ANP, OP_CNP, OPSIZE_CNP, OP_FL_ADD, OPSIZE_FL_ADD, OP_FL_SUB, OPSIZE_FL_SUB, OP_CMU, OPSIZE_CMU, OP_EQ_ADD, OPSIZE_EQ_ADD
lights_end:
.assert OPSIZE_KEY = 1 .and OPSIZE_PRI = 1, error, "script_locks"

; search: a page is: how many events, their numbers, which rise, their addresses. Eight are left behind at a time, then one.
; In: s_a = number, X = page * 2. Out: carry set = found, X = address.
search:
	lda f:DATA_SCRIPTS,x
	tax
	lda f:DATA_SCRIPTS,x
	asl
	tay				; from a number to its address
	inx
	inx
	stx <s_end
	clc
	adc <s_end
	sta <s_end			; behind the last number
	sec
	sbc #8 * 2
	sta <s_blocks
	lda <s_a
@eight:
	cpx <s_blocks
	bcs @one			; fewer than eight are left
	cmp f:DATA_SCRIPTS + 8 * 2,x
	bcc @one
	txa
	adc #8 * 2 - 1			; carry is set
	tax
	lda <s_a
	bra @eight
@next:
	inx
	inx
@one:
	cpx <s_end
	beq @no
	cmp f:DATA_SCRIPTS,x
	beq @found
	bcs @next
@no:
	clc
	rts
@found:
	tya
	stx <s_end
	clc
	adc <s_end
	tax
	lda f:DATA_SCRIPTS,x
	tax
	sec
	rts

; script_over: the script ends (<END), and with it the turn: the box closes, the world moves, he has the controls.
; Changes script_mode, script_text, player_away, game_flags, hud_locked
script_over:
	stz script_mode
	stz script_text
	stz player_away
	lda game_flags
	and #.loword(~GAME_SCRIPT)
	ora #GAME_MOVES | GAME_CONTROL
	sta game_flags
	stz hud_locked
	jsl box_reset
	rtl

; script_answer, script_go_on: what the script waited for is finished. script_go_on: it goes on behind its command. In script_answer: A = the event with which
; it goes on; one that does not exist, or 0, ends it. Change script_mode; script_answer script_at, script_text and turn_kept as well
script_answer:
	jsr script_find
	stx script_at
	stz script_text
	jsl box_jump
	lda #.loword(-2)		; the step behind the teleporter's screen still stands: its place, or <END when none was chosen, has its turn at the end of it
	sta turn_kept
script_go_on:
	lda #SCRIPT_GOES
	sta script_mode
	rtl

; ---------------------------------------------------------------- one step

; script_step: once a frame, before ui_begin. In: step50: a frame without a step does nothing. Otherwise the routine of script_mode has it, which looks
; whether the wait is over, or lets the script have its turn. Changes whatever the commands of the turn change
.align 2
script_step:
	ldx script_mode
	beq :+
	lda step50
	beq :+				; this frame does no step
	jmp (modes - 2,x)
:
	rtl

modes:	.addr run, button, wait, fade, ask, land, busy, goes

; Each of them: far, one step. Those that wait end in go_on: the wait is over, and the script has its turn in the next step, or in busy: it waits on.
; run: the script's turn, as soon as the box says that it is time (box_turn). goes: the same after something else was on the screen, by turn_kept
button:
	lda ui_pressed
	ora <pad_pressed
	and #BUTTONS_GO_ON
	beq busy
	lda #0
	jsl box_cursor
	bra go_on
wait:
	lda script_value
	cmp #WAIT_FOREVER
	beq busy
	inc turn_clock			; it starts at 0, or at 4 after a jump, as in the original
	cmp turn_clock
	beq :+
	bcs busy
:
	stz cursor_time
	bra go_on
fade:
	lda fade_busy
	bne busy
	stz cursor_time
	bra go_on
land:
	lda player_on_floor
	beq busy
	stz cursor_time
go_on:
	lda #SCRIPT_RUNS		; from the next step on
	sta script_mode
busy:
	rtl
; the question "Yes/No". script_value = where "No" goes
ask:
	jsl box_asked
	cmp #1
	beq go_on
	bcs busy
	lda script_value		; "No" jumps
	sta script_at
	jsl box_jump
	bra go_on

goes:	; behind what was on the screen
	lda turn_kept
	bmi @over
	lda #TURN_STEPS			; now, unless the box has still something to draw
	sta turn_clock
	jsl box_turn
	bcc busy
	lda turn_kept
	sta turn_clock
	lda #SCRIPT_RUNS
	sta script_mode
	bra turn
@over:
	inc
	beq @own
	sta turn_kept			; the screen's last frame, and the step in which the turn from before ends
	rtl
@own:	; a turn of its own, as every step has one
	lda #SCRIPT_RUNS
	sta script_mode
run:
	jsl box_turn
	bcc busy			; not yet, or the turn was a letter
turn:	lda script_text
	bne text_code

; ---------------------------------------------------------------- one command after the other, until one ends the turn
; A command starts with Y = its own address. It ends with NEXT_BY n (it took n bytes, the turn goes on), with NEXT after it has set script_at itself, or with
; RTL behind ADVANCE or INY_AT: then the turn ends, and script_mode says what the script waits for.
; script_next: In: script_at = the next command. script_command: In: X = the same, for who has it there.

script_next:
	ldx script_at
script_command:
	lda f:DATA_SCRIPTS,x
	and #$00FF
	txy
	tax
	jmp (op_table,x)

; script_busy: something else is on the screen now; script_go_on ends it, and the turn is over, as in the original.
; script_breaks: the same, but behind it the turn goes on. script_enters: a room is loaded, and the turn of its script goes on.
script_busy:
	lda #.loword(-3)
	bra :+
script_breaks:
	lda #0
:	sta turn_kept
script_enters:
	lda script_mode			; script_stop has already set another
	cmp #SCRIPT_RUNS
	bne :+
	lda #SCRIPT_BUSY
	sta script_mode
:
	rtl

; ---------------------------------------------------------------- text

; the text command of our own: the letters between two commands, by their number in the language's table
op_txt:
	NUMBER 1			; X = the command's address
	inx
	inx
	inx
	stx script_at
	tay
	lda f:script_strings
	sta <s_ptr
	lda f:script_strings + 2
	sta <s_ptr + 2
	lda [<s_ptr],y			; the text's address
	tax
	iny
	iny
	lda [<s_ptr],y
	and #$00FF
; say: the box gets a text. In: X = address, A = its bank. The turn ends when the box has taken a letter or a line of it
say:
	jsl box_say
	bcs text_code			; it begins with one of the codes, or was only new lines
	lda #1
	sta script_text
	rtl

; text_code: the letters have come to a code, or go on behind one.
text_code:
	lda box_text
	sta <s_ptr
	lda box_text + 2
	sta <s_ptr + 2
	lda [<s_ptr]
	and #$00FF
	beq @over			; TEXT_END
	cmp #TEXT_NUM + 1
	bcs @more			; a letter, behind a <NOD
	cmp #TEXT_NOD
	beq @nod
	bcc @more			; a new line
	cmp #TEXT_CLR
	bne @number
	jsl box_clear
	bra @behind
@number:
	lda f:script_number
	jsl box_number
@behind:
	inc box_text			; a text does not cross into the next bank
@more:
	ldx box_text
	lda box_text + 2
	bra say
@over:
	stz script_text
	jmp script_next
@nod:
	inc box_text
	lda #1
	sta script_text
	bra wait_for_button

op_nl:	; a line end that stands between two commands
	INY_AT
	ldx #.loword(new_line)
	lda #^new_line
	jsl box_say
	NEXT
new_line: .byte TEXT_CR, TEXT_END

; <NOD: the words wait for the player
op_nod:
	INY_AT
; wait_for_button: far. The script waits for the player's button, and the cursor blinks. Changes script_mode
wait_for_button:
	lda #SCRIPT_BUTTON
	sta script_mode
	lda #1
	jsl box_cursor
	rtl

; <MSG: the box at the lower edge; <MS2: at the upper edge without a frame; <MS3: at the upper edge
op_msg:
	lda #BOX_LOW
	bra open
op_ms2:
	lda #BOX_HIGH | BOX_BARE
	bra open
op_ms3:
	lda #BOX_HIGH
open:
	INY_AT
	jsl box_open
	rtl				; the text begins in the next turn
; <CLR: the box is empty. <CLO: it closes
op_clr:
	INY_AT
	jsl box_clear
	NEXT
op_clo:
	INY_AT
	jsl box_close
	NEXT
; <TUR: whole lines instead of letters until the next box. <SAT, <CAT: every box that this script opens from now on writes whole lines
op_tur:
	INY_AT
	jsl box_whole
	NEXT
op_sat:
op_cat:
	INY_AT
	lda #1
	sta box_next_whole
	NEXT
op_num:	; the game has four kinds of numbers; its texts use only the first
	ADVANCE OPSIZE_NUM
	lda f:script_number
	jsl box_number
	NEXT
; <FAC: a face beside the words, 0 = none. <GIT: a picture of an item or a weapon above them
op_fac:
	BYTE_NUMBER 1
	tax
	ADVANCE OPSIZE_FAC
	txa
	jsl box_set_face
	NEXT
op_git:
	NUMBER 1
	tax
	ADVANCE OPSIZE_GIT
	txa
	jsl box_picture
	NEXT

; ---------------------------------------------------------------- flow

op_end	= script_over

; <EVE: the script goes on with another event. The converter has put its address in place of the number
op_eve:
	NUMBER 1
op_jump:	; to the address A
	sta script_at
	jsl box_jump
	NEXT
.export op_jump

; <YNJ: "Yes" goes on, "No" jumps. <WAI: waits so many steps. <WAS: until he stands on the floor. <FAI, <FAO:
; the screen fades in or out, and the script waits for it
op_ynj:
	NUMBER 1
	sta script_value
	ADVANCE OPSIZE_YNJ
	lda #SCRIPT_ASKS
	sta script_mode
	jsl box_ask
	rtl
op_wai:
	NUMBER 1
	sta script_value
	ADVANCE OPSIZE_WAI
	lda #SCRIPT_WAITS
	bra mode
op_was:
	INY_AT
	lda #SCRIPT_LANDS
mode:
	sta script_mode
	rtl
op_fai:
	BYTE_NUMBER 1
	tax
	ADVANCE OPSIZE_FAI
	txa
	jsl fade_in
	bra fades
op_fao:
	BYTE_NUMBER 1
	tax
	ADVANCE OPSIZE_FAO
	txa
	jsl fade_out
fades:
	lda #SCRIPT_FADES
	bra mode

; <KEY: the player loses the controls, the world moves on. <PRI: the world stands still, too. <FRE: both are over
op_key:
	INY_AT
	stz player_up
	stz player_shock
	lda game_flags
	and #.loword(~GAME_CONTROL)
	ora #GAME_MOVES
	sta game_flags
	sta hud_locked			; not 0
	NEXT
op_pri:
	INY_AT
	jsl player_steady		; no step makes his picture while the game stands still
	jsl obj_unborn
	lda game_flags
	and #.loword(~(GAME_MOVES | GAME_CONTROL))
	sta game_flags
	lda #1
	sta hud_locked
	NEXT
op_fre:
	INY_AT
	lda game_flags
	ora #GAME_MOVES | GAME_CONTROL
	sta game_flags
	stz hud_locked
	NEXT

op_mna:	; the name of the room
	INY_AT
	lda script_page
	lsr
	jsl stage_record
	lda f:STAGES_BANK + STAGE_CAPTION,x
	tay
	lda f:script_strings
	sta <s_ptr
	lda f:script_strings + 2
	sta <s_ptr + 2
	lda [<s_ptr],y
	tax
	iny
	iny
	lda [<s_ptr],y
	and #$00FF
	jsl name_show
	NEXT

STAGES_BANK	= DATA_STAGES & $FF0000
; stage_record: far. In: A = room. Out: X = offset of its record in STAGES_BANK. Changes A. Keeps Y
stage_record:
	.assert STAGE_SIZE = 32, error
	asl
	asl
	asl
	asl
	asl
	adc #.loword(DATA_STAGES)
	tax
	rtl

; ---------------------------------------------------------------- flags

; For FLAG_PLACE
flag_bits: .word 1, 2, 4, 8, 16, 32, 64, 128

; <FL+, <FL-, <SK+, <SK-: a flag of the story, or one of the few that outlive a new game
.macro FLAG_OP list, change, bytes
	NUMBER 1
	FLAG_PLACE
	lda <s_a
	.if change
	ora f:list,x
	.else
	eor #$FFFF
	and f:list,x
	.endif
	sta f:list,x
	NEXT_BY bytes
.endmacro
op_fl_add:	FLAG_OP story_flags, 1, OPSIZE_FL_ADD
op_fl_sub:	FLAG_OP story_flags, 0, OPSIZE_FL_SUB
op_sk_add:	FLAG_OP skip_flags, 1, OPSIZE_SK_ADD
op_sk_sub:	FLAG_OP skip_flags, 0, OPSIZE_SK_SUB

; <FLJ, <SKJ: jump when the flag is set
op_flj:
	NUMBER 1
	FLAG_PLACE
	lda f:story_flags,x
flag_jump:
	and <s_a
	bne :+
	NEXT_BY OPSIZE_FLJ
:
	NUMBER 3
	jmp op_jump
op_skj:
	NUMBER 1
	FLAG_PLACE
	lda f:skip_flags,x
	bra flag_jump
	.assert OPSIZE_SKJ = OPSIZE_FLJ, error

; flag_test, flag_set, flag_clear: far, for all parts: the flags of the story. In: A = number. Change A, X, s_a
; flag_test: Out: A not 0 and Z clear = it is set
flag_test:
	FLAG_PLACE
	lda f:story_flags,x
	and <s_a
	rtl
flag_set:
	FLAG_PLACE
	lda f:story_flags,x
	ora <s_a
	sta f:story_flags,x
	rtl
flag_clear:
	FLAG_PLACE
	lda <s_a
	eor #$FFFF
	and f:story_flags,x
	sta f:story_flags,x
	rtl

; ---------------------------------------------------------------- a command that the game does not use

; script_stop: shows a text in the box, waits for a button and ends the script. In: X = address of a text of one line in this bank,
; A = the command's number. Out: carry clear, as from every entry that is not finished.
script_stop:
	sta script_stopped
	phx
	jsr find_nothing
	stx script_at
	stz script_text
	lda #BOX_LOW
	jsl box_open
	jsl box_whole			; the whole line at once
	plx
	lda #^script_stop
	jsl box_say
	jsl wait_for_button
	clc
	rtl

; ---------------------------------------------------------------- the commands in the order of their numbers

.macro OP number, address
	.assert * - op_table = number, error, "the commands have other numbers"
	.addr address
.endmacro
.align 2
op_table:
	OP OP_AE_ADD, op_ae_add
	OP OP_AM_ADD, op_am_add
	OP OP_AM_SUB, op_am_sub
	OP OP_AMJ, op_amj
	OP OP_ANP, op_anp
	OP OP_BOA, op_boa
	OP OP_BSL, op_bsl
	OP OP_CAT, op_cat
	OP OP_CIL, op_cil
	OP OP_CLO, op_clo
	OP OP_CLR, op_clr
	OP OP_CMP, op_cmp
	OP OP_CMU, op_cmu
	OP OP_CNP, op_cnp
	OP OP_CPS, op_cps
	OP OP_CRE, op_cre
	OP OP_CSS, op_cps		; both end the endless sound
	OP OP_DNA, op_dna
	OP OP_DNP, op_dnp
	OP OP_ECJ, op_ecj
	OP OP_END, op_end
	OP OP_EQ_ADD, op_eq_add
	OP OP_EQ_SUB, op_eq_sub
	OP OP_ESC, op_esc
	OP OP_EVE, op_eve
	OP OP_FAC, op_fac
	OP OP_FAI, op_fai
	OP OP_FAO, op_fao
	OP OP_FL_ADD, op_fl_add
	OP OP_FL_SUB, op_fl_sub
	OP OP_FLA, op_fla
	OP OP_FLJ, op_flj
	OP OP_FMU, op_fmu
	OP OP_FOB, op_fob
	OP OP_FOM, op_fom
	OP OP_FON, op_fon
	OP OP_FRE, op_fre
	OP OP_GIT, op_git
	OP OP_HMC, op_hmc
	OP OP_INI, op_ini
	OP OP_INP, op_inp
	OP OP_IT_ADD, op_it_add
	OP OP_IT_SUB, op_it_sub
	OP OP_ITJ, op_itj
	OP OP_KEY, op_key
	OP OP_LDP, op_ldp
	OP OP_LI_ADD, op_li_add
	OP OP_ML_ADD, op_ml_add
	OP OP_MLP, op_mlp
	OP OP_MM0, op_mm0
	OP OP_MNA, op_mna
	OP OP_MNP, op_mnp
	OP OP_MOV, op_mov
	OP OP_MP_ADD, op_mp_add
	OP OP_MPJ, op_mpj
	OP OP_MS2, op_ms2
	OP OP_MS3, op_ms3
	OP OP_MSG, op_msg
	OP OP_MYB, op_myb
	OP OP_MYD, op_myd
	OP OP_NCJ, op_ncj
	OP OP_NOD, op_nod
	OP OP_NUM, op_num
	OP OP_PRI, op_pri
	OP OP_PS_ADD, op_ps_add
	OP OP_QUA, op_qua
	OP OP_RMU, op_rmu
	OP OP_SAT, op_sat
	OP OP_SIL, op_sil
	OP OP_SK_ADD, op_sk_add
	OP OP_SK_SUB, op_sk_sub
	OP OP_SKJ, op_skj
	OP OP_SLP, op_slp
	OP OP_SMC, op_smc
	OP OP_SMP, op_smp
	OP OP_SNP, op_snp
	OP OP_SOU, op_sou
	OP OP_SPS, op_sps
	OP OP_SSS, op_sss
	OP OP_STC, op_stc
	OP OP_SVP, op_svp
	OP OP_TAM, op_tam
	OP OP_TRA, op_tra
	OP OP_TUR, op_tur
	OP OP_UNI, op_uni
	OP OP_UNJ, op_unj
	OP OP_WAI, op_wai
	OP OP_WAS, op_was
	OP OP_XX1, op_xx1
	OP OP_YNJ, op_ynj
	OP OP_ZAM, op_zam
	OP OP_ACH, op_ach
	OP OP_TXT, op_txt
	OP OP_NL, op_nl
