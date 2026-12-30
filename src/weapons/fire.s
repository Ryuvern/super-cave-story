; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The guns: firing (0x41FE70), ammunition, charging, the change of weapons, experience. One table holds what the original has as a routine for
; each weapon: how many shots may live, which one, its sound, and where it starts.
;
; SA-1, A and X 16 bits, DB = 0, D = 0: gun_* and w_* are read with 16-bit addresses. A, X and Y are lost unless a line says otherwise. All that reads the
; variables of block 15 wants the window at SHOT_BLOCK; what others call sees to that itself or reads them with long addresses.
; The status display has copies of all that is changed here (hud_level, hud_ammo, hud_xp). Whoever writes the level, the experience or the ammunition
; of a weapon has to tell it: weapons_show for all of them, weapon_values for the experience, show_ammo for the ammunition of one weapon.
.include "shot.inc"
.segment "ENGINE"

; Locals in the page of the weapons
gun_slot	= WL + $D0	; 2 * place of the weapon in the list
gun_level	= WL + $D2	; 2 * (level - 1)
gun_row		= WL + $D4
gun_type	= WL + $D6
gun_place	= WL + $D8	; row + 4 * (0 up, 1 down, 2 side)
gun_dir		= WL + $DA
gun_flag	= WL + $DC
gun_amount	= WL + $DE
gun_at		= WL + $E0
gun_count	= WL + $E2

; Rows of guns
GR_MOST		= 0		; for each level: so many of its shots may live when another one is fired
GR_TYPE		= 6		; the shot of level 1
GR_SOUND	= 8		; for each level
GR_SHOT		= 14		; x (in his direction), y of the shot: up, down, to the side
GR_EFFECT	= 26		; and of the effect at the muzzle
GR_SIZE		= 38

WARY		= 8		; presses, see `ahead`

ROW_SNAKE	= 0 * GR_SIZE
ROW_POLAR	= 1 * GR_SIZE
ROW_FIRE	= 2 * GR_SIZE
ROW_MACHINE	= 3 * GR_SIZE
ROW_MISSILE	= 4 * GR_SIZE
ROW_SUPER	= 5 * GR_SIZE
ROW_BUBBLE	= 6 * GR_SIZE
ROW_BUBBLE_2	= 7 * GR_SIZE
ROW_BLADE	= 8 * GR_SIZE
ROW_NEMESIS	= 9 * GR_SIZE
ROW_SPUR	= 10 * GR_SIZE

; May it fire one more? C = 1: yes, no more of its shots are alive than GR_MOST says; A = that number. X = 2 * its weapon, Y = its row, which goes to
; gun_row. Changes Y
.macro TOO_MANY
	sty gun_row
	tya
	clc
	adc gun_level
	tay
	COUNTED 0
	lda a:gun_rows + GR_MOST,y
	cmp gun_count			; most >= number: C = 1
.endmacro
; gun_count = how many live of the original's weapon X + off, with those that ended but keep their places for this frame. Changes A
.macro COUNTED off
	lda a:shots_of + off,x
	.if STEPS <> 50
	.if off
	pha
	txa
	clc
	adc #off
	cmp a:held_weapon
	bne :+
	pla
	sec
	adc a:held_more
	pha
:	pla
	.else
	cpx a:held_weapon
	bne :+
	adc a:held_more			; carry is set: 1 more
:
	.endif
	.endif
	sta gun_count
.endmacro

; fire_weapons: the window shows SHOT_BLOCK. 60 cycles while nothing happens.
; A press less than 4 steps after the last one that counted does not count (gun_lock). At 60 steps the guns make the original's 50 steps, with its looks at the button, so
; what counts there counts here, however fast the finger is. But a look can be 13 ms old when its step comes: a press waits up to 33 ms for it, twice as long as for the
; 60 looks a second. So the guns make a step in advance when those (pad_held) see a press first: `ahead`
	.if STEPS = 50
fire_weapons = gun_step
	.else
made:	rts				; the guns have made this step a frame ago
fire_weapons:
	UNLESS_TICK ahead
	lda a:gun_seen
	cmp a:shot_clock
	bne @as_seen
	lda fire_new
	bne @as_seen
	lda #WARY			; the look has missed a press that `ahead` had seen
	sta a:gun_wary
@as_seen:
	lda a:shot_clock
	cmp a:gun_made
	beq made
	sta a:gun_made			; made now. An old number would meet the clock again after 65,536 frames
	jsr gun_step
