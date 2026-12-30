; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The two calls of a step (step_shots here, step_effects in effects.s), the start of the walk over the shots and its end.
; SA-1, A and X 16 bits, DB = 0, the engine's bank. D = 0, but in the walk from shots_act to act_last it is the page of the shot that acts. A, X, Y
; and the window are lost.
.include "shot.inc"
.include "effects.inc"
.segment "ENGINE"

; step_shots: 0x41058C to 0x4105AB of the original. Before that what the others left since the last step: the rising numbers move before
; anything can hurt, and trails are objects there, which act first of all
; In:      D = 0. The walk over the objects is over; shots_few, near_list = what it noted.
; Out:     D = 0. shots_few, shots_from, shots_to for the next walk: see act_last.
; Changes: A, X, Y, the window, the locals of the weapons and of the engine, and whatever a hit, a wall and the buttons change.
step_shots:
	lda #SHOT_BLOCK
	sta BMAP
	inc a:shot_clock
	.if STEPS <> 50
	lda a:shots_still
	NEXT_CLOCK
	sta a:shots_still
	ldy step50
	bne :+
	ldx #SHOT_CLOCKS		; the clock of 50 stands still: all shots get ahead of it but those that stand still, too
	stx a:shots_ahead
:	trb a:shots_ahead
	.endif
	.ifdef FRAME_CLOCK
	stz a:hits_made
	stz a:deaths_made
	.endif
	lda a:number_count
	beq :+
	jsr numbers_step
:	lda a:trail_go
	cmp #FXA_TRAILS_END * 2
	beq :+
	jsr trails_step
:	lda event_end
	beq :+
	jsr effects_events
	lda #SHOT_BLOCK
	sta BMAP
:	lda p_question
	bne shots_nobody
shots_asked:
	lda a:shots_all
	beq :+
	jsr shots_vs_map
	jsr shots_vs_objects
	jsr shots_vs_boss
	bra @fire
:	lda a:objects_killed
	beq @fire
	jsr shots_vs_objects
@fire:	lda game_flags
	and #GAME_CONTROL
	beq @no_buttons
	jsr fire_weapons
@no_buttons:
	.if STEPS <> 50
	stz a:held_weapon
	.endif
	; every shot acts
shots_act:
	ldx a:SHOT_HEAD + sh_go
	lda a:SHOT_HEAD + sh_link
	tcd
	jmp (.loword(shot_acts),x)
; He has turned to look and nobody answered: the question mark. The original makes it when all objects have been asked, two of them on one place, and it
; rises in this same step
shots_nobody:
	.repeat 2, W
	lda p_x + 2 * W
	sta new_x + 2 * W
	lda p_y + 2 * W
	sta new_y + 2 * W
	.endrepeat
	lda #EFFECT_QUESTION
	ldx #0
	jsr effect_new
	stz p_question			; once: a dead or hidden Quote does not come to the head of his step, where the wish is taken back otherwise, and every step would make one more
	jmp shots_asked			; bra would do: with it an odd number of bytes stands here, and all code behind it in the bank changes its cost
; act_last: what stands behind the last shot in the walk. It says where the shots are, for the engine's next walk (pass.s)
; Out:     D = 0. shots_few = SHOTS_KNOWN, and shots_from, shots_to = their lowest and highest x from its second byte on. Or shots_few = 0, when the
;          walk cannot look for them: no shot at all, one beyond the first 16 places, one of type 44, or one left of the room.
; Changes: A, Y.
act_last:
	.if STEPS <> 50
	lda a:shots_still		; whoever comes before the next walk has his first step there
	sta a:shots_born
	.endif
	lda a:shots_all
	beq @far
	lda a:shots_used + 2
	ora a:shots_used + 4
	ora a:shots_used + 6
	bne @far
	lda a:shots_of + 30
	bne @kinds
@where:	lda #shots_from & $FF00
	tcd
	lda #SHOTS_KNOWN
	sta <shots_few
	ldy a:SHOT_HEAD + sh_next
	lda a:sh_x + 1,y
	sta <shots_from
	sta <shots_to
	bra @next
@one:	lda a:sh_x + 1,y
	cmp <shots_from
	bcs :+
	sta <shots_from
:	cmp <shots_to
	bcc @next
	sta <shots_to
@next:	lda a:sh_next,y
	tay
	cpy #SHOT_HEAD
	bne @one
	lda <shots_to			; one left of the room is not in the order of the others
	bmi @far
	lda #0
	tcd
	rts
@far:	lda #0
	tcd
	stz shots_few
	rts
@kinds:	ldy a:SHOT_HEAD + sh_next		; type 44 reaches everything
:	lda a:sh_type,y
	cmp #44
	beq @far
	lda a:sh_next,y
	tay
	cpy #SHOT_HEAD
	bne :-
	bra @where

.define DO_NAMES "first", "gone", "straight_r", "straight_l", "straight_u", "straight_d", "both", "gun_2", "gun_3", "snake", "snake_x", "snake_y", "fire", "missile_x", "missile_y", "nemesis", "nemesis_1", "spur", "stay", "stay_hit", "bubble_1", "bubble_2", "bubble_3", "other"
; For each name four words: its act for each quarter of a page (act.s)
.macro DO_WORDS name, n2, n3, n4, n5, n6, n7, n8, n9, n10, n11, n12, n13, n14, n15, n16, n17, n18, n19, n20, n21, n22, n23, n24
	.ifnblank name
	.repeat 4, Q
	.import .ident(.sprintf("act_%s_%d", name, Q))
	.word .loword(.ident(.sprintf("act_%s_%d", name, Q)))
	.endrepeat
	DO_WORDS n2, n3, n4, n5, n6, n7, n8, n9, n10, n11, n12, n13, n14, n15, n16, n17, n18, n19, n20, n21, n22, n23, n24
	.endif
.endmacro
; What NEXT_SHOT jumps through, with sh_go = 8 * DO_... + 2 * quarter: in the order of DO_*
shot_acts:
	DO_WORDS DO_NAMES
.assert * - shot_acts = 8 * DO_COUNT, error, "The table of the acts"
	.word .loword(act_last), .loword(act_last), .loword(act_last), .loword(act_last)

; blade_or_missile (0x4095C0): C = 1 while a missile, its explosion or the Blade is there, else 0. Changes A, Y; the window shows SHOT_BLOCK
; afterwards.
blade_or_missile:
	lda #SHOT_BLOCK
	sta BMAP
	lda a:SHOT_HEAD + sh_next
@one:	cmp #SHOT_HEAD
	beq @no
	tay
	lda a:sh_type,y
	cmp #13
	bcc @next
	cmp #19
	bcc @yes
	cmp #23
	beq @yes
	cmp #25
	bcc @next
	cmp #34
	bcc @yes
@next:	lda a:sh_next,y
	bra @one
@yes:	sec
	rts
@no:	clc
	rts

.segment "ENGINE_DATA"
; SD_SIZE bytes for each type: SD_* in shot.inc, written by make_tables.py
shot_data:	.incbin "shot_data.bin"
