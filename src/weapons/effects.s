; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Effects: the original's 64 pictures that move by themselves (0x40AB50), and the trails that it makes objects of (127, 128, 129; here 28
; places of their own). Both are chained in the order of their places like the shots: some effects draw random numbers in their first step.
; D is the record, 32 bytes, so most accesses to its fields cost a cycle more.
;
; SA-1, A and X 16 bits, DB = 0. effect_new and trail_new, which everybody calls, use long addresses: any window, any D. In the acts (fx_*, kind_*) D is
; the record in the window, f_* its fields; A, X, Y and w_* are free there, and each one ends with NEXT_FX.
.include "shot.inc"
.include "pictures.inc"
.include "effects.inc"
.segment "ENGINE"

DEATH_SPREAD	= 10			; Quote's end: pixels, clouds
DEATH_CLOUDS	= 64

fl_1	= WS + 6
fl_type	= WS + 8
fl_dir	= WS + 10

; effects_clear: no effects and no trails, and nothing owed. Any window. Changes A, X
effects_clear:
	lda #0
	ldx #10
:	sta f:FAR_OF fx_used,x
	dex
	dex
	bpl :-
	.assert TRAILS = 28, error
	lda #$F000			; there is no place for the last four
	sta f:FAR_OF trails_used + 2
	lda #FXA_END * 2
	sta f:FAR_OF fx_go
	lda #FXA_TRAILS_END * 2
	sta f:FAR_OF trail_go
	.ifdef FRAME_CLOCK
	lda #0
	sta f:FAR_OF fx_owed
	.endif
	rts

; On to the next one: D = its record, X = what it does. The records are chained as the shots are
.macro NEXT_FX
	ldx <f_go
	lda <f_link
	tcd
	jmp (.loword(fx_acts),x)
.endmacro

; A word of `used`: when a place of it is free, the lowest one is taken, X = the distance of its record from the first one, and it goes on at `put`; else behind this
.macro FREE_FX word, used, size, put
	.local @next, @upper, @there
	lda f:FAR_OF used + 2 * (word)
	eor #$FFFF
	beq @next
	sta fl_1			; the free ones
	dec a
	and fl_1			; without the lowest of them
	eor #$FFFF
	sta f:FAR_OF used + 2 * (word)
	lda fl_1
	and #$00FF
	beq @upper
	tay
	lda a:low_near - 1,y		; its number * 256
	and #$FF00
	.if size = 32
	lsr a
	.endif
	lsr a
	lsr a
	.if word
	adc #(word) * 16 * size		; carry is clear
	.endif
	bra @there
@upper:	lda fl_1 + 1
	and #$00FF
	tay
	lda a:low_near - 1,y
	and #$FF00
	.if size = 32
	lsr a
	.endif
	lsr a
	lsr a
	adc #((word) * 16 + 8) * size
@there:	tax
	jmp put
@next:
.endmacro
; A new record: the lowest free place of `words` words from `used` on; at, far = the records; head = the link before the first one.
; All with long addresses: the window may show anything. About 330 cycles
; full: what to call when there is no place
.macro NEW_FX words, used, at, far, head_link, head_go, size, full
	.local @put, @first, @linked
	.assert size = 32 .or size = 64, error, "FREE_FX"
	sta fl_type
	stx fl_dir
	phy
	.repeat words, W
	FREE_FX W, used, size, @put
	.endrepeat
	.ifnblank full
	jsr full
	.endif
	ply
	rts
@put:	lda new_x
	sta f:far + f_x,x
	lda new_x + 2
	sta f:far + f_x + 2,x
	lda new_y
	sta f:far + f_y,x
	lda new_y + 2
	sta f:far + f_y + 2,x
	lda fl_type
	sta f:far + f_type,x
	lda fl_dir
	sta f:far + f_dir,x
	lda #0
	sta f:far + f_picture,x
	sta f:far + f_xspeed,x
	sta f:far + f_yspeed,x
	sta f:far + f_timer,x
	; Into the chain, behind its neighbour
	txa
	clc
	adc #at
	tay				; its address
	cpx #0
	beq @first
	lda f:far + f_link - size,x
	sta f:far + f_link,x
	sta fl_1
	lda f:far + f_go - size,x
	sta f:far + f_go,x
	pha
	lda #FXA_FIRST
	sta f:far + f_go - size,x
	tya
	sta f:far + f_link - size,x	; C = 1 since the cpx
	sbc #size
	bra @linked
