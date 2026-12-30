; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Quote's step: what counts down, his air, the buttons, then his usual movement (act.s) or floating without weight. And what act.s needs seldom:
; currents, slopes, spikes, the splash and both boosters. The original's 0x4168C0, 0x4156C0, 0x416470.
; SA-1, A and X 16 bits, DB = 0. step_player is entered with D = 0; all others here run with D = PLAYER_PAGE. A, X and Y are lost unless a line says
; otherwise.
.include "engine.inc"
.include "player.inc"
.include "numbers.inc"
.include "moves.inc"
.import act_dry, act_wet
.export boost_begin, boost_check, boost_1, boost_2, looks_down, currents, stick_to_slope, on_spikes, splash, follow_here
.segment "ENGINE"

AIR_FULL	= T_1000
FLAG_DROWNED	= 4000			; set: another script comes when he runs out of air
SCRIPT_DROWNED	= 41
SCRIPT_DROWNED_2 = 1100

; ---------------------------------------------------------------- his step

; step_player: Quote's own part of a step, the first thing in it. He counts down how long he cannot be hurt, breathes, looks at the buttons and
; moves by his speed. What stops him comes behind the objects' step: step_player_walls. 0x4168C0.
; In:      D = 0. p_touch = what he touched in the step before; pad_held, pad_pressed; p_flags, p_unit, game_flags; p_xspeed and p_yspeed, which
;          others may have changed.
; Out:     D = 0. His new place and speeds, keys, p_up, p_down, look_x, look_y.
; Changes: A, X, Y, and what the sounds, effects, droplets and scripts take that he asks for: new_*, t_*, rx, ry, bx, by.
step_player:
	lda #PLAYER_PAGE
	tcd
	lda <p_flags
	and #PLAYER_ALIVE | PLAYER_HIDDEN | PLAYER_WIND
	cmp #PLAYER_ALIVE
	beq usual
	jmp unusual
; The way of nearly every step: he lives, he is not hidden and nothing blows at him
usual:
	lda <p_invincible		; as long as he blinks the number of his experience waits
	beq :+
	dec <p_invincible
	bra @counted
:	lda <p_exp_shown
	beq @counted
	jsr show_experience
@counted:
	lda <p_unit
	beq :+
	jmp other_unit
:	stz <p_question
	; Somebody else has changed his speed: the finer one follows
	lda <p_xspeed
	cmp <k_xs
	beq :+
	jsr pushed_x
:	lda <p_yspeed
	cmp <k_ys
	beq :+
	jsr pushed_y
:
.if MIDSTEP
	lda <q_xs
	sta <xs_before			; ys_before: act.s writes it where it is read
.endif
	lda <game_flags
	bit #GAME_CONTROL
	beq no_control
	bit #GAME_SCRIPT
	bne @breathed
	lda <p_touch			; air: only in water, or as long as the status line still shows it
	bit #TOUCH_WATER
	bne @under
	lda <p_air_shown
	beq @breathed
@under:	jsr breathe
@breathed:
	ldx a:pad_held
	stx <keys
	lda a:pad_pressed
	sta <taps
	txa
	and #PAD_UP
	sta <p_up
	txa
	and #PAD_DOWN			; on the floor down does not look down, it asks what is there: looks_down
	ldx <p_touch
	bpl :+				; TOUCH_FLOOR
	lda #0
:	sta <p_down
	txa
act:
	; A = p_touch. In water nearly every number is another one, so act.s is there twice
	and #TOUCH_WATER
	bne :+
	jmp act_dry			; they end with D = 0
:	jmp act_wet
; A script holds him: no button counts and a boost is over, but weight, water and slopes go on
no_control:
	stz <keys
	stz <taps
	stz <boost_way
	lda <p_touch
	bra act

