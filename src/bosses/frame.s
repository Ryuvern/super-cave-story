; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The frame for the bosses: the room's boss with its 20 parts beside the objects. What the original does in 0x472740 (a boss begins),
; 0x473000 (one step), 0x472770 (the numbers that rise from a part) and for the scripts' <BOA, <BSL and <FOB.
; Each boss's own routine is a file N_name.inc; list.inc (make_list.py) names them.
; Unless their head says otherwise NEAR routines want D = 0, DB = 0; FAR ones read the parts with long addresses or through BMAP, and take any D.
; Only one boss is there at a time. BMAP belongs to whoever set it last: all that reads parts through the window sets it first.
.include "bosses.inc"
.include "names.inc"
.import boss_layer_start

.export boss_records = BOSS_RECORDS

.segment "MAINRAM"
boss_there:	.res 2		; 2 * the number of the room's boss, 0 = none
boss_bar:	.res 2		; handle of the record whose life the bar shows, 0 = nobody's
boss_sleeps:	.res 2		; not 0: he waits in state 0 for the script and does nothing until then, no shot can hit him and his picture stands: the upper bytes
				; of part 0's x, half pixels. His routine says so in each step that it runs. Nothing of him is asked while Quote and the
				; camera are far away (SLEEPER_FAR)

.segment "ENGINE"

; boss_start: the room has boss A (0 to 9; 0 = none). 0x472740. The room's loader calls it for every room, behind engine_start. FAR, any D.
; With a boss all 20 parts are empty afterwards and part 0 is alive with state 0, so the boss's routine makes it in its first step.
; Without one nothing is touched there: the blocks of the two largest rooms, Oside and Cent, lie in the place of the parts. So whoever
; reads the parts asks boss_there first.
; In: A = the boss, DB = 0. Changes A, X, Y, BMAP; and with a boss all that boss_layer_start changes, in which it ends.
BOSS_CLEAR	= BOSS_OWN_END - PARTS	; all parts and all variables: 7 cycles for a word, half as many as in a loop of one word
BOSS_LINE	= 64
.assert BOSS_CLEAR .mod 2 = 0, error
boss_start:
	asl a
	sta boss_there
	stz boss_sleeps
	stz boss_bar
	stz hud_boss			; and no bar: in the original the life of his empty part 0 takes it away
	stz hud_boss_max
	bne @comes			; the flags are still those of 2 * boss
	rtl
@comes:	tay
	lda #BOSS_BLOCK
	sta BMAP
	ldx #BOSS_CLEAR / BOSS_LINE * BOSS_LINE - BOSS_LINE
@line:	.repeat BOSS_LINE / 2, W
	stz a:PARTS + 2 * W,x
	.endrepeat
	txa
	sec
	sbc #BOSS_LINE
	tax
	bmi @rest
	jmp @line
@rest:	.repeat (BOSS_CLEAR .mod BOSS_LINE) / 2, W
	stz a:PARTS + BOSS_CLEAR / BOSS_LINE * BOSS_LINE + 2 * W
	.endrepeat
	ldx #(BOSS_PARTS - 1) * RECORD_SIZE	; the original's empty parts look left, and the boxes of a hit go by that
:	lda #DIR_LEFT
	sta a:PARTS + r_dir,x
	txa
	sec
	sbc #RECORD_SIZE
	tax
	bpl :-
	tyx				; from here on X = 2 * boss, as the tables want it and boss_layer_start
	lda f:boss_shakes,x
	sta a:boss_top
	lda f:boss_tops,x
	xba				; 2 * the highest part -> the offset behind it
	lsr a
	lsr a
	clc
	adc #RECORD_SIZE
	sta a:boss_span
	lda #PART_ALIVE
	sta a:PART0 + r_type
	jml boss_layer_start		; X = 2 * boss: his pictures, and his body on layer 2

; SLEEPER_FAR away: on to `away` when the boss sleeps and Quote is too far from him to touch a part: 136 pixels (PART_REACH), 40 for the parts beside
; part 0, and to spare for what moves Quote before the parts are asked. 8 cycles for one who is awake. Changes A, keeps X, Y.
SLEEPER_REACH	= 200 * MID
.macro SLEEPER_FAR away
	.local @near
	lda boss_sleeps
	beq @near
	sec
	sbc p_x + 1
	clc
	adc #SLEEPER_REACH
	cmp #2 * SLEEPER_REACH
	bcs away
@near:
.endmacro