@first:	lda f:FAR_OF head_link
	sta f:far + f_link,x
	sta fl_1
	lda f:FAR_OF head_go
	sta f:far + f_go,x
	pha
	tya
	sta f:FAR_OF head_link
	lda #FXA_FIRST
	sta f:FAR_OF head_go
@linked:	sta f:far + f_prev,x		; for the first one: 0
	pla				; is there one behind it?
	cmp #FXA_END * 2
	bcs :+
	lda fl_1
	sec
	sbc #at
	tax
	tya
	sta f:far + f_prev,x
:	ply
	rts
.endmacro

; effect_new: type A, direction X, new_x, new_y (0x40AC90). Nothing happens when all 64 are there. Keeps Y and D. Changes A, X
; In the game at 60 steps (not the comparison build) one that finds no place owes the random numbers of its first step: how many there are goes by the
; time (sparks, hits.s; flashes, drops.s)
effect_new:
	.ifdef FRAME_CLOCK
	NEW_FX 4, fx_used, FX_AT, FX_FAR, fx_link, fx_go, FX_SIZE, fx_owes
; What no place is left for: fl_type, fl_dir say how many random numbers its first step would have drawn
fx_owes:
	lda fl_type
	ldx #2
	cmp #EFFECT_SPARK		; kind_1
	beq @owes
	dex
	cmp #EFFECT_HIT			; kind_11
	beq @owes
	cmp #EFFECT_BUMP		; kind_13: two, one or none by its direction
	bne @none
	lda #2
	sec
	sbc fl_dir
	bcc @none
	tax
@owes:	txa
	clc
	adc f:FAR_OF fx_owed
	sta f:FAR_OF fx_owed
@none:	rts
	.else
	NEW_FX 4, fx_used, FX_AT, FX_FAR, fx_link, fx_go, FX_SIZE
	.endif
; effect_three: three of kind A in direction 0, all at new_x, new_y: what three calls of effect_new leave. When the three lowest free places are neighbours, which they nearly always are,
; that is 500 cycles instead of 1,050. Changes A, X. Keeps Y and D
effect_three:
	sta fl_type
	phy
	jsl three_places
	ply
	bcs :+
	rts
:	.repeat 2
	lda fl_type
	ldx #0
	jsr effect_new
	.endrepeat
	lda fl_type
	ldx #0
	jmp effect_new
.segment "WALK"
; three_places: the work of effect_three. C = 1: nothing is done, the places are apart. Changes A, X, Y
three_places:
	.repeat 4, W
	ldx #2 * W
	lda f:FAR_OF fx_used + 2 * W
	eor #$FFFF
	bne @found
	.endrepeat
	.ifdef FRAME_CLOCK
	lda #3				; all 64 are there: each owes its number, as in fx_owes
	clc
	adc f:FAR_OF fx_owed
	sta f:FAR_OF fx_owed
	.endif
	clc				; all 64 are there
	rtl
@found:	sta fl_1			; the free ones
	dec a
	eor #$FFFF
	and fl_1
	cmp #$4000
	bcs @no				; the lowest of them is one of the last two of this word
	sta fl_dir
	asl a
	ora fl_dir
	asl a
	ora fl_dir			; and the two behind it
	pha
	and fl_1
	cmp 1,s
	bne @apart
	pla
	ora f:FAR_OF fx_used,x
	sta f:FAR_OF fx_used,x
	lda fl_dir
	and #$00FF
	beq @upper
	tay
	lda a:low_near - 1,y		; its number * 256
	and #$FF00
	bra @place
@upper:	lda fl_dir + 1
	and #$00FF
	tay
	lda a:low_near - 1,y
	and #$FF00
	ora #8 << 8