; Dead, hidden, or in the wind of a fan or of the Core
unusual:
	bit #PLAYER_ALIVE
	beq gone
	bit #PLAYER_HIDDEN
	bne hidden
	lda #PLAYER_WIND
	trb <p_flags
	sta <p_wind
	jsr usual
	stz PLAYER_PAGE + <p_wind	; D is 0 again
	rts
; Hidden by a script: he does not move, but the time in which he cannot be hurt, his number and his air go on
hidden:
	lda #PLAYER_WIND
	trb <p_flags
	lda <p_invincible
	beq :+
	dec <p_invincible
	bra @counted
:	lda <p_exp_shown
	beq @counted
	jsr show_experience
@counted:
	lda <p_unit
	bne other_unit
	lda <game_flags			; he breathes all the same
	and #GAME_CONTROL | GAME_SCRIPT
	cmp #GAME_CONTROL
	bne gone
	jsr breathe
gone:					; his picture still follows the buttons
	stz <keys
	lda <game_flags
	bit #GAME_CONTROL
	beq :+
	lda a:pad_held
	sta <keys
:	lda #0
	tcd
	rts

; p_unit is not 0: 1 = without weight, he floats; anything else = he stands still, whatever happens
other_unit:
	cmp #1
	bne gone
	jsr floats
	bra gone

; show_experience: the experience that he was given and nobody has seen yet goes out as one rising number.
; In:      D = PLAYER_PAGE, p_exp_shown = how much.
; Out:     p_exp_shown = 0, also when no event was free for the number.
; Changes: A, X, Y.
show_experience:
	lda #EVENT_NUMBER
	ldy <p_exp_shown
	jsr event_here
	bcs :+
	lda #NUMBER_PLAYER		; whose number it is
	sta f:EVENTS + 12,x
:
	stz <p_exp_shown
	rts

; pushed_x, pushed_y: somebody else has changed his speed, so the finer one is made anew from p_xspeed, p_yspeed. What moves him himself adds up to
; $D8 before it cuts to $5FF, and 8 * $1000 would not fit: so more than $700 is cut to that here. The original pushes him to $C00 (the blocks that
; fall in the Seal Chamber): with $7FF here, his weight would make that a leap upwards for one step.
; In:      D = PLAYER_PAGE.
; Out:     q_xs and k_xs, or q_ys and k_ys. p_odd = 1: this step takes the long way (act.s).
; Changes: A, X.
PUSHED_MOST	= $7000 >> TO_UNIT
.macro PUSHED speed, fine, kept
	.local cut, inside
	lda speed
	sta kept
	clc
	adc #PUSHED_MOST
	cmp #2 * PUSHED_MOST + 1
	bcc inside
	lda #.loword(-PUSHED_MOST)
	ldx speed
	bmi cut
	lda #PUSHED_MOST
cut:	clc
	adc #PUSHED_MOST
inside:	sec
	sbc #PUSHED_MOST
	.repeat TO_UNIT
	asl a
	.endrepeat
	sta fine
	lda #1
	sta <p_odd
	rts
.endmacro
pushed_x:
	PUSHED p_xspeed, q_xs, k_xs
pushed_y:
	PUSHED p_yspeed, q_ys, k_ys

; event_here: an event where he is. The number behind the place (EVENTS + 12) is the caller's: the direction of an effect.
; In:      A = kind, EVENT_*; Y = number; D = PLAYER_PAGE.
; Out:     X = its place in EVENTS; carry set = there is no room, nothing was written.
; Changes: A.
event_here:
	jsr event_new
	bcs @done
	lda <p_x
	sta f:EVENTS + 4,x
	lda <p_x + 2
	sta f:EVENTS + 6,x
	lda <p_y
	sta f:EVENTS + 8,x
	lda <p_y + 2
	sta f:EVENTS + 10,x
	clc
@done:	rts

; EFFECT_AT number, x in pixels, y in pixels, direction: an effect beside him. Changes A, X, Y, bx, by.
.macro EFFECT_AT number, dx, dy, direction
	lda #.loword((dx) * PIXEL)
	sta <bx
	lda #.loword((dy) * PIXEL)
	sta <by
	lda #direction
	ldy #number
	jsr effect_beside