; step_boss: the boss's step, behind the first walk: the numbers of the damage he took, his own routine, and one step less of the shaking after a hit.
; A boss who sleeps (boss_sleeps) and is far away has none of it, unless tiles have changed or the script has given him a state.
; NEAR, D = 0, leaves D = 0. Changes A, X, Y, BMAP and all that his routine changes. 7 cycles and its return in a room with no boss.
step_boss:
	ldx boss_there
	bne @there
@away:	rts
@there:	lda boxes_void			; tiles have changed: his parts forget what they know of them
	bne @wakes
	lda f:BOSS_RECORDS + r_state	; the script has called him
	bne @wakes
	SLEEPER_FAR @away
@wakes:	stz boss_sleeps
	lda #BOSS_BLOCK
	sta BMAP
	lda a:boss_shown
	beq :+
	jsr boss_numbers		; D = 0
:	lda a:PART0 + r_type
	beq @dead			; the original runs nothing while part 0 is not alive
	lda #PARTS
	tcd
	jsr (.loword(boss_acts),x)	; X = 2 * boss: his routine in N_name.inc
	lda a:boxes_void
	beq :+
	jsr boss_tiles			; before the second walk of the objects forgets that tiles have changed
:	unless_tick @gone		; D = PARTS here: `step50` is a long address or an absolute one, never a direct one
	ldx a:boss_top
	jmp (.loword(shakes),x)
@dead:	lda a:boxes_void		; other parts may still be there
	beq @gone
	jsr boss_tiles
@gone:	lda #0
	tcd
	rts

; The parts count their shaking down, the highest part of this boss that can be hit first. 10 cycles for a part that does not shake.
.repeat BOSS_PARTS, N
.ident(.sprintf("shake_%d", BOSS_PARTS - 1 - N)):
	lda a:.ident(.sprintf("PART%d", BOSS_PARTS - 1 - N)) + r_shaking
	beq :+
	ldx #(BOSS_PARTS - 1 - N) * RECORD_SIZE
	jsr shake_less
:
.endrepeat
	lda #0
	tcd
	rts

; One step less for part X. When it ends, a part that shows its damage is noted: its number rises in the next step, unless it is hit
; again before, as in the original, where the drawing of this step does it.
; In: A = r_shaking of the part, not 0; X = its offset. Any D. Changes A, X.
shake_less:
	dec a
	sta a:PARTS + r_shaking,x
	bne @done
	lda a:PARTS + r_damage_shown,x
	beq @done
	lda a:PARTS + r_bits,x
	bpl @done			; BIT_SHOWS_DAMAGE
	txa
	ldx a:boss_shown
	sta a:boss_shown_list,x
	inx
	inx
	stx a:boss_shown
@done:	rts

; boss_numbers: the damage of the parts that stopped shaking in the last step rises as a number, and boss_shown_list is empty again.
; In: boss_shown is not 0; D = 0, DB = 0, BMAP = BOSS_BLOCK, which is so again behind it. Keeps X. Changes A, Y.
boss_numbers:
	phx
@one:	ldx a:boss_shown
	dex
	dex
	stx a:boss_shown
	lda a:boss_shown_list,x
	tax
	lda a:PARTS + r_shaking,x
	bne @next			; hit again: it goes on adding up
	lda a:PARTS + r_type,x
	beq @next
	lda a:PARTS + r_damage_shown,x
	beq @next
	stz a:PARTS + r_damage_shown,x
	pha
	txa
	clc
	adc #BOSS_HANDLE
	tax
	pla
	jsr number_new
	lda #BOSS_BLOCK			; the weapons have a window of their own
	sta BMAP
@next:	lda a:boss_shown
	bne @one
	plx
	rts

; boss_after: behind the second walk, before the shots: the player against the parts (0x419450), the parts against the map
; (0x473080), and the place that the camera follows. NEAR, D = 0, leaves D = 0. 8 cycles in a room with no boss.
; Changes A, X, Y, BMAP, BOSS_EYE_PLACE, the parts that walls stop, and through the contact the player; a sound or a script may begin.
boss_after:
	lda boss_there
	bne @there
@away:	rts
@there:	SLEEPER_FAR @away
	lda #BOSS_BLOCK
	sta BMAP
	lda a:boss_harmless
	bne @walls
	lda p_flags
	and #PLAYER_ALIVE | PLAYER_HIDDEN
	cmp #PLAYER_ALIVE
	bne @walls
	jsr boss_contact