@place:	.assert FX_SIZE = 32, error
	lsr a
	lsr a
	lsr a
	sta fl_1
	txa
	xba				; 16 places for each word
	ora fl_1
	bra @put
@apart:	pla
	sec
@no:	rtl
@put:	tax
	.repeat 2, P
	.repeat 2, W
	lda new_x + 2 * W + (new_y - new_x) * P
	.repeat 3, K
	sta f:FX_FAR + f_x + (f_y - f_x) * P + 2 * W + K * FX_SIZE,x
	.endrepeat
	.endrepeat
	.endrepeat
	lda fl_type
	.repeat 3, K
	sta f:FX_FAR + f_type + K * FX_SIZE,x
	.endrepeat
	lda #0
	.assert FXA_FIRST = 0, error
	.repeat 3, K
	sta f:FX_FAR + f_dir + K * FX_SIZE,x
	sta f:FX_FAR + f_picture + K * FX_SIZE,x
	sta f:FX_FAR + f_xspeed + K * FX_SIZE,x
	sta f:FX_FAR + f_yspeed + K * FX_SIZE,x
	sta f:FX_FAR + f_timer + K * FX_SIZE,x
	.endrepeat
	sta f:FX_FAR + f_go,x		; the second one's and the third one's
	sta f:FX_FAR + f_go + FX_SIZE,x
	; Into the chain, behind the neighbour of the first one
	txa
	clc
	adc #FX_AT
	tay				; its address
	sta f:FX_FAR + f_prev + FX_SIZE,x
	adc #FX_SIZE
	sta f:FX_FAR + f_link,x
	sta f:FX_FAR + f_prev + 2 * FX_SIZE,x
	adc #FX_SIZE
	sta f:FX_FAR + f_link + FX_SIZE,x
	sta fl_dir			; the third one
	cpx #0
	beq @first
	lda f:FX_FAR + f_link - FX_SIZE,x
	sta f:FX_FAR + f_link + 2 * FX_SIZE,x
	sta fl_1
	lda f:FX_FAR + f_go - FX_SIZE,x
	sta f:FX_FAR + f_go + 2 * FX_SIZE,x
	pha
	lda #FXA_FIRST
	sta f:FX_FAR + f_go - FX_SIZE,x
	tya
	sta f:FX_FAR + f_link - FX_SIZE,x	; C = 1 since the cpx
	sbc #FX_SIZE
	bra @linked
@first:	lda f:FAR_OF fx_link
	sta f:FX_FAR + f_link + 2 * FX_SIZE,x
	sta fl_1
	lda f:FAR_OF fx_go
	sta f:FX_FAR + f_go + 2 * FX_SIZE,x
	pha
	tya
	sta f:FAR_OF fx_link
	lda #FXA_FIRST
	sta f:FAR_OF fx_go
@linked:
	sta f:FX_FAR + f_prev,x		; for the first one: 0
	pla				; is there one behind them?
	cmp #FXA_END * 2
	bcs :+
	lda fl_1
	sec
	sbc #FX_AT
	tax
	lda fl_dir
	sta f:FX_FAR + f_prev,x
:	clc
	rtl
.segment "ENGINE"
; trail_new: a trail of kind A (EFFECT_TRAIL_*), direction X, at new_x, new_y. Nothing happens when all 28 are there. Keeps Y and D. Changes A, X
trail_new:
	.ifdef PLACES_STAY
	jsr trail_holds			; it stands in the list of objects, too (objects/127_trail_place.inc)
	.endif
	NEW_FX 2, trails_used, TRAIL_AT, TRAIL_FAR, trail_link, trail_go, SLOT_SIZE

	.ifdef PLACES_STAY
trail_holds:
	; keeps A, X, Y, D, whether there is a place in the list or not
	pha
	phx
	phy
	sec
	sbc #EFFECT_TRAIL_2
	asl a
	pha
	lsr a
	adc #127			; C = 0
	ldy #LATE_PLACES
	jsr create_object
	bcs @none
	lda 1,s
	phx
	tax
	lda f:@steps,x
	plx
	sta f:RECORDS + r_timer,x
@none:	pla
	ply
	plx
	pla
	rts
@steps:	.word 3, 5, 6
	.endif