.endmacro
; effect_beside: the same with bx, by = how far from his middle, 1/512 pixel, A = direction (FX_*), Y = number. Without a free event nothing
; happens. Changes A, X.
effect_beside:
	pha
	lda #EVENT_EFFECT
	jsr event_here
	bcs @done
	lda <bx
	bpl :+
	lda f:EVENTS + 6,x		; signs: the upper halves first
	dec a
	sta f:EVENTS + 6,x
	lda <bx
:	clc
	adc f:EVENTS + 4,x
	sta f:EVENTS + 4,x
	lda f:EVENTS + 6,x
	adc #0
	sta f:EVENTS + 6,x
	lda <by
	bpl :+
	lda f:EVENTS + 10,x
	dec a
	sta f:EVENTS + 10,x
	lda <by
:	clc
	adc f:EVENTS + 8,x
	sta f:EVENTS + 8,x
	lda f:EVENTS + 10,x
	adc #0
	sta f:EVENTS + 10,x
	lda 1,s
	sta f:EVENTS + 12,x
@done:	pla
	rts

; breathe: one step of his air. Out of the water, or with the Air Tank, he has all of it. Under water it gets less, and when it is gone he drowns:
; script 41, and an effect shows him drowned. With flag 4000 set he lives, and script 1100 comes instead. 0x416990.
; In:      D = PLAYER_PAGE, p_touch, p_equipment.
; Out:     p_air, and p_air_shown = for how many steps the status line still shows it. PLAYER_ALIVE is gone from p_flags when he has drowned.
; Changes: A, X, Y.
breathe:
	lda <p_equipment
	bit #EQUIP_AIR_TANK
	beq :+
	lda #AIR_FULL
	sta <p_air
	stz <p_air_shown
	rts
:	lda <p_touch
	bit #TOUCH_WATER
	bne @under
	lda #AIR_FULL
	sta <p_air
	lda <p_air_shown
	beq :+
	dec <p_air_shown
:	rts
@under:
	dec <p_air
	beq @none
	bmi @none
@show:	lda #T_60
	sta <p_air_shown
	rts
@none:
	phd
	lda #$3000
	tcd
	lda #FLAG_DROWNED
	jsl flag_test
	tax				; pld changes the flags
	pld
	txa
	beq @drowns
	lda #SCRIPT_DROWNED_2
	jsr script_start
	bra @show
@drowns:
	lda #SCRIPT_DROWNED
	jsr script_start
	lda #EVENT_EFFECT
	ldy #EFFECT_DROWNED
	jsr event_here
	bcs :+
	lda <p_dir
	eor #DIR_LEFT
	asl a				; FX_LEFT or FX_RIGHT
	sta f:EVENTS + 12,x
:
	lda #PLAYER_ALIVE
	trb <p_flags
	bra @show

; ---------------------------------------------------------------- parts of act.s that are rare

; looks_down: down alone is held on the ground. Pressed just now, he turns to what is there, unless he does so already or a script runs.
; In:      A = keys = PAD_DOWN, D = PLAYER_PAGE.
; Out:     PLAYER_ASKS in p_flags, which the contact with the objects answers; p_question, p_away and p_odd are not 0.
; Changes: A.
looks_down:
	cmp <taps			; A = keys = PAD_DOWN
	bne @done
	lda <p_flags
	bit #PLAYER_ASKS
	bne @done
	lda <game_flags
	bit #GAME_SCRIPT
	bne @done
	lda #PLAYER_ASKS
	tsb <p_flags
	sta <p_question
	sta <p_away
	sta <p_odd			; the long way looks after PLAYER_ASKS
@done:	rts