ahead:	; A press that is new since the last look: the next one will see it too, unless he taps for less than a fiftieth of a second. When nothing can keep the guns' next step
	; from firing, it is made now, a frame before its time. If the look misses the press after all, his taps are as short as that (or a
	; machine's): then the next WARY presses that would be early wait for their look
	lda pad_held
	and #BUTTON_FIRE
	beq not_now
	lda fire_held
	bne not_now
	lda a:shot_clock
	inc a
	sta a:gun_seen
	lda a:gun_wary
	bne wary
	lda a:gun_lock
	cmp #2
	bcs not_now
	jsr which_gun
	bcs not_now
	lda f:rows_of,x
	bmi not_now
	tay
	cpy #ROW_BUBBLE
	bne @row_known
	lda gun_level
	beq @row_known
	ldy #ROW_BUBBLE_2
@row_known:
	TOO_MANY			; there may be fewer in the next step, never more
	bcc not_now
	cpx #2 * WEAPON_SPUR
	beq @two
	cpx #2 * 5			; missiles
	beq @two
	cpx #2 * 10
	bne fires
@two:	pha				; and as few of its explosions, or of the Spur's other shots
	COUNTED 2
	pla
	cmp gun_count
	bcs fires
not_now:
	rts
wary:	dec a:gun_wary
	rts
fires:	lda a:shots_born
	pha
	lda a:shots_still		; the shot makes its first step now and stands still in the next frame, when the original's makes its own
	NEXT_CLOCK
	sta a:shots_born
	lda a:gun_seen
	sta a:gun_made
	lda #BUTTON_FIRE
	sta fire_held
	sta fire_new
	jsr gun_step
	stz fire_held			; the look itself is still to come
	stz fire_new
	pla
	sta a:shots_born
	.endif
no_gun:	rts

; gun_step: the original's 0x41FE70, one step of the weapon that he holds: the counters, then its routine. Out: D = 0.
gun_step:
	lda a:gun_empty
	beq :+
	dec a:gun_empty
:	lda a:gun_lock
	beq :+
	dec a
	sta a:gun_lock
:	lda FIRE_NEW
	and #BUTTON_FIRE
	beq @released
	lda a:gun_lock
	bne no_gun
	lda #4
	sta a:gun_lock
@released:
	jsr which_gun
	bcs no_gun
	jmp (.loword(guns),x)
; which_gun: the weapon that he holds
; Out:     C = 0: X = 2 * its number, 0 = none; gun_slot = 2 * its place in the list, gun_level = 2 * (level - 1). C = 1: he is hidden, or the number
;          is none of the original's. A number without a routine of its own leads to no_gun.
; Changes: A, X.
which_gun:
	lda p_flags
	and #PLAYER_HIDDEN
	bne @none
	lda hud_weapon
	asl a
	tax
	stx gun_slot
	lda f:weapon_level,x
	dec a
	asl a
	sta gun_level
	lda f:weapon_type,x
	cmp #14
	bcs @none
	asl a
	tax
	rts
@none:	sec
	rts
; The routine of each of the original's weapons, by X of which_gun. In: gun_slot, gun_level
guns:	.word .loword(no_gun), .loword(gun_snake), .loword(gun_polar), .loword(gun_fire), .loword(gun_machine), .loword(gun_missile), .loword(no_gun)
	.word .loword(gun_bubble), .loword(no_gun), .loword(gun_blade), .loword(gun_super), .loword(no_gun), .loword(gun_nemesis), .loword(gun_spur)
	.if STEPS <> 50
rows_of:	.word $FFFF, ROW_SNAKE, ROW_POLAR, ROW_FIRE, ROW_MACHINE, ROW_MISSILE, $FFFF
	.word ROW_BUBBLE, $FFFF, ROW_BLADE, ROW_SUPER, $FFFF, ROW_NEMESIS, ROW_SPUR
	.endif

; The routines of `guns`. In: X, gun_slot, gun_level of which_gun, D = 0. "Steps" are those of gun_step.
; gun_snake, gun_fire: one shot for each press. Without ammunition he gets the first weapon of his list.
gun_snake:
	ldy #ROW_SNAKE
	bra or_first
gun_fire:
	ldy #ROW_FIRE
or_first:
	jsr may_fire
	bcc @out
	jsr use_ammo
	bcs shoot
	jmp select_first
@out:	rts
; gun_polar, gun_nemesis: one shot for each press. Without ammunition there is only a click.
gun_polar:
	ldy #ROW_POLAR
	bra or_click
gun_nemesis:
	ldy #ROW_NEMESIS
or_click:
	jsr may_fire
	bcc @out
	jsr use_ammo
	bcs shoot
	lda #SOUND_EMPTY
	jmp sound_new
@out:	rts
; gun_blade: one for each press. It asks for no ammunition and has no effect at the muzzle.
gun_blade:
	ldy #ROW_BLADE
	jsr may_fire
	bcc @out
	jsr choose_place
	jsr make_shot
	jmp gun_sound
@out:	rts

; shoot: one shot, the effect at the muzzle and the sound. In: gun_row, gun_level. The ammunition is paid already
shoot:	jsr choose_place
	jsr make_shot
	jsr muzzle
gun_sound:
	lda gun_row
	clc
	adc gun_level
	tay
	lda a:gun_rows + GR_SOUND,y
	jmp sound_new

; may_fire: C = 1: pressed, and there is room for one more. In: X = 2 * the weapon, Y = row. Out: gun_row, when it was pressed. Changes A, Y. Keeps X
may_fire:
	lda FIRE_NEW
	and #BUTTON_FIRE
	beq @no
	TOO_MANY
	rts
@no:	clc
	rts

; ---- Held down: Machine Gun, Bubbler 2 and 3
; gun_machine: held down it fires at once and then in every 6th step. With the button up one shot of its ammunition comes back in every 5th step, with
; the Turbocharge in every 2nd. While too many of its shots are alive neither happens.
gun_machine:
	ldy #ROW_MACHINE
	TOO_MANY
	bcc @out
	lda FIRE_HELD
	and #BUTTON_FIRE
	beq @open
	ldy #6
	jsr rate
	bcc @out
	jsr use_ammo
	bcs :+
	jmp empty
:	lda gun_level
	cmp #4
	bne @shoot
	; Level 3 lifts him when he shoots down, and holds him down when he shoots up
	lda p_up
	bne @push
	lda p_down
	beq @shoot
	lda p_yspeed
	bmi :+
	lsr a
	sta p_yspeed
:	cmp #.loword(-V_400 + 1)
	bmi @shoot
	sec
	sbc #V_200
	cmp #.loword(-V_400)
	bpl :+
	lda #.loword(-V_400)
:	sta p_yspeed
	bra @shoot
@push:	lda p_yspeed
	clc
	adc #V_100
	sta p_yspeed
@shoot:	jmp shoot
@open:	lda #6
	sta a:gun_rate
	lda #5				; steps for each shot that comes back
	jsr turbo
	inc a:gun_fill
	cmp a:gun_fill
	beq :+
	bcs @out
:	stz a:gun_fill
	jmp recharge
@out:	rts

; turbo: A = steps, or 2 with the Turbocharge. Keeps X, Y
turbo:	pha
	lda p_equipment
	and #EQUIP_TURBO
	beq :+
	pla
	lda #2
	rts
:	pla
	rts

; rate: held down: the next shot after Y steps. C = 1: now. Keeps A, X, Y
rate:	inc a:gun_rate
	cpy a:gun_rate
	beq @now
	bcc @now
	clc
	rts
@now:	stz a:gun_rate
	sec
	rts

; gun_bubble: level 1 fires one drop for each press, and one comes back in every 21st step without a press. Levels 2 and 3 fire at once and then in
; every 7th step while the button is held, and one comes back in every 2nd step with the button up. While too many are alive neither happens.
gun_bubble:
	lda gun_level
	bne @fast
	ldy #ROW_BUBBLE
	TOO_MANY
	bcc @out
	lda FIRE_NEW
	and #BUTTON_FIRE
	beq @open
	jsr use_ammo
	bcc @none
	jmp shoot
@none:	jmp empty
@open:	lda a:gun_fill_b
	inc a
	cmp #21
	bcs :+
	sta a:gun_fill_b
@out:	rts
:	stz a:gun_fill_b
	jmp recharge
@fast:	ldy #ROW_BUBBLE_2
	TOO_MANY
	bcc @out
	lda FIRE_HELD
	and #BUTTON_FIRE
	beq @open_2
	ldy #7
	jsr rate
	bcc @out
	jsr use_ammo
	bcc @none
	jmp shoot
@open_2:
	lda #6
	sta a:gun_rate
	lda a:gun_fill_c
	inc a
	cmp #2
	bcs :+
	sta a:gun_fill_c
	rts
:	stz a:gun_fill_c
	jmp recharge

; empty: no ammunition: a click, and every 50 steps the word EMPTY over him
empty:	lda #SOUND_EMPTY
	jsr sound_new
	lda a:gun_empty
	bne @out
	lda #50
	sta a:gun_empty
	jsr at_player
	lda #EFFECT_EMPTY
	ldx #0
	jmp effect_new
@out:	rts

; ---- Missiles: their explosions count for themselves
; gun_missile, gun_super: one missile for each press, three at level 3. Without ammunition: `empty`.
gun_missile:
	ldy #ROW_MISSILE
	bra missiles
gun_super:
	ldy #ROW_SUPER
missiles:
	lda FIRE_NEW
	and #BUTTON_FIRE
	beq @out
	TOO_MANY
	bcc @out
	pha
	COUNTED 2
	pla
	cmp gun_count
	bcc @out
	jsr use_ammo
	bcc empty
	jsr choose_place
	lda gun_level
	cmp #4
	beq @three
	jsr make_shot
	jsr muzzle
	jmp gun_sound
@out:	rts
@three:	; The first one with the effect, then one above and one below its line, or to the left and right of it
	lda gun_dir
	lsr a
	bne @upright
	ldx #0				; 6, +1; 0, -8; -4, -1
	jsr @first
	ldx #4
	jsr @more
	ldx #8
	jsr @more
	jmp gun_sound
@first:	jsr place_x
	lda new_y
	clc
	adc #1 * PIXEL
	sta new_y
	bcc :+
	inc new_y + 2
:	jsr shot_of_gun
	jsr place_muzzle
	lda new_y
	clc
	adc #1 * PIXEL
	sta new_y
	bcc :+
	inc new_y + 2
:	jmp flash
@upright:
	jsr make_shot
	jsr muzzle
	ldx #12
	lda gun_dir			; down and to the right the left one comes first
	cmp #DIR_DOWN
	bne @pair
	lda p_dir
	bne @pair
	ldx #16
@pair:	phx
	jsr @more
	plx
	txa
	eor #12 ^ 16
	tax
	jsr @more
	jmp gun_sound
@more:	; X = row of missile_places: x in his direction, or for 12 and 16 to the right
	phx
	lda a:missile_places,x
	cpx #12
	bcs :+
	jsr toward
:	jsr add_x
	plx
	lda a:missile_places + 2,x
	jsr add_y
	jmp shot_of_gun

; ---- The Spur: held down it charges
; The button gives it experience in every step, and so its levels. When he lets go it fires by the level that it had before this step: levels 2 and 3
; and the full level 3 are the shots 37, 38 and 39. A press alone fires shot 6 at once. While the button is up the weapon stands at level 1 without
; experience.
gun_spur:
	stz gun_flag
	lda FIRE_HELD
	and #BUTTON_FIRE
	bne @held
	lda a:gun_charge
	beq :+
	inc gun_flag
:	stz a:gun_charge
	bra @full
@held:	lda #2
	ldx #EQUIP_TURBO
	pha
	txa
	and p_equipment
	beq @gain
	pla
	inc a
	pha
@gain:	pla
	jsr weapon_exp_add
	lda a:gun_charge
	inc a
	sta a:gun_charge
	and #2
	beq @full
	lda gun_level
	cmp #4
	bne :+
	jsr spur_full
	bcs @full
:	lda gun_level
	lsr a
	clc
	adc #SOUND_CHARGE
	jsr sound_new
@full:	jsr spur_full
	bcc @not
	lda a:gun_charged
	bne @open
	inc a:gun_charged
	lda #SOUND_CHARGED
	jsr sound_new
	bra @open
@not:	stz a:gun_charged
@open:	lda FIRE_HELD
	and #BUTTON_FIRE
	bne @level_before
	ldx gun_slot
	lda #1
	sta f:weapon_level,x
	dec a
	sta f:weapon_xp,x
	jsl weapons_show
@level_before:
	; The level before counts
	ldx gun_level
	bne @charged_shot
	stz gun_flag
	lda #6
	bra @type
@charged_shot:
	lda #37
	cpx #2
	beq @type
	inc a
	ldx a:gun_charged
	beq @type
	inc a
@type:	sta gun_type
	lda a:shots_of + 2 * WEAPON_SPUR
	ora a:shots_of + 2 * WEAPON_SPUR + 2
	bne @out
	.if STEPS <> 50
	lda a:held_weapon		; the original's weapon 13 or 14
	cmp #2 * WEAPON_SPUR
	beq @out
	cmp #2 * WEAPON_SPUR + 2
	beq @out
	.endif
	lda FIRE_NEW
	and #BUTTON_FIRE
	ora gun_flag
	beq @out
	jsr use_ammo
	bcs :+
	lda #SOUND_EMPTY
	jmp sound_new
:	ldy #ROW_SPUR
	sty gun_row
	lda gun_type
	pha
	jsr choose_place
	pla
	sta gun_type
	jsr make_shot
	jsr muzzle
	ldx #SOUND_SHOT_3
	lda gun_type
	cmp #37
	bcc :+
	adc #SOUND_SPUR - 37 - 1	; C is set
	tax
:	txa
	jmp sound_new
@out:	rts
; spur_full: C = 1: the Spur at gun_slot has level 3, and that is full. Changes A, X
spur_full:
	ldx gun_slot
	lda f:weapon_level,x
	cmp #3
	bne :+
	lda f:weapon_xp,x
	cmp a:weapon_steps_near + WEAPON_SPUR * 6 + 4
	rts
:	clc
	rts

; ---- Where the shot starts
; choose_place: gun_type, gun_dir and gun_place from gun_row, gun_level and where he looks
choose_place:
	ldy gun_row
	lda gun_level
	lsr a
	clc
	adc a:gun_rows + GR_TYPE,y
	sta gun_type
	ldx #DIR_UP
	lda p_up
	bne @upright
	inx				; DIR_DOWN
	lda p_down
	beq @side
@upright:
	stx gun_dir
	txa
	and #1				; 0 up, 1 down
	asl a
	asl a
	bra @place_known
@side:	lda p_dir
	sta gun_dir
	lda #8
@place_known:
	clc
	adc gun_row
	sta gun_place
	rts
; make_shot: a shot of gun_type at gun_place, in gun_dir. shot_of_gun: the same at new_x, new_y. Out: C, Y as shot_new gives them
make_shot:
	ldy gun_place
	ldx a:gun_rows + GR_SHOT + 2,y
	lda a:gun_rows + GR_SHOT,y
	jsr place_at
shot_of_gun:
	lda gun_type
	ldx gun_dir
	jmp shot_new
; place_x: new_x, new_y = where the shot of gun_place starts; place_muzzle: where the effect does
place_x:
	ldy gun_place
	ldx a:gun_rows + GR_SHOT + 2,y
	lda a:gun_rows + GR_SHOT,y
	bra place_at
place_muzzle:
	ldy gun_place
	ldx a:gun_rows + GR_EFFECT + 2,y
	lda a:gun_rows + GR_EFFECT,y
	bra place_at
; muzzle: the effect at the muzzle; flash: the same at new_x, new_y
muzzle:
	jsr place_muzzle
flash:	lda #EFFECT_END
	ldx #0
	jmp effect_new
; place_at: new_x, new_y = the player's place, A further in his direction and X further down
place_at:
	phx
	jsr toward
	jsr add_x
	pla
	bra add_y
; toward: A further in the direction in which he looks -> further to the right. Changes X
toward:	ldx p_dir
	beq :+
	eor #$FFFF
	inc a
:	rts
; add_x: new_x = his x + A; add_y: new_y = his y + A, both signed. Change A, X
add_x:	ldx #0
	ora #0
	bpl :+
	dex
:	clc
	adc p_x
	sta new_x
	txa
	adc p_x + 2
	sta new_x + 2
	rts
add_y:	ldx #0
	ora #0
	bpl :+
	dex
:	clc
	adc p_y
	sta new_y
	txa
	adc p_y + 2
	sta new_y + 2
	rts
; at_player: new_x, new_y = where he is. Changes A, X
at_player:
	lda #0
	tax
	jsr add_x
	lda #0
	bra add_y

; ---------------------------------------------------------------- ammunition
; use_ammo (0x401FA0): one shot of the weapon at gun_slot. C = 0: there is none left. A weapon with a maximum of 0 needs none. Out: X = gun_slot.
; Changes A
use_ammo:
	ldx gun_slot
	lda f:weapon_max_ammo,x
	beq @free
	lda f:weapon_ammo,x
	beq @none
	dec a
	sta f:weapon_ammo,x
	jsr show_ammo
@free:	sec
	rts
@none:	clc
	rts
; recharge (0x402020): one comes back to the weapon at gun_slot, up to its maximum. Changes A, X
recharge:
	ldx gun_slot
	lda f:weapon_ammo,x
	cmp f:weapon_max_ammo,x
	bcs :+
	inc a
	sta f:weapon_ammo,x
; show_ammo: A = ammunition of the weapon at X (2 * its place): the display's copy, which it has for the first HUD_WEAPONS_MAX. Keeps A, X, Y
show_ammo:
	cpx #2 * HUD_WEAPONS_MAX
	bcs :+
	sta a:hud_ammo,x
:	rts
; missiles_add (0x419BA0): A more for the missiles, or if he has none for the super missiles. Changes A, X, gun_amount. Keeps Y
missiles_add:
	sta gun_amount
	lda #5
	jsr find_weapon
	bcs :+
	lda #10
	jsr find_weapon
	bcc @out
:	lda f:weapon_ammo,x
	clc
	adc gun_amount
	cmp f:weapon_max_ammo,x
	bcc :+
	lda f:weapon_max_ammo,x
:	sta f:weapon_ammo,x
	bra show_ammo
@out:	rts
; find_weapon: A = number of a weapon -> C = 1, X = 2 * its place; C = 0: he does not have it. Keeps A, Y
find_weapon:
	ldx #0
:	cmp f:weapon_type,x
	beq @here
	inx
	inx
	cpx #2 * WEAPONS
	bne :-
	clc
	rts
@here:	sec
	rts
; ammo_full (0x402090): all weapons have their maximum; places without a weapon have one of 0. Changes A, X
ammo_full:
	ldx #2 * WEAPONS - 2
:	lda f:weapon_max_ammo,x
	sta f:weapon_ammo,x
	jsr show_ammo
	dex
	dex
	bpl :-
	rts

; ---------------------------------------------------------------- the change of weapons
; select_first: back to the first weapon of the list: what was in use has no ammunition any more
select_first:
	stz hud_weapon
	lda #0
	bra slide
; weapon_next, weapon_previous (0x4020E0, 0x402190): the two buttons. Without a weapon nothing happens. The window may show anything, and shows
; SHOT_BLOCK afterwards
weapon_next:
	jsr weapons_count
	beq @out
	jsr uncharge
	lda hud_weapon
	inc a
	cmp gun_amount
	bcc :+
	lda #0
:	sta hud_weapon
	lda #0
	bra slide
@out:	rts
weapon_previous:
	jsr weapons_count
	beq @out
	jsr uncharge
	lda hud_weapon
	dec a
	bpl :+
	lda gun_amount
	dec a
:	sta hud_weapon
	lda #1
	bra slide
@out:	rts
; 0x41F9E0: a Spur that is put away loses what it has gathered
uncharge:
	stz a:gun_charge
	lda hud_weapon
	asl a
	tax
	lda f:weapon_type,x
	cmp #WEAPON_SPUR
	bne :++
	lda #1
	sta f:weapon_level,x
	cpx #2 * HUD_WEAPONS_MAX	; the display's copy, too: the list of items shows it, and only the weapon that comes now is asked for behind this
	bcs :+
	sta a:hud_level,x
:	dec a
	sta f:weapon_xp,x
:	rts
; slide: the display and the sound of a change to hud_weapon. A = 0: the icons come from the right, 1 = from the left
slide:	ldx hud_weapon
	jsl hud_slide
	jsl weapon_values
	lda #SOUND_WEAPON_CHANGE
	jmp sound_new
; weapons_count: gun_amount = how many he has; Z = 1: none. The window shows SHOT_BLOCK afterwards. Changes A, X
weapons_count:
	lda #SHOT_BLOCK
	sta BMAP
	ldx #0
:	lda f:weapon_type,x
	beq :+
	inx
	inx
	cpx #2 * WEAPONS
	bne :-
:	txa
	lsr a
	sta gun_amount
	rts

; ---------------------------------------------------------------- experience
; X = 2 * place of the weapon in use, Y = 6 * its number + 2 * (level - 1), its row in weapon_steps_near. Changes A, gun_at
.macro WEAPON_IN_USE
	lda hud_weapon
	asl a
	tax
	jsr steps_of
.endmacro
; steps_of: the row of weapon X / 2 at its present level: Y = 6 * its type + 2 * (level - 1). Changes A, gun_at. Keeps X
steps_of:
	lda f:weapon_type,x
	sta gun_at
	asl a
	clc
	adc gun_at
	adc f:weapon_level,x
	dec a
	asl a
	tay
	rts
; weapon_exp_add (0x4196F0): A = experience for the weapon in use, and the status display shows it. Any window
weapon_exp_add:
	jsr weapon_exp_gain
	jsl weapons_show
	rts
; weapon_exp_gain: the same without the status display: who gives him much in one step (effects_events) shows it once, 700 cycles for each time. A new level
; begins at 0, whatever was too much. At the end of level 3 a gain brings one more of the Whimsical Star's stars, if he wears it.
; Changes: A, X, Y, p_exp_shown, hud_xp_flash; with a new level new_x, new_y.
weapon_exp_gain:
	sta gun_amount
	WEAPON_IN_USE
	lda f:weapon_xp,x
	clc
	adc gun_amount
	sta f:weapon_xp,x
	lda f:weapon_level,x
	cmp #3
	bcc @up
	lda f:weapon_xp,x
	cmp a:weapon_steps_near,y
	bcc @shown
	lda a:weapon_steps_near,y
	sta f:weapon_xp,x
	lda p_equipment
	and #EQUIP_WHIMSTAR
	beq @shown
	lda f:FAR_OF p_stars
	cmp #3
	bcs @shown
	inc a
	sta f:FAR_OF p_stars
	bra @shown
@up:	lda f:weapon_xp,x
	cmp a:weapon_steps_near,y
	bcc @level_done
	lda f:weapon_level,x
	inc a
	sta f:weapon_level,x
	lda #0
	sta f:weapon_xp,x
	lda f:weapon_type,x
	cmp #WEAPON_SPUR
	beq @level_done
	phx
	phy
	lda #SOUND_LEVEL_UP
	jsr sound_new
	jsr at_player
	lda #EFFECT_LEVEL
	ldx #0
	jsr effect_new
	ply
	plx
@level_done:
	iny				; the original goes on to the next level, with nothing left
	iny
	jsr is_third
	bcc @up
@shown:	lda f:weapon_type,x
	cmp #WEAPON_SPUR
	beq @spur
	lda p_exp_shown
	clc
	adc gun_amount
	sta p_exp_shown
	lda #30
	bra :+
@spur:	lda #10
:	sta hud_xp_flash
	rts
; is_third: C = 1: Y is the row of level 3 for the weapon at X, or behind it. Changes A, gun_at. Keeps X, Y
is_third:
	lda f:weapon_type,x
	asl a
	adc f:weapon_type,x
	asl a
	adc #4
	sta gun_at
	cpy gun_at
	rts

; weapon_exp_lose (0x419910): what a hit takes from the weapon in use. A = life lost, new_x, new_y = where Quote was when it hit him. Twice as much
; experience goes, with the Arms Barrier just as much; what is missing comes out of the level below. A star of the Whimsical Star goes as well. The
; display is told.
weapon_exp_lose:
	sta gun_amount
	lda p_equipment
	and #EQUIP_WHIMSTAR
	beq @stars_done
	lda f:FAR_OF p_stars
	beq @stars_done
	dec a
	sta f:FAR_OF p_stars
@stars_done:
	lda p_equipment
	and #EQUIP_ARMS
	bne :+
	asl gun_amount
:	WEAPON_IN_USE
	lda f:weapon_xp,x
	sec
	sbc gun_amount
	sta f:weapon_xp,x
@down:	bpl @done
	lda f:weapon_level,x
	cmp #2
	bcc @nothing
	dec a
	sta f:weapon_level,x
	dey
	dey
	lda f:weapon_xp,x
	clc
	adc a:weapon_steps_near,y
	sta f:weapon_xp,x
	pha
	lda p_hp
	beq @quiet
	bmi @quiet
	lda f:weapon_type,x
	cmp #WEAPON_SPUR
	beq @quiet
	phx
	phy
	lda #EFFECT_LEVEL
	ldx #2
	jsr effect_new
	ply
	plx
@quiet:	pla
	bra @down
@nothing:
	lda #0
	sta f:weapon_xp,x
@done:	jsl weapons_show
	rts

; ---------------------------------------------------------------- the three stars of the Whimsical Star
; stars_step (0x421040): right after the player's step. Each one is pulled to the one before it, the first to him. In each step one of them in turn
; fires a shot of type 45, if he has earned so many (p_stars), wears it and may move. Any window; it shows SHOT_BLOCK afterwards, but at 60 steps not
; when he does not wear them.
stars_step:
	.if STEPS <> 50			; who does not wear it sees none of them: they stay away until he does, and then begin where he is. The original lets them
	lda p_equipment			; fly all the time, 1,050 cycles in every step of the game
	and #EQUIP_WHIMSTAR
	bne @worn
	sta f:FAR_OF stars_there	; A = 0
	rts
@worn:	lda f:FAR_OF stars_there
	bne @there
	lda #1
	sta f:FAR_OF stars_there
	jsr stars_place
@there:
	.endif
	lda #SHOT_BLOCK
	sta BMAP
	UNLESS_TICK @fly
	lda a:star_turn
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta a:star_turn
@fly:	ldy #0
	ldx #p_x			; the first follows him, each other one the star before it
@one:	; x
	lda a:stars,y
	sec
	sbc a:0,x
	lda a:stars + 2,y
	sbc a:2,x
	bpl @left			; where it is or behind: back. The original: aim < star
	lda #A_80
	bra @speed_x
@left:	bne @back_x
	lda a:stars,y			; the very same place: on
	cmp a:0,x
	bne @back_x
	lda #A_80
	bra @speed_x
@back_x:
	lda #.loword(-A_80)
@speed_x:
	clc
	adc a:stars + 8,y
	jsr limit
	sta a:stars + 8,y
	; y
	lda a:stars + 4,y
	sec
	sbc a:4,x
	lda a:stars + 6,y
	sbc a:6,x
	bpl @up
	lda #A_AA
	bra @speed_y
@up:	bne @back_y
	lda a:stars + 4,y
	cmp a:4,x
	bne @back_y
	lda #A_AA
	bra @speed_y
@back_y:
	lda #.loword(-A_AA)
@speed_y:
	clc
	adc a:stars + 10,y
	jsr limit
	sta a:stars + 10,y
	phx
	ldx #0
	ora #0
	bpl :+
	dex
:	clc
	adc a:stars + 4,y
	sta a:stars + 4,y
	txa
	adc a:stars + 6,y
	sta a:stars + 6,y
	ldx #0
	lda a:stars + 8,y
	bpl :+
	dex
:	clc
	adc a:stars,y
	sta a:stars,y
	txa
	adc a:stars + 2,y
	sta a:stars + 2,y
	plx
	jsr @fires
	tya				; the next one follows this one
	clc
	adc #stars
	tax
	tya
	clc
	adc #12
	tay
	cmp #36
	beq :+
	jmp @one
:	rts
@fires:	; one star after the other fires, when he has so many of them
	UNLESS_TICK @no
	lda a:star_turn
	cmp a:p_stars
	bcs @no
	asl a
	asl a
	sta w_1
	asl a
	adc w_1				; * 12
	sta w_1
	cpy w_1
	bne @no
	lda p_equipment
	and #EQUIP_WHIMSTAR
	beq @no
	lda game_flags
	and #GAME_CONTROL
	beq @no
	lda a:stars,y
	sta new_x
	lda a:stars + 2,y
	sta new_x + 2
	lda a:stars + 4,y
	sta new_y
	lda a:stars + 6,y
	sta new_y + 2
	phy
	lda #45
	ldx #DIR_LEFT
	jsr shot_new
	ply
@no:	rts
; stars_start (0x420FA0): a game begins: he has earned no stars, and they begin where he is. stars_place: only the latter. Changes A, Y; the window
; shows SHOT_BLOCK afterwards
stars_start:
	lda #0
	sta f:FAR_OF p_stars
stars_place:
	lda #SHOT_BLOCK
	sta BMAP
	ldy #0
@one:	lda p_x
	sta a:stars,y
	lda p_x + 2
	sta a:stars + 2,y
	lda p_y
	sta a:stars + 4,y
	lda p_y + 2
	sta a:stars + 6,y
	lda star_speeds,y
	sta a:stars + 8,y
	lda star_speeds + 2,y
	sta a:stars + 10,y
	tya
	clc
	adc #12
	tay
	cmp #36
	bne @one
	rts
; limit: A = speed, with its sign in N: at most V_A00 to both sides
limit:	bmi :+
	cmp #V_A00 + 1
	bcc @ok
	lda #V_A00
	rts
:	cmp #.loword(-V_A00)
	bcs @ok
	lda #.loword(-V_A00)
@ok:	rts

.segment "NEAR_DATA"
.macro GUN m1, m2, m3, type, s1, s2, s3
	.word m1, m2, m3, type, s1, s2, s3
.endmacro
.macro PLACES ux, uy, dx, dy, sx, sy
	.word .loword(ux * PIXEL), .loword(uy * PIXEL), .loword(dx * PIXEL), .loword(dy * PIXEL), .loword(sx * PIXEL), .loword(sy * PIXEL)
.endmacro
; GR_*, a row for each ROW_*: most shots of each level, the first level's type, the sounds; then the places of the shot, then those of the effect
gun_rows:
	GUN 3, 3, 3, 1, SOUND_SNAKE, SOUND_SNAKE, SOUND_SNAKE
	PLACES 3, -10, 3, 10, 6, 2
	PLACES 3, -10, 3, 10, 12, 2
	GUN 1, 1, 1, 4, SOUND_SHOT, SOUND_SHOT, SOUND_SHOT_3
	PLACES 1, -8, 1, 8, 6, 3
	PLACES 1, -8, 1, 8, 12, 3
	GUN 1, 2, 3, 7, SOUND_FIREBALL, SOUND_FIREBALL, SOUND_FIREBALL
	PLACES 4, -8, 4, 8, 6, 2
	PLACES 4, -8, 4, 8, 12, 2
	GUN 4, 4, 4, 10, SOUND_SHOT, SOUND_SHOT, SOUND_SHOT_3
	PLACES 3, -8, 3, 8, 12, 3
	PLACES 3, -8, 3, 8, 12, 3
	GUN 0, 1, 3, 13, SOUND_SHOT, SOUND_SHOT, SOUND_SHOT
	PLACES 1, -8, 1, 8, 6, 0
	PLACES 1, -8, 1, 8, 12, 0
	GUN 0, 1, 3, 28, SOUND_SHOT, SOUND_SHOT, SOUND_SHOT
	PLACES 1, -8, 1, 8, 6, 0
	PLACES 1, -8, 1, 8, 12, 0
	GUN 3, 3, 3, 19, SOUND_BUBBLE, SOUND_BUBBLE, SOUND_BUBBLE
	PLACES 1, -2, 1, 2, 6, 3
	PLACES 1, -2, 1, 2, 12, 3
	GUN 15, 15, 15, 19, SOUND_BUBBLE, SOUND_BUBBLE, SOUND_BUBBLE
	PLACES 3, -8, 3, 8, 6, 3
	PLACES 3, -16, 3, 16, 12, 3
	GUN 0, 0, 0, 25, SOUND_FIREBALL, SOUND_FIREBALL, SOUND_FIREBALL
	PLACES 1, 4, 1, -6, -6, -3
	PLACES 1, 4, 1, -6, -6, -3
	GUN 1, 1, 1, 34, SOUND_NEMESIS, SOUND_SHOT_3, SOUND_CHARGE + 1
	PLACES 1, -12, 1, 12, 22, 3
	PLACES 1, -12, 1, 12, 16, 3
	GUN 0, 0, 0, 6, 0, 0, 0
	PLACES 1, -8, 1, 8, 6, 3
	PLACES 1, -8, 1, 8, 12, 3
.assert * - gun_rows = 11 * GR_SIZE, error
; xspeed, yspeed with which each star begins: for Y in steps of 12
star_speeds:
	.word V_400, .loword(-V_200), 0, 0, 0, 0
	.word .loword(-V_200), V_400, 0, 0, 0, 0
	.word V_200, V_200
; Level 3 of the missiles, x and y for each: three to the side, then the two beside the first one, thrown up or down
missile_places:
	.word 6 * PIXEL, 1 * PIXEL, 0, .loword(-8 * PIXEL), .loword(-4 * PIXEL), .loword(-1 * PIXEL), 3 * PIXEL, 0, .loword(-3 * PIXEL), 0
; Experience that each level of each weapon needs (0x493660)
weapon_steps_near:
	.incbin "weapon_steps.bin"