; effects_events: what the objects and the player wished for since the last step. The number of the event is the type, its first argument
; the direction
; What changes a weapon counts here as well, before the shots move: life that he lost, experience, missiles. Those events are taken out (EVENTS + 0 =
; 0); sounds and the rest stay for the frame. In and out D = 0. Changes everything else.
.ifdef CLOUDS_MOST
.import pool_settle, pool_behind	; src/pools
.import seeds_on
.endif
effects_events:
	pea 0				; not 0: he gained experience, and the status display has to say so
	ldx #0
@one:	cpx event_end
	bcs @all
	lda f:EVENTS,x
	cmp #EVENT_EFFECT
	bne @no_effect
	phx
	jsr place_of_event
	lda f:EVENTS + 12,x
	tay
	lda f:EVENTS + 2,x
	tyx
	jsr effect_new
	plx
	bra @next
@no_effect:
	cmp #EVENT_NUMBER
	bne @no_number
	phx
	lda f:EVENTS + 12,x		; the handle
	tay
	lda f:EVENTS + 2,x
	tyx
	jsr number_new
	plx
	bra @next
@no_number:
	cmp #EVENT_HURT			; life lost, experience, missiles: in the original it counts at once, so a shot of this step has the new level already
	bcc @next			; a sound
	cmp #EVENT_AMMO + 1
	bcs @next
	cmp #EVENT_DEATH
	beq @next
	phx
	asl a
	pha
	lda f:EVENTS + 2,x
	tay
	lda #0				; it is done: src/main/frame.s passes it by
	sta f:EVENTS,x
	tya
	plx
	jsr (.loword(@counts) - 2 * EVENT_HURT,x)
	plx
@next:	txa
	clc
	adc #EVENT_SIZE
	tax
	bra @one
@all:	pla
	beq @done
	jsl weapons_show
@done:	rts
@gains:	jsr weapon_exp_gain
	lda #1
	sta 5,s				; behind the return address and the event
	rts
@counts: .addr @hurt, @done, @gains, missiles_add	; from EVENT_HURT on
.assert EVENT_DEATH = EVENT_HURT + 1 && EVENT_EXP = EVENT_HURT + 2 && EVENT_AMMO = EVENT_HURT + 3, error
@hurt:	pha				; the life that he lost
	lda 5,s				; the event, behind the return address
	tax
	jsr place_of_event		; where it hit him: spikes do so before he moves
	lda 1,s
	jsr weapon_exp_lose
	pla
	eor #$FFFF
	inc a
	ldx #NUMBER_PLAYER
	jsr number_new			; ... rises from him as a number
	lda 3,s				; the event, behind the return address
	tax
	lda f:EVENTS + 14,x
	cmp #EVENT_DEATH
	bne @done
.ifdef CLOUDS_MOST			; the game with its pool
end_settled:				; however he dies, his clouds are there before the objects meet the map: they lie on the floor and beside the wall at once. X = the event
.ifdef FRAME_CLOCK
	phx
	jsr pool_behind			; when the walk of the small things still waits: now, for his clouds are to be new behind it
	plx
.endif
	lda #CLOUDS_MOST + 1		; pool_burst: these do not wait behind a long frame
	sta pool_allow
	jsr his_end
	jmp pool_settle
.endif
his_end:				; he died of it: a noise and a big cloud (0x419B0E, in the original at once: see death_early). X = the event
	jsr place_of_event
	lda #SOUND_DEATH
	jsr sound_new
	lda #DEATH_SPREAD
	ldx #DEATH_CLOUDS
	jmp smoke_right
; new_x, new_y = the place in the event at X. Changes A. Keeps X, Y
place_of_event:
	lda f:EVENTS + 4,x
	sta new_x
	lda f:EVENTS + 6,x
	sta new_x + 2
	lda f:EVENTS + 8,x
	sta new_y
	lda f:EVENTS + 10,x
	sta new_y + 2
	rts