@walls:	jsr boss_walls
	ldx a:boss_eye			; offset + 1, so 0 can mean: the camera follows none
	beq @done
	.repeat 4, N
	lda a:PARTS - 1 + r_x + 2 * N,x
	sta f:BOSS_EYE_PLACE + 2 * N
	.endrepeat
@done:	rts

; obj_boss_state, <BOA: A = the new state of part 0. 0x472940. FAR, any D. Keeps all registers. The room has a boss.
obj_boss_state:
	sta f:BOSS_RECORDS + r_state
	rtl

; obj_boss_bar, <BSL: A = the event of the object whose life the bar shows from now on, 0 = the room's boss. 0x47B460, 0x47B500.
; An object that is not there changes nothing. FAR, any D. Changes A, X, boss_bar, hud_boss, hud_boss_max.
obj_boss_bar:
	ldx #BOSS_HANDLE
	cmp #0
	beq @set
	jsr object_of_event
	bcs @none
@set:	stx boss_bar
	lda f:RECORDS + r_hp,x
	sta hud_boss
	sta hud_boss_max
@none:	rtl

; boss_life: hud_boss = the life of the object or of part 0, as the original's pointer has it. The display calls it while there is a bar, in every
; frame behind the step: the next script may put another object in the place of the beaten one, with a life of its own. FAR, any D. Changes A, X.
boss_life:
	ldx boss_bar
	beq :+
	lda f:RECORDS + r_hp,x
	sta hud_boss
:	rtl

; camera_on_boss, <FOB: A = part, X = divisor. 0x40F2D0. The camera reads its target in bank $40, so the part's place is copied there
; now and in every step (boss_after). FAR, D as camera_on_point wants it, in which it ends. Changes A, X and what that one changes.
camera_on_boss:
	phx
	xba				; * 128
	lsr a
	tax
	.repeat 4, N
	lda f:BOSS_RECORDS + r_x + 2 * N,x
	sta f:BOSS_EYE_PLACE + 2 * N
	.endrepeat
	txa
	inc a
	sta f:BOSS_RECORDS + (boss_eye - PARTS)
	pla
	ldx #.loword(BOSS_EYE_PLACE)
	jml camera_on_point

; boss_none: the routine of number 0: a room without a boss.
boss_none:
	rts

.ifdef POOLS
SMOKE_STEPS	= 48			; so many steps the smoke comes before the objects when the table is full; most of a burst's clouds are gone after 40
; boss_smokes: X clouds of smoke around part 0, each up to A pixels to a side and up to Y pixels up or down: the original's loops at the end of a boss,
; whose clouds the pool makes in as many steps as it needs. D = PARTS. Changes A, X, Y, new_*, smoke_first.
boss_smokes:
	pha
	lda #SMOKE_STEPS
	sta a:smoke_first
	.repeat 2, N
	lda e_x + 2 * N
	sta new_x + 2 * N
	lda e_y + 2 * N
	sta new_y + 2 * N
	.endrepeat
	pla
	jmp smoke_around
.endif

; boss_place_near: new_x, new_y = the place of part 0 and up to A pixels to a side, up to Y pixels up or down, by chance. The y is
; drawn first, as in the original's calls. D = PARTS. Changes A, X, Y.
boss_place_near:
	pha
	tya
	jsr @pixels
	clc
	adc e_y
	sta new_y
	txa
	adc e_y + 2
	sta new_y + 2
	pla
	jsr @pixels
	clc
	adc e_x
	sta new_x
	txa
	adc e_x + 2
	sta new_x + 2
	rts
@pixels:				; X:A = random(-A, A) pixels
	tay
	eor #$FFFF
	inc a
	tax
	jsr random_between
; boss_pixels: X:A = A pixels as a way in the room's units, -16384 <= A < 16384. Any D. Keeps Y.
.assert UNIT_SHIFT = 9, error, "boss_pixels takes 512 to a pixel"
boss_pixels:
	pha
	asl a				; bits 7 to 14 are the high word
	xba
	and #$00FF
	eor #$0080
	sec
	sbc #$0080
	tax
	pla
	and #$007F
	xba
	asl a
	rts

; Where the count of the shaking begins, by boss_top: the highest part first, then all below it
shakes:
.repeat BOSS_PARTS, N
	.word .loword(.ident(.sprintf("shake_%d", N)))
.endrepeat

; The routines of the bosses, and for each the highest part that it uses
.include "list.inc"