; currents: each of the four currents that he touches changes his speed: left, up, right, down.
; In:      D = PLAYER_PAGE, p_touch.
; Out:     q_xs, q_ys.
; Changes: A.
currents:
	lda <p_touch
	bit #TOUCH_CURRENT
	beq :+
	lda <q_xs
	sec
	sbc #G_88
	sta <q_xs
	lda <p_touch
:	bit #TOUCH_CURRENT_UP
	beq :+
	lda <q_ys
	sec
	sbc #G_80
	sta <q_ys
	lda <p_touch
:	bit #4 * TOUCH_CURRENT
	beq :+
	lda <q_xs
	clc
	adc #G_88
	sta <q_xs
	lda <p_touch
:	bit #8 * TOUCH_CURRENT
	beq :+
	lda <q_ys
	clc
	adc #G_55
	sta <q_ys
:	rts

; stick_to_slope: down a slope his speed goes down as fast as sideways, so he stays on it; and where the floor begins to fall he gets $400 down at
; once.
; In:      D = PLAYER_PAGE, p_touch, q_xs.
; Out:     q_ys, and at 60 steps ys_before, p_yspeed and k_ys with it.
; Changes: A.
stick_to_slope:
	lda <p_touch
	bit #TOUCH_SLOPE_L | TOUCH_SLOPE_R | TOUCH_54 | TOUCH_55 | TOUCH_56 | TOUCH_57
	bne :+
	rts
:	bit #TOUCH_SLOPE_L
	beq :+
	lda <q_xs
	bpl :+
	eor #$FFFF
	inc a
	jsr @set
:	lda <p_touch
	bit #TOUCH_SLOPE_R
	beq :+
	lda <q_xs
	beq :+
	bmi :+
	jsr @set
:	lda <p_touch
	bpl @done			; TOUCH_FLOOR
	bit #TOUCH_57
	beq :+
	lda <q_xs
	bmi @down
	lda <p_touch
:	bit #TOUCH_54
	beq :+
	lda <q_xs
	beq :+
	bpl @down
:	lda <p_touch
	and #TOUCH_55 | TOUCH_56
	cmp #TOUCH_55 | TOUCH_56
	bne @done
@down:	lda #S_400
.if MIDSTEP
	sta <q_ys
	sta <ys_before
	lda #S_400 >> TO_UNIT
	sta <p_yspeed
	sta <k_ys
	rts
.endif
@set:	sta <q_ys
.if MIDSTEP
	sta <ys_before
	EXPORT q_ys, p_yspeed, k_ys
.endif
@done:	rts

; on_spikes: he touches spikes: 10 of his life, and he is thrown up. Nothing happens while he cannot be hurt. Should he die of it, the smoke of his
; death has to come in this step: death_early.
; In:      D = PLAYER_PAGE.
; Changes: A, X, Y, his speed up, and what player_hurt and death_early change.
on_spikes:
	lda <p_invincible
	bne :+
	lda #10
	jsr player_hurt
	phd
	pea 0
	pld
	jsr death_early
	pld
	SET_YS -S_400
:	rts

; splash: he has come into the water. 8 droplets and a sound, when he falls into it faster than $200 or goes faster than that sideways. p_splashed
; says that this water has had its splash.
; In:      D = PLAYER_PAGE, p_touch, q_xs, q_ys.
; Changes: A, X, Y, rx, ry, bx, by, new_*, t_*.
splash:
	inc <p_splashed
	stz <rx			; what the droplets have less of his speed upwards
	lda <p_touch
	bmi @side
	lda <q_ys
	bmi @side
	cmp #S_200 + 1
	bcc @side
	lsr a
	.repeat TO_UNIT
	lsr a
	.endrepeat
	sta <rx
	bra @drops
@side:
	lda <q_xs
	clc
	adc #S_200
	cmp #2 * S_200 + 1
	bcs @drops
	rts
@drops:
	lda <q_xs			; ry: they take his speed sideways with them
	ASR TO_UNIT
	sta <ry
	ldx #DIR_LEFT
	lda <p_touch
	bit #TOUCH_SPIKES
	beq :+
	lda <p_wet			; only true together with TOUCH_SPIKES
	beq :+
	ldx #DIR_RIGHT			; from spikes under water: other droplets