; death_early: he was hurt (player_hurt) before the walk over the objects is at its end: by spikes, in his own step, or by the routine of an object that holds him. If he
; died of it his clouds have to be there now: in the original they act in this same step. Who dies later, by contact, has them from effects_events. D = 0. Changes A, X, Y
death_early:
	lda p_hp
	beq :+
	bpl @done
:	ldx event_end			; his event is the last one
	beq @done
	lda f:EVENTS - EVENT_SIZE + 14,x
	cmp #EVENT_DEATH
	bne @done
	lda #0				; effects_events passes it by
	sta f:EVENTS - EVENT_SIZE + 14,x
	txa
	sec
	sbc #EVENT_SIZE
	tax
	.ifdef CLOUDS_MOST
	bra end_settled
	.else
	bra his_end
	.endif
@done:	rts

; ---------------------------------------------------------------- one step
; trails_step: they are objects in the original, so they act before the shots make new ones. The window shows SHOT_BLOCK
trails_step:
	ldx a:trail_go
	lda a:trail_link
	tcd
	jmp (.loword(fx_acts),x)
; step_effects: all effects, in the order of their places. At 60 steps (not in the comparison build) first the random numbers
; that are owed. In and out D = 0; the window shows FX_BLOCK afterwards when there was one, else SHOT_BLOCK
step_effects:
	lda #SHOT_BLOCK
	sta BMAP
	.ifdef FRAME_CLOCK
	lda a:fx_owed
	beq :+
	stz a:fx_owed
	jsr seeds_on
:	.endif
	ldx a:fx_go
	cpx #FXA_END * 2
	beq :+
	ldy a:fx_link
	lda #FX_BLOCK
	sta BMAP
	tya
	tcd
	jmp (.loword(fx_acts),x)
:	rts
fx_end:
trails_end:
	lda #0
	tcd
	rts

; By FXA_* (effects.inc)
fx_acts:
	.word .loword(fx_first), .loword(fx_stands), .loword(fx_moves), .loword(fx_falls), .loword(fx_rises), .loword(fx_spins), .loword(fx_bumps)
	.word .loword(fx_stays), .loword(fx_push), .loword(fx_moves_x), .loword(fx_moves_y), .loword(fx_end), .loword(trails_end)

; pos (4 bytes) += speed, for a signed speed. Changes A
.macro FX_MOVE pos, speed
	.local @down, @done
	lda <speed
	bmi @down
	clc
	adc <pos
	sta <pos
	bcc @done
	inc <pos + 2
	bra @done
@down:	clc
	adc <pos
	sta <pos
	bcs @done
	dec <pos + 2
@done:
.endmacro
; Those that fly: fx_moves both ways, fx_moves_x and fx_moves_y only one; fx_falls gains f_timer more speed down in each step.
; Their pictures go on as in fx_stands
fx_moves_x:
	FX_MOVE f_x, f_xspeed
	jmp fx_stands
fx_falls:
	lda <f_yspeed
	clc
	adc <f_timer
	sta <f_yspeed
fx_moves:
	FX_MOVE f_x, f_xspeed
fx_moves_y:
	FX_MOVE f_y, f_yspeed
; Only pictures: f_steps steps for each, until none is left (f_left). 40 cycles
fx_stands:
	UNLESS_TICK fx_stays
stands:	dec <f_wait
	bne fx_stays
	lda <f_steps
	sta <f_wait
	inc <f_picture
	dec <f_left
	beq fx_gone
fx_stays:
	NEXT_FX

; It is gone: out of the chain. Its own link is still good for the step to the next one
fx_gone:
	jsr fx_unlink
	NEXT_FX
; fx_unlink: the record at D, effect or trail, gives its place back. Changes A, X, Y, fl_1
fx_unlink:
	tdc
	cmp #TRAIL_AT
	bcs @trail
	sec
	sbc #FX_AT
	tay				; 32 * its place
	ldx <f_prev
	beq @first_effect
	lda <f_link
	sta a:f_link,x
	lda <f_go
	sta a:f_go,x
	bra @effect_out
@first_effect:
	lda <f_link
	sta f:FAR_OF fx_link
	lda <f_go
	sta f:FAR_OF fx_go
@effect_out:
	jsr @behind
	ldx #0
	bra @bit
