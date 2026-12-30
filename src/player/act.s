; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Quote's usual movement: walking, jumping, both boosters, currents, weight. 0x4156C0. Assembled twice, with WET = 0 on land and 1
; in water, because nearly every number is another one there. The order is the original's.
; SA-1, A and X 16 bits, D = PLAYER_PAGE, DB = 0. step_player jumps here; keys and taps are set. A, X and Y are lost.
; The usual way costs least: on flat ground and in the air only his weight changes his speed down, and one question at `to_look` says whether that
; is so. All that is rare stands behind `long_way`.
.include "engine.inc"
.include "player.inc"
.include "numbers.inc"
.include "moves.inc"
.import boost_begin, boost_check, boost_1, boost_2, looks_down, currents, stick_to_slope, on_spikes, splash, follow_here
.segment "ENGINE"

.if WET
LIMIT		= S_2FF
GRAVITY		= G_28
GRAVITY_HELD	= G_10
JUMP		= S_280
ACT_WALK	= WALK_WET
ACT_LIMIT	= WALK_LIMIT_WET
ACT_LIMIT_AIR	= WALK_LIMIT_AIR_WET
WALK_AIR	= G_10
ACT_SLOWS	= SLOWS_WET
ACT_STILL	= STANDSTILL_WET
.else
LIMIT		= S_5FF
GRAVITY		= G_50
GRAVITY_HELD	= G_20
JUMP		= S_500
ACT_WALK	= WALK
ACT_LIMIT	= WALK_LIMIT
ACT_LIMIT_AIR	= WALK_LIMIT_AIR
WALK_AIR	= G_20
ACT_SLOWS	= SLOWS
ACT_STILL	= STANDSTILL
.endif

; What a tenth of the change of his speed adds to his way
GRAVITY_MORE	= GRAVITY * (MIDSTEP / 2) / 32768
HELD_MORE	= GRAVITY_HELD * (MIDSTEP / 2) / 32768

; WALK_BY amount, limit: the arrows. He turns, and gets faster only below the limit, which cuts nothing: he may end above it.
.macro WALK_BY amount, limit
	.local right, faster_left, done
	lda <keys
	bit #PAD_LEFT
	beq right
	lda #DIR_LEFT
	sta <p_dir
	lda <q_xs
	bpl faster_left
	cmp #.loword(1 - (limit))
	bcc done
faster_left:
	sec
	sbc #(amount)
	sta <q_xs
	bra done
right:
	bit #PAD_RIGHT
	beq done
	stz <p_dir			; DIR_RIGHT
	lda <q_xs
	bmi :+
	cmp #(limit)
	bcs done
:	clc
	adc #(amount)
	sta <q_xs
done:
.endmacro

; act_dry, act_wet: his step from the buttons to his new place, on land and in water.
; In:      D = PLAYER_PAGE, keys, taps, p_touch, p_equipment.
; Out:     D = 0. His place and speeds, p_dir, look_x, look_y, boost_way, boost_fuel.
; Changes: A, X, Y; rx, ry, bx, by with a splash or a booster; t_* and new_* with a splash; on spikes also what on_spikes changes.
.if WET
.export act_wet
act_wet:
.else
.export act_dry
act_dry:
.endif
	lda <p_touch
	and #TOUCH_STAND
	bne :+
	jmp in_air
:
; ---- On the ground ----
	lda <p_equipment
	bit #EQUIP_BOOSTER1 | EQUIP_BOOSTER2
	beq :+
	stz <boost_way			; the ground fills his booster again
	lda #T_50
	sta <boost_fuel
:	lda <keys
	cmp #PAD_DOWN
	bne walks
	jsr looks_down			; he stands; fresh, he asks what is there
	bra friction
walks:
	WALK_BY ACT_WALK, ACT_LIMIT
friction:
	; the ground slows him down, but not while a fan or the Core blows
	lda <p_wind
	bne slowed
	lda <q_xs
	beq slowed
	bmi slows_left
	sec
	sbc #ACT_SLOWS
	bcs :+
	lda #0
:	sta <q_xs
	bra slowed
slows_left:
	clc
	adc #ACT_SLOWS
	bmi :+
	lda #0
:	sta <q_xs
slowed:
	; A jump. In a current that goes up he cannot jump
	lda <taps
	bpl to_gravity
	.assert PAD_JUMP = $8000, error, "the tests need jump at the highest bit"
	lda <p_touch
	and #TOUCH_CURRENT_UP
	bne to_gravity
	lda #.loword(-JUMP)
	sta <q_ys
	.if MIDSTEP
	sta <ys_before
	.endif
	lda #SOUND_JUMP
	jsr sound_new
to_gravity:
	jmp to_look

; ---- In the air ----
in_air:
	lda <p_equipment
	bit #EQUIP_BOOSTER1 | EQUIP_BOOSTER2
	bne may_boost
	WALK_BY WALK_AIR, ACT_LIMIT_AIR
	jmp to_look
may_boost:
	; he wears a booster: jump pressed in the air begins to use its fuel
	lda <taps
	bpl :+
	lda <boost_fuel
	beq :+
	jsr boost_begin