:	stx <bx
	lda #8
	sta <by
@drop:
	; each begins up to 8 pixels beside him and flies apart by chance. The order of the three random numbers is the original's
	ldx #.loword(-8)
	ldy #8
	jsr random_between
	.repeat UNIT_SHIFT
	asl a
	.endrepeat			; at most 4 K
	ldx #0
	cmp #$8000
	bcc :+
	dex
:	clc
	adc <p_x
	sta new_x
	txa
	adc <p_x + 2
	sta new_x + 2
	lda <p_y
	sta new_y
	lda <p_y + 2
	sta new_y + 2
	ldx #.loword(-U_200)
	ldy #U_80
	jsr random_between
	sec
	sbc <rx
	sta new_yspeed
	ldx #.loword(-U_200)
	ldy #U_200
	jsr random_between
	clc
	adc <ry
	sta new_xspeed
	stz new_parent
	lda <bx
	sta new_dir
	lda #TYPE_WATER_DROP
	ldy #0
	jsr create_object
	dec <by
	bne @drop
	lda #SOUND_SPLASH
	jmp sound_new

; ---------------------------------------------------------------- the boosters

; boost_begin: jump pressed in the air, with fuel. Booster 0.8 halves the speed with which he falls, when that is more than $100, and lifts him from
; now on. Booster 2.0 gives him $5FF at once to where the arrow points, up when none is held.
; In:      D = PLAYER_PAGE, keys, p_equipment.
; Out:     boost_way: 1 = Booster 0.8, or sideways with 2.0; 2 up; 3 down. His speeds.
; Changes: A.
boost_begin:
	lda <p_equipment
	bit #EQUIP_BOOSTER1
	beq @booster_2
	lda #1
	sta <boost_way
	lda <q_ys
	bmi @booster_2
	cmp #S_100 + 1
	bcc @booster_2
	lsr a
.if STEPS = 50
	and #.loword(-FINE)		; the original's numbers have no more places
.endif
	sta <q_ys
.if MIDSTEP
	sta <ys_before
.endif
@booster_2:
	lda <p_equipment
	bit #EQUIP_BOOSTER2
	beq @done
	lda <keys
	bit #PAD_UP
	bne @up
	bit #PAD_LEFT
	beq :+
	SET_XS -S_5FF
	bra @side
:	bit #PAD_RIGHT
	beq :+
	SET_XS S_5FF
@side:	SET_YS 0
	lda #1
	bra @way
:	bit #PAD_DOWN
	beq @up
	SET_XS 0
	SET_YS S_5FF
	lda #3
	bra @way
@up:	SET_XS 0
	SET_YS -S_5FF
	lda #2
@way:	sta <boost_way
@done:	rts

; boost_check: the boost ends when jump is let go or the fuel is gone. Booster 2.0 then leaves him half of the speed that it gave him sideways or
; up; down it leaves him all.
; In:      D = PLAYER_PAGE, boost_way not 0.
; Out:     boost_way = 0 when it has ended.
; Changes: A, his speeds.
boost_check:
	bit <keys
	bpl check_ends
	lda <boost_fuel
	beq check_ends
	rts
check_ends:
	lda <p_equipment
	bit #EQUIP_BOOSTER2
	beq check_off
	lda <boost_way
	cmp #1
	bne :+
	HALF_OF q_xs, xs_before, p_xspeed, k_xs
	bra check_off
:	cmp #2
	bne check_off
	HALF_OF q_ys, ys_before, p_yspeed, k_ys
check_off:	stz <boost_way
	rts