@trail:	sec
	sbc #TRAIL_AT
	lsr a
	.assert SLOT_SIZE = 2 * FX_SIZE, error
	tay
	ldx <f_prev
	beq @first_trail
	lda <f_link
	sta a:f_link,x
	lda <f_go
	sta a:f_go,x
	bra @trail_out
@first_trail:
	lda <f_link
	sta f:FAR_OF trail_link
	lda <f_go
	sta f:FAR_OF trail_go
@trail_out:
	jsr @behind
	ldx #trails_used - fx_used
@bit:	stx fl_1
	tya
	lsr a
	lsr a
	lsr a
	lsr a
	and #$001E
	tax
	lda a:bit_near,x
	eor #$FFFF
	pha
	tya
	xba
	and #$00FE			; 32 * place / 256 = place / 8: the byte
	clc
	adc fl_1
	tax
	pla
	and f:FAR_OF fx_used,x
	sta f:FAR_OF fx_used,x
	rts
@behind:
	lda <f_go
	cmp #FXA_END * 2
	bcs :+
	ldx <f_link
	lda <f_prev
	sta a:f_prev,x
:	rts

; What it does from the next step on: the entry stands in the one before it
.macro FX_ACT act
	ldy #(act) * 2
	jsr fx_set_act
.endmacro
fx_set_act:	; Y = act. Changes A, X
	ldx <f_prev
	beq :+
	tya
	sta a:f_go,x
	rts
:	tdc
	cmp #TRAIL_AT
	tya
	bcs :+
	sta f:FAR_OF fx_go
	rts
:	sta f:FAR_OF trail_go
	rts

; Words: f_left = steps they still rise, f_steps = steps they are here, f_wait = first picture, f_xspeed = 1: two pictures that change
fx_rises:
	lda <f_left
	beq :+
	dec <f_left
	FX_MOVE f_y, f_yspeed
:	UNLESS_TICK @done
	inc <f_timer
	lda <f_timer
	cmp <f_steps
	bcs @gone
	lsr a
	and <f_xspeed
	clc
	adc <f_wait
	sta <f_picture
@done:	NEXT_FX
@gone:	jmp fx_gone

; Effect 2, direction 1: three pictures around, 24 steps
fx_spins:
	UNLESS_TICK @done
	inc <f_timer
	lda <f_timer
	cmp #25
	bcs @gone
	lsr a
	tax
	lda a:thirds_near,x
	and #$00FF
	clc
	adc #PICTURE_SPIN
	sta <f_picture
@done:	NEXT_FX
@gone:	jmp fx_gone

; Effect 13: bits that fly off and slow down
fx_bumps:
	lda <f_dir
	bne @moves
	lda <f_xspeed
	jsr four_fifths
	sta <f_xspeed
	lda <f_yspeed
	jsr four_fifths
	sta <f_yspeed
@moves:	FX_MOVE f_x, f_xspeed
	FX_MOVE f_y, f_yspeed
	lda <f_dir
	cmp #5
	bne @counts
	lda <f_x
	sec
	sbc #V_800
	sta <f_x
	bcs @counts
	dec <f_x + 2
@counts:
	UNLESS_TICK @done
	inc <f_timer
	lda <f_timer
	cmp #21
	bcs @gone
	lsr a
	and #1
	clc
	adc #PICTURE_BUMP
	sta <f_picture
@done:	NEXT_FX
@gone:	jmp fx_gone
; four_fifths: A * 4 / 5, towards 0; at 60 steps a second what gives the same in a second. A up to $600 and down to -$600
four_fifths:
	cmp #$8000
	bcc @plus
	eor #$FFFF
	inc a
	jsr @plus
	eor #$FFFF
	inc a
	rts
@plus:
	.if STEPS = 50
	asl a
	asl a
	sta FACTOR_1
	lda #13108			; 65536 / 5, rounded up: exact up to 4 * $600
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 2
	.else
	sta FACTOR_1
	lda #27208			; 32768 * 0.8 ^ (50 / 60)
	sta FACTOR_2
	nop
	nop
	lda PRODUCT
	asl a
	lda PRODUCT + 2
	rol a
	.endif
	rts