:	WALK_BY WALK_AIR, ACT_LIMIT_AIR
	lda <boost_way
	beq to_look
	jsr boost_check			; does it end?

to_look:
	; the camera looks ahead of him. Then: is there anything but his weight?
	LOOK
	lda <p_touch
	and #TOUCH_RARE
	ora <p_odd
	ora <boost_way
	beq usual_way
	jmp long_way

; ---- The usual way: gravity alone changes ys, so what a tenth of its change adds to the way is known, and ys_before, the
; speed that the step began with, is written only where somebody reads it: here at the limit and in water, and in the long way ----
usual_way:
	lda <q_ys
.if WET
	.if MIDSTEP
	sta <ys_before
	.endif
	bpl falls
	bit <keys
	bpl falls
	clc
	adc #GRAVITY_HELD
	jmp limits			; he may come from the land with more speed than the water allows
falls:	clc
	adc #GRAVITY
	jmp limits
.else
	beq stood
	bpl falls
	jmp rises
falls:	clc
	adc #GRAVITY
	cmp #LIMIT + 1
	bcc :+
	jmp fastest
:	FALL_BY GRAVITY_MORE, 1
	bra sideways
stood:	; from 0 on: always the same way
	lda #GRAVITY
	sta <q_ys
	lda <p_sy
	clc
	adc #.loword((GRAVITY + GRAVITY_MORE) * SPREAD)
	sta <p_sy
	lda <p_y
	adc #.hiword((GRAVITY + GRAVITY_MORE) * SPREAD)
	sta <p_y
	bcc :+
	inc <p_y + 2
:	lda #GRAVITY >> TO_UNIT
	sta <p_yspeed
	sta <k_ys
sideways:
	stz <p_splashed
	MOVE_SIDEWAYS ACT_STILL
	END_OF_STEP

fastest:
	.if MIDSTEP
	ldx <q_ys			; still his speed before this step
	stx <ys_before
	.endif
	lda #LIMIT
	sta <q_ys
	MOVE_UP_DOWN
	jmp sideways
rises:	bit <keys			; jump held: he has less weight, so the jump goes higher
	bmi held
	clc
	adc #GRAVITY
	FALL_BY GRAVITY_MORE, 0
	jmp sideways
held:	clc
	adc #GRAVITY_HELD
	FALL_BY HELD_MORE, 0
	jmp sideways
.endif

; ---- With currents, slopes, spikes, a boost, or after a push ----
long_way:
	stz <p_odd
	.if MIDSTEP
	lda <q_ys			; a jump or a boost that began in this step is no change of speed for the way
	sta <ys_before
	.endif
	lda <p_flags			; an arrow, a jump or a shot ends his look at something
	and #PLAYER_ASKS
	beq @no_look
	lda <p_away			; 0: a script has ended it
	beq :+
	lda <keys
	bit #PAD_LEFT | PAD_RIGHT | PAD_UP | PAD_JUMP | PAD_FIRE
	bne :+
	inc <p_odd
	bra @no_look
:	lda #PLAYER_ASKS
	trb <p_flags
@no_look:
	lda <boost_way			; a boost uses its fuel
	beq :+
	lda <boost_fuel
	beq :+
	dec <boost_fuel
:	lda <p_touch
	and #TOUCH_CURRENTS
	beq :+
	jsr currents
:	lda <boost_way
	beq no_boost
	lda <p_equipment
	bit #EQUIP_BOOSTER2
	beq booster_1
	jsr boost_2
	bra moved
booster_1:
	; Booster 0.8 does nothing in a current that goes up, nor when he rises with $400 already
	lda <p_touch
	bit #TOUCH_CURRENT_UP
	bne plain
	lda <q_ys
	bpl :+
	cmp #.loword(1 - S_400)
	bcc no_boost
:	jsr boost_1
	bra moved
no_boost:
	; his weight: less while he rises with jump held, but not in a current that goes up
	lda <p_touch
	bit #TOUCH_CURRENT_UP
	bne plain
	lda <q_ys
	bpl plain
	bit <keys
	bpl plain
	clc
	adc #GRAVITY_HELD
	bra :+
plain:	lda <q_ys
	clc
	adc #GRAVITY
:	sta <q_ys
moved:
	lda <taps
	bmi :+				; he jumps off
	jsr stick_to_slope
:
.if WET
	lda <p_touch			; a current may carry him faster than the water lets him go else
	and #TOUCH_CURRENTS
	beq :+
	LIMIT_BOTH S_5FF
	bra limited
:	lda <q_ys
limits:	sta <q_ys
	LIMIT_BOTH LIMIT
limited:
	lda <p_splashed
	bne :+
	jsr splash
:
.else
	LIMIT_BOTH LIMIT
.endif
	lda <p_touch
	bit #TOUCH_SPIKES
	beq :+
	jsr on_spikes
:
	MOVE_UP_DOWN
.if WET
	MOVE_SIDEWAYS ACT_STILL
	END_OF_STEP
.else
	jmp sideways
.endif