; boost_2: Booster 2.0 pushes for one step: $20 more speed to the side where he looks, or up. Against a wall it lets him rise. Down he only keeps
; his speed. 0x415D09 to 0x415E9E.
; In:      D = PLAYER_PAGE, boost_way not 0, boost_fuel.
; Out:     his speeds, smoke and sound.
; Changes: A, X, Y, bx, by.
boost_2:
	lda <boost_way
	cmp #1
	beq :+
	jmp boost_2_not_side
:	lda <p_touch
	bit #TOUCH_LEFT | TOUCH_RIGHT
	beq :+
	SET_YS -S_100
:	lda <p_dir
	bne :+
	jmp boost_2_right
:	lda <q_xs
	sec
	sbc #G_20
	sta <q_xs
	jsr puffs
	bcc no_puff
	EFFECT_AT EFFECT_SMOKE, 2, 2, FX_RIGHT
	bra puff_sound
boost_2_right:
	lda <q_xs
	clc
	adc #G_20
	sta <q_xs
	jsr puffs
	bcc no_puff
	EFFECT_AT EFFECT_SMOKE, -2, 2, FX_LEFT
puff_sound:
	lda #SOUND_BOOSTER
	jmp sound_new
no_puff:
	rts
boost_2_not_side:
	cmp #2
	bne boost_2_down
	lda <q_ys
	sec
	sbc #G_20
	sta <q_ys
	jsr puffs
	bcc no_puff
	EFFECT_AT EFFECT_SMOKE, 0, 6, FX_DOWN
	bra puff_sound
boost_2_down:
	jsr puffs
	bcc no_puff
	EFFECT_AT EFFECT_SMOKE, 0, -6, FX_UP
	bra puff_sound

; boost_1: Booster 0.8 lifts him for one step: $20 more speed up, smoke and sound. A ceiling sends him down again with $200.
; In:      D = PLAYER_PAGE, boost_fuel.
; Changes: A, X, Y, bx, by, his speed up.
boost_1:
	lda <q_ys
	sec
	sbc #G_20
	.if STEPS = 60			; the original's numbers end at $400 exactly, so that he rises with $3F0 on average
	bpl :+
	cmp #.loword(-S_400)
	bcs :+
	lda #.loword(-S_400)
:
	.endif
	sta <q_ys
	ldx <boost_fuel
	lda f:puffs_1,x
	and #$00FF
	beq :+
	EFFECT_AT EFFECT_SMOKE, 0, 4, FX_DOWN
	lda #SOUND_BOOSTER
	jsr sound_new
:	lda <p_touch
	bit #TOUCH_UP
	beq :+
	SET_YS S_200
:	rts

; puffs: carry set = Booster 2.0 puffs in this step: when jump is pressed, and then by the fuel that is left. Changes A, X.
puffs:
	lda <taps
	bmi :+
	ldx <boost_fuel
	lda f:puffs_2,x
	lsr a
	rts
:	sec
	rts

; ---------------------------------------------------------------- without weight

; DRIFT_LESS speed, near: no arrow is held, he slows down
.macro DRIFT_LESS speed, near
	; Towards 0 by $80; from - near to $80 it is 0 at once
	.local store, below, zero, done
	lda speed
	beq done
	bmi below
	sec
	sbc #G_80
	bcs store
	bra zero
below:	cmp #.loword(1 - near)
	bcs zero
	adc #G_80
	bra store
zero:	lda #0
store:	sta speed
done:
.endmacro
; DRIFT speed, minus, plus: the two arrows of one direction give him $100 in each step
.macro DRIFT speed, minus, plus
	.local other, none, done
	lda <keys
	bit #minus | plus
	beq none
	bit #minus
	beq other
	lda speed
	sec
	sbc #G_100
	sta speed
	bra done
other:	lda speed
	clc
	adc #G_100
	sta speed
	bra done
none:	DRIFT_LESS speed, G_80
done:
.endmacro
; LIMIT_THERE speed, minus, limit: not faster than limit in the direction that he steers to, minus or the other one
.macro LIMIT_THERE speed, minus, limit
	.local plus, done
	lda a:pad_held
	bit #minus
	beq plus
	lda speed
	bpl done
	cmp #.loword(-(limit))
	bcs done
	lda #.loword(-(limit))
	sta speed
	bra done