; Effect 17: the word PUSH, 30 steps on, 10 off
fx_push:
	UNLESS_TICK @done
	lda <f_timer
	inc a
	cmp #40
	bcc :+
	lda #0
:	sta <f_timer
	ldx #PICTURE_PUSH
	cmp #30
	bcc :+
	ldx #0
:	stx <f_picture
@done:	NEXT_FX

; ---------------------------------------------------------------- the first step of each type
; f_wait, f_steps, f_left, f_picture from a table; then what is special
fx_first:
	lda <f_type
	asl a
	asl a
	asl a
	tax
	lda a:fx_table,x
	sta <f_wait
	sta <f_steps
	lda a:fx_table + 2,x
	sta <f_left
	lda a:fx_table + 4,x
	sta <f_picture
	lda a:fx_table + 6,x
	beq :+
	sta <f_steps
:	jmp (.loword(fx_kinds),x)

fx_kinds:	; rows of 8 bytes, as fx_table has them
	.repeat 21, N
	.word .loword(.ident(.sprintf("kind_%d", N))), 0, 0, 0
	.endrepeat

.macro RANDOM low, high
	ldx #.loword(low)
	ldy #.loword(high)
	jsr random_between
.endmacro
.if STEPS <> 50
.import per_step
.endif
.macro PER_STEP
	.if STEPS <> 50
	jsr per_step
	.endif
.endmacro
; Rises by `each` in each of `count` steps of the original
.macro RISES count, each
	.local @steps
	@steps = ((count) * STEPS + 25) / 50
	lda #@steps
	sta <f_left
	lda #.loword(-(count) * each / @steps)
	sta <f_yspeed
.endmacro
; Another first picture: `count` further for every other direction than 0
.macro OTHER_PICTURE count
	lda <f_dir
	beq :+
	lda <f_picture
	clc
	adc #count
	sta <f_picture
:
.endmacro

; 0, 8: a picture that stays as it is: nothing here ends it
kind_8:	OTHER_PICTURE 1
kind_0:
	FX_ACT FXA_STAYS
	NEXT_FX
; 1: drops and sparks
kind_1:	RANDOM -$400, $400
	PER_STEP
	sta <f_xspeed
	RANDOM -$400, 0
	PER_STEP
	sta <f_yspeed
	lda #A_40
	sta <f_timer
	OTHER_PICTURE 4
	FX_ACT FXA_FALLS
	jmp fx_falls
; 2: smoke, a shield, or something that turns
kind_2:	lda <f_dir
	beq @smoke
	dec a
	beq @spins
	dec a
	bne kind_0
	lda #3
	sta <f_wait
	sta <f_steps
	lda #PICTURE_SHIELD
	sta <f_picture
	bra stands_on
@smoke:	lda #.loword(-A_10)
	sta <f_timer
	FX_ACT FXA_FALLS
	jmp fx_falls
@spins:	FX_ACT FXA_SPINS
	jmp fx_spins
; 18: the trail of the Machine Gun, three pictures level and three upright; 4, 6: three for each of three directions; 3, 12, 14, 15: only pictures
kind_18:
	OTHER_PICTURE 3
	bra stands_on
kind_4:
kind_6:	jsr three_each
kind_3:
kind_12:
kind_14:
kind_15:
stands_on:
	FX_ACT FXA_STANDS
	jmp fx_stands
; 19: the trail of the Machine Gun's level 3
kind_19:				; five for each direction
	lda <f_dir
	asl a
	asl a
	adc <f_dir
	adc <f_picture
	sta <f_picture
	bra stands_on
; 20: the trail of Snake and Fireball: it rises
kind_20:
	jsr three_each
	lda #.loword(-V_200)
	sta <f_yspeed
moves_on_y:
	FX_ACT FXA_MOVES_Y
	jmp fx_moves_y
; three_each: the first of three pictures for its direction
three_each:
	lda <f_dir
	asl a
	adc <f_dir
	adc <f_picture
	sta <f_picture
	rts
; 5: he sleeps
kind_5:	lda #V_80
	sta <f_xspeed
	lda #.loword(-V_80)
	sta <f_yspeed
