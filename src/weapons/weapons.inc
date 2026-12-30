; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The weapons: shots, hits, drops, damage numbers and small effects.
; This file is the whole border to the rest of the game: what others may call, and what is needed from them.
.ifndef WEAPONS_INC
WEAPONS_INC = 1
.include "engine.inc"

; ---------------------------------------------------------------- for the game
; All of it runs on the SA-1 with A16, X16, DB = 0, D = 0, in the engine's bank (jsr), and leaves D = 0. It may change A, X, Y,
; the window ($2225), the engine's locals and the bytes from WL (shot.inc) to $33FF. Nothing in there survives a call.
.global weapons_start		; an empty world: no shots, effects, numbers. When a room begins
.global step_shots		; the engine's step calls it: shots against walls, objects and boss, firing, the shots themselves
.global step_effects		; ... and this: effects and trails

; The pictures of all of these: src/sprites/shots.s.

.global shot_new		; A = type, X = DIR_*, new_x, new_y. Out: Y = the shot, C = 0; C = 1: all 64 are in use. The window
				;	has to show SHOT_BLOCK
.global shot_make		; the same for the other parts of the game: the window may show anything and is left at SHOT_BLOCK
.global shots_clear		; all shots are gone (0x403D80)
.global effect_new		; A = type, X = the original's direction number, new_x, new_y. Lost when 64 are there
.global number_behind		; X = handle, behind the step: the damage of an object that has shaken
.global number_new		; A = value, not 0, X = handle of the object it rises from, or NUMBER_PLAYER (0x425BF0)
.global object_kill		; X = object: it will die in this step's shots_vs_objects, as if a shot had killed it (the original's "alive |= 8")
.global object_dies		; X = object: sound, smoke, drops, flag, damage number, becomes type 3 or goes (0x471B80)
.global object_dies_soon	; X = object: what this frame shows of the same, and ends_due does the rest (drops.s)
.global ends_due : far		; ... behind the frame, before the next step. Any D, DB = 0. Keeps D
.global object_smokes		; X = object: the sound and the smoke of its death and nothing else (0x4702D0). Keeps X
.global drop_reward		; A = experience, new_x, new_y: a heart, missiles or the experience, as a beaten object leaves them, and nothing else of its end
.global smoke_right		; new_x, new_y = middle, A = spread in pixels, X = number of clouds (0x46F150)
.global smoke_up		; the same with the other clouds (0x46F200)
.global blade_or_missile	; Out: C = 1 while a missile or the blade flies (0x4095C0), for the script and Curly

; Experience and shots. They work on the weapon in use
.global weapon_exp_add		; A = amount (0x4196F0)
.global weapon_exp_gain		; ... without weapons_show, which has to follow
.global weapon_exp_lose		; A = life lost, new_x, new_y = where it hit him: twice that much goes, once with the Arms Barrier; and one of the stars (in 0x419910)
.global missiles_add		; A = number (0x419BA0)
.global ammo_full		; all weapons (0x402090)
.global weapon_next, weapon_previous	; the two buttons (0x4020E0, 0x402190)
.global stars_start		; the Whimsical Star when a game begins or is loaded: no stars, and where they are (0x420FA0, stars_place)
.global stars_place
.global stars_step		; and right after the player's step (0x421040)

; Block and window address of the shots
SHOT_BLOCK	= 15
NUMBER_PLAYER	= 1		; no handle is odd
.define WINDOW_OF(address) (((address) & $1FFF) + WINDOW)

; ---------------------------------------------------------------- what others have to give. Names and sizes are those of src/names.inc
.global sprites_weapon: far	; sprites, jsl: A = type of a shot that is made. Changes A, X
.global weapon_type: far, weapon_level: far, weapon_xp: far, weapon_max_ammo: far, weapon_ammo: far	; script: 8 words each in bank $40, type 0 ends the list
.global weapons_show, weapon_values	; script, jsl: everything, or the experience, to the status display
.global flag_set		; script, jsl: A = number
.global hud_weapon		; ui: number of the weapon in use, a word
.global hud_xp_flash		; ui: steps the bar still flashes
.global hud_ammo, hud_level	; ui: a word for each of the first HUD_WEAPONS_MAX weapons
.global hud_slide		; ui, jsl: X = the weapon in use, A = 0 the icons come from the right, 1 from the left
.global set_numbers_off: far	; ui: not 0: damage and experience do not rise
.global pad_held, pad_pressed	; platform: buttons of this step, PAD_*
.global fire_held, fire_new	; platform, 60 steps: BUTTON_FIRE at the original's 50 looks a second: down at the last one, and new in this step
.global step50			; platform: 0 in the frames in which counters stand still, one of six at 60 steps. Not read at 50
.global small_left		; main: how many small things may still be drawn in this frame. At most SMALL_MOST before the objects are drawn; their
				;	smoke takes one each, and what is left is for draw_effects, which does not change it
.global p_up, p_down		; player: not 0: he looks up, down
.global p_exp_shown		; player: experience that is not shown as a number yet
.global boss_there		; objects: 0 = no boss in this room
.global boss_sleeps		; objects: not 0 = the boss waits, and no shot can hit him
.global boss_records: far	; objects: BOSS_PARTS records like those of objects (record.inc), above RECORDS in bank $40 or $41. r_type: 0 = not
				;	there, 1 = there, 2 = there, and what hits it counts for part 0; r_exp: how wide its smoke spreads
SMALL_MOST	= 96		; small things on the screen, as in main.inc
BOSS_PARTS	= 20
BOSS_PART_OF_0	= 2

.include "../platform/buttons.inc"

WEAPON_SPUR	= 13
WEAPONS	= 8
.ifndef HUD_WEAPONS_MAX
HUD_WEAPONS_MAX	= 5
.endif

EQUIP_ARMS = $04
EQUIP_TURBO = $08
EQUIP_WHIMSTAR	= $80

; Bits of an object
BIT_KILLED	= $0400		; ours: the original has no meaning for this one. object_kill sets it
BIT_DEATH_EVENT	= $0200
BIT_SHOWS_DAMAGE = $8000
FIRST_FREE_PLACE = 256

; ---------------------------------------------------------------- the time
; 60 steps: everything moves in every frame, counters stand still in one frame of six. A shot has a clock of its own, OWN_CLOCK (shot.inc).
.if .defined(OWN_CLOCK) .or STEPS = 50
; UNLESS_TICK: goes to `where` in a frame without counters. At 50 steps there is none, and in a file with OWN_CLOCK nobody has to ask: a shot whose
; clock stands still does not act at all (ACT, acts.inc). There the macro is empty, and its lines in act.s and other.s only show what counts
.macro UNLESS_TICK where
.endmacro
.else
.macro UNLESS_TICK where
	.local @go
	lda step50
	bne @go
	jmp where
@go:
.endmacro
.endif

.assert UNIT = 512, error, "The marks and the walls of the shots are made for 1/512 pixel"
.endif