plus:	lda speed
	bmi done
	cmp #(limit) + 1
	bcc done
	lda #limit
	sta speed
done:
.endmacro
; floats: a step without weight (p_unit = 1, the fight with Ironhead): the arrows move him in all directions, without them he comes to rest. Where
; he meets the floor or a ceiling fast there is the effect of a bump. 0x416470.
; In:      D = PLAYER_PAGE, p_touch, pad_held, game_flags.
; Out:     his new place and speeds; keys, p_up, p_down.
; Changes: A, X, Y, bx, by.
floats:
	stz <p_up
	stz <p_down
	lda <p_xspeed
	cmp <k_xs
	beq :+
	jsr pushed_x
:	lda <p_yspeed
	cmp <k_ys
	beq :+
	jsr pushed_y
:	stz <p_odd
.if MIDSTEP
	lda <q_xs
	sta <xs_before
	lda <q_ys
	sta <ys_before
.endif
	lda <game_flags
	bit #GAME_CONTROL
	bne :+
	jmp floats_alone
:	lda a:pad_held
	sta <keys
	DRIFT q_xs, PAD_LEFT, PAD_RIGHT
	DRIFT q_ys, PAD_UP, PAD_DOWN
	bra floats_moved
floats_alone:
	stz <keys
	DRIFT_LESS q_xs, G_40
	DRIFT_LESS q_ys, G_40
floats_moved:
	lda <q_ys
	bpl floats_falls
	cmp #.loword(-S_200)
	bcs floats_bumped
	lda <p_touch
	bit #TOUCH_UP
	beq floats_bumped
	EFFECT_AT EFFECT_BUMP, 0, -8, FX_STAYS
	bra floats_bumped
floats_falls:
	cmp #S_200 + 1
	bcc floats_bumped
	lda <p_touch
	bpl floats_bumped
	EFFECT_AT EFFECT_BUMP, 0, 8, FX_STAYS
floats_bumped:
	LIMIT_BOTH S_400
	lda a:pad_held			; slantwise less; the button itself, also when he has no control
	bit #PAD_LEFT | PAD_RIGHT
	beq :+
	bit #PAD_UP | PAD_DOWN
	beq :+
	LIMIT_THERE q_xs, PAD_LEFT, S_30C
	LIMIT_THERE q_ys, PAD_UP, S_30C
:
	ADD_WAY q_xs, xs_before, p_xspeed, k_xs, p_sx, p_x
	ADD_WAY q_ys, ys_before, p_yspeed, k_ys, p_sy, p_y
	rts

.if CAMERA_AFTER
follow_here:				; nobody calls it
.else
; follow_here: the point for the camera, his place before he moves.
.macro FOLLOW_POINT to, from, look
	.local plus
	ldx #0
	lda look
	asl a				; 1/512 pixel; C = its sign
	bcc plus
	dex
plus:
	.if UNIT = 1024
	asl a
	.endif
	clc
	adc from
	sta to
	txa
	adc from + 2
	sta to + 2
.endmacro
follow_here:
	FOLLOW_POINT follow_x, p_x, look_x
	FOLLOW_POINT follow_y, p_y, look_y
	rts
.endif

.segment "ENGINE_DATA"
; When the boosters puff, by the fuel that is left. The original: when it leaves 0 (0.8) or 1 (2.0) divided by 3; here at the steps in
; which the original's number changes.
.macro SMOKE rest
	.repeat T_50 + 1, F
	.if F * 50 / STEPS <> (F + 1) * 50 / STEPS && (F * 50 / STEPS) .mod 3 = rest
	.byte 1
	.else
	.byte 0
	.endif
	.endrepeat
.endmacro
puffs_1:	SMOKE 0
puffs_2:	SMOKE 1