moves_on:
	FX_ACT FXA_MOVES
	jmp fx_moves
; 7: smoke of the Booster and of missiles: 0 left, 1 up, 2 right, 3 down
kind_7:	lda <f_dir
	cmp #4
	bcs moves_on			; not at all
	asl a
	asl a
	tax
	lda a:fx_ways,x
	sta <f_xspeed
	lda a:fx_ways + 2,x
	sta <f_yspeed
	bne moves_on_y
	FX_ACT FXA_MOVES_X
	jmp fx_moves_x
; 9, 10, 16: something to read
kind_9:	RISES 4, 4 * PIXEL
	lda <f_dir
	beq :+
	inc <f_wait
:	bra rises_on
kind_10:
	lda <f_dir
	beq @level_up
	inc <f_wait
	inc <f_wait
	RISES 19, 1 * PIXEL
	bra rises_blinking
@level_up:
	RISES 19, 2 * PIXEL
	bra rises_blinking
kind_16:
	RISES 9, 2 * PIXEL
rises_blinking:
	lda #1
	sta <f_xspeed
rises_on:
	FX_ACT FXA_RISES
	jmp fx_rises
; 11: a hit. In any direction
kind_11:
	jsr random_next			; random(0, 255): the rest of 256
	and #$00FF
	pha
	ldx #V_400
	stx w_1
	jsr cosine_times
	sta <f_xspeed
	pla
	jsr sine_times
	sta <f_yspeed
	jmp moves_on
; 13: a bump, as of his head at a ceiling: bits that fly apart (direction 0), or straight up (1)
kind_13:
	lda <f_dir
	bne @no_spray
	RANDOM -$600, $600
	PER_STEP
	sta <f_xspeed
	RANDOM -$200, $200
	PER_STEP
	sta <f_yspeed
	bra @go
@no_spray:
	dec a
	bne @go
	RANDOM 1, 3
	eor #$FFFF
	inc a
	xba
	and #$FF00
	asl a
	PER_STEP
	sta <f_yspeed
@go:	FX_ACT FXA_BUMPS
	jmp fx_bumps
; 17: the word PUSH
kind_17:
	FX_ACT FXA_PUSH
	jmp fx_push

.segment "NEAR_DATA"
.macro FX_ROW steps, pictures, picture
	.word steps, pictures, picture, 0
.endmacro
fx_table:	; steps for each picture, pictures, the first one. For words: the picture, 0, 0, steps they are here behind it
	FX_ROW 0, 0, 0
	FX_ROW 6, 4, PICTURE_SPARK
	FX_ROW 6, 4, PICTURE_SMOKE
	FX_ROW 3, 4, PICTURE_RING
	FX_ROW 2, 3, PICTURE_STAR
	FX_ROW 5, 7, PICTURE_ZZZ
	FX_ROW 2, 3, PICTURE_STAR
	FX_ROW 2, 7, PICTURE_BOOSTER
	FX_ROW 1, 1, PICTURE_DROWNED
	.word PICTURE_QUESTION, 0, 0, 32
	.word PICTURE_LEVEL, 0, 0, 80
	FX_ROW 3, 7, PICTURE_HIT
	FX_ROW 3, 2, PICTURE_FLASH
	FX_ROW 1, 1, 0
	FX_ROW 2, 5, PICTURE_BURST
	FX_ROW 3, 4, PICTURE_POP
	.word PICTURE_EMPTY, 0, 0, 40
	FX_ROW 1, 1, 0
	FX_ROW 1, 3, PICTURE_GUN_2
	FX_ROW 1, 5, PICTURE_GUN_3
	FX_ROW 2, 3, PICTURE_SNAKE
.assert * - fx_table = 21 * 8, error
; Speed in x and y of effect 7, for its directions 0 to 3
fx_ways:
	.word .loword(-V_400), 0, 0, .loword(-V_400), V_400, 0, 0, V_400
; n -> its remainder by 3: which picture of fx_spins
thirds_near:
	.byte 0, 1, 2, 0, 1, 2, 0, 1, 2, 0, 1, 2, 0
