; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The record of a shot, 64 bytes. Four of them share a page, and D is the page in all four, so the routines that run every step are
; assembled four times: QUARTER = 0, 64, 128, 192. s_x ... are the fields in such a file. Everything else reads them as a:sh_x,y with
; Y = address of the shot in the window.
.include "weapons.inc"

SHOT_SIZE	= 64
MOST_SHOTS	= 64
SHOT_AT		= WINDOW_OF($41E400)
SHOT_HEAD	= SHOT_AT + MOST_SHOTS * SHOT_SIZE	; a record that stands before the first and behind the last one
.assert SHOT_HEAD & $FF = 0, error

.macro SHOT_FIELD name, size
	.ident(.concat("sh_", name)) = SHOT_FIELD_AT
	.ifdef QUARTER
	.ident(.concat("s_", name)) = SHOT_FIELD_AT + QUARTER
	.endif
	SHOT_FIELD_AT .set SHOT_FIELD_AT + (size)
.endmacro
SHOT_FIELD_AT .set 0
SHOT_FIELD "link", 2	; D of the next shot: the living ones in the order of their places
SHOT_FIELD "go", 2	; what the next one does: 8 * DO_... + 2 * its quarter
SHOT_FIELD "prev", 2	; address of the one before
SHOT_FIELD "next", 2	; address of the one behind it
SHOT_FIELD "type", 2	; 1 to 45
SHOT_FIELD "dir", 2	; DIR_*
SHOT_FIELD "x", 4
SHOT_FIELD "y", 4
SHOT_FIELD "xspeed", 2
SHOT_FIELD "yspeed", 2
SHOT_FIELD "wait", 2	; steps until something has to be looked at: the walls, or the end of its life
SHOT_FIELD "end", 2	; shot_clock in the step in which its life is over
SHOT_FIELD "touch", 2	; walls, the original's bits; only after a test that found some
SHOT_FIELD "bits", 2	; SHOT_*
SHOT_FIELD "damage", 2	; $FFFF: hits nothing
SHOT_FIELD "hits", 2	; how many objects it still hits
SHOT_FIELD "enemy_x", 2	; half its box for objects, for shields and walls
SHOT_FIELD "enemy_y", 2
SHOT_FIELD "block_x", 2
SHOT_FIELD "block_y", 2
SHOT_FIELD "frame", 2	; number of its picture, from 0 on. Missiles: top speed
SHOT_FIELD "timer", 2	; the original's frame_timer, or what a type counts
SHOT_FIELD "count", 2	; what a type counts: see its act
SHOT_FIELD "mark", 2	; missiles of level 3: the line that they swing around, bits 8 to 23 (swing_line, other.s)
SHOT_FIELD "power", 2	; how fast a missile gets faster. Others keep a number of their own here: see the act
SHOT_FIELD "picture", 2	; place in shot_pictures
SHOT_FIELD "cell_x", 2	; x and y from the second byte on where its 32 pixels of the marks begin
SHOT_FIELD "cell_y", 2
SHOT_FIELD "bit", 2	; its bit in the masks
SHOT_FIELD "word", 2	; 2 * number of the word
.assert SHOT_FIELD_AT = SHOT_SIZE, error, "The record of a shot"

; The original's bits
SHOT_NO_WALLS	= $04
SHOT_STOPPED	= $08		; walls stop it but don't end it
SHOT_PIERCES	= $10		; a shield doesn't end it
SHOT_ENDS	= $20		; at a block that it breaks
SHOT_THROUGH	= $40		; goes on through blocks that it breaks
SHOT_CLOCKS	= $3F00		; ours, at 60 steps: one bit, its own clock, see shots_still

; Walls, the original's bits
WALL_LEFT	= $01
WALL_UP		= $02
WALL_RIGHT	= $04
WALL_DOWN	= $08
WALL_BLOCK	= $200

; ---- Behind the shots, in the same block
.macro WVAR name, size
	name = WVAR_AT
	WVAR_AT .set WVAR_AT + (size)
.endmacro
WVAR_AT .set SHOT_HEAD + SHOT_SIZE
WVAR shots_used, 8		; a bit for each of the 64
WVAR shots_need, 8		; these have to be tested against the walls
WVAR shot_clock, 2		; steps
WVAR shots_still, 2		; 60 steps: the shots with this bit in their upper byte (SHOT_CLOCKS) stand still in this frame
WVAR shots_of, 32		; how many live of each weapon: the original counts (type + 2) / 3
WVAR shots_all, 2		; and altogether
WVAR gun_empty, 2		; steps until the word EMPTY may come again (0x4A554C)
WVAR gun_lock, 2		; steps in which another press does not count (0x4A5564)
WVAR gun_rate, 2		; held down (0x49E6CA)
WVAR gun_fill, 2		; Machine Gun: steps without a shot (0x4A5554)
WVAR gun_fill_b, 2		; Bubbler 1 (0x4A5558)
WVAR gun_fill_c, 2		; Bubbler 2 and 3 (0x4A555C)
WVAR gun_charge, 2		; Spur (0x4A5550)
WVAR gun_charged, 2		; (0x4A5560)
WVAR snake_turn, 2		; (0x49BC98)
WVAR missile_turn, 2		; (0x49BC9C)
WVAR super_turn, 2		; (0x49BCA0)
WVAR fx_used, 8		; effects: a bit for each of the 64
WVAR trails_used, 4		; and for the 28 trails, in 32 bits: behind it
WVAR fx_link, 2		; the first effect: its address, what it does
WVAR fx_go, 2
WVAR trail_link, 2
WVAR trail_go, 2
WVAR number_next, 2		; (0x4A5F90)
WVAR number_count, 2
WVAR objects_killed, 2		; not 0: object_kill was called
WVAR p_stars, 2			; stars of the Whimsical Star, 0 to 3
WVAR star_turn, 2		; (0x4A58CC)
WVAR stars_there, 2		; 0: he does not wear it, and they are not there (at 60 steps)
WVAR stars, 3 * 12		; x, y (4), xspeed, yspeed of the three stars
WVAR shots_born, 2		; 60 steps: the bit of shots_still that a new shot gets: that of the frame before
WVAR shots_ahead, 2		; 60 steps: the bits of the shots that have made a step more by their own clock than the clock of 50 since they were fired (shots.s, shot_unlink)
WVAR held_weapon, 2		; 60 steps: a shot of this weapon ended (2 * the original's count, as in shots_of), but its place is free one frame later (shots.s, shot_unlink); 0: none
WVAR held_more, 2		; ... and so many others of it
WVAR gun_made, 2		; 60 steps: shot_clock of the step that the guns have made in advance (fire.s)
WVAR gun_seen, 2		; 60 steps: shot_clock of the step whose look has to show a press that the 60 looks a second have seen (fire.s)
WVAR gun_wary, 2		; ... and for how many presses nothing is made in advance, because a look had missed one
WVAR hits_made, 2		; 60 steps: hits of this step that made three sparks (hits.s, MANY_HITS)
WVAR deaths_made, 2		; ... and what died in it (drops.s, MANY_DEATHS)
WVAR fx_owed, 2			; random numbers of effects that were asked for and not made: step_effects draws them in the step in which these would have (effects.s)
.assert WVAR_AT <= WINDOW_OF($41F500), error, "Variables of the shots"

; Then 28 slots of 64 bytes, and three things in each of them. The marks stand 64 bytes apart, so x from its second byte on, AND MARK_CELLS, is
; the place of a column in them: that is asked for each object in every step.
SLOT_SIZE	= 64
SLOTS_AT	= WINDOW_OF($41F500)
MARKS_X		= SLOTS_AT		; 16 columns of 32 pixels: which shots are near, a word for each 16 shots
MARKS_Y		= SLOTS_AT + 8		; and as many rows
.include "marks.inc"
; WINDOW_OF stands behind the equal sign: a .define takes everything behind it for its number, so in front of it nothing would be compared
.assert MARKS_X = WINDOW_OF(FAR_MARKS_X), error, "marks.inc"
.assert MARKS_Y = WINDOW_OF(FAR_MARKS_Y), error, "marks.inc"
.assert shots_of = WINDOW_OF(FAR_SHOTS_OF), error, "marks.inc"
.assert SHOT_CLOCKS = CLOCKS_END - CLOCKS_FIRST, error, "marks.inc"
.assert shots_still = WINDOW_OF(FAR_SHOTS_STILL), error, "marks.inc"
.assert shots_born = WINDOW_OF(FAR_SHOTS_BORN), error, "marks.inc"
.assert held_weapon = WINDOW_OF(FAR_HELD_WEAPON), error, "marks.inc"
.assert held_more = WINDOW_OF(FAR_HELD_MORE), error, "marks.inc"
.assert gun_wary = WINDOW_OF(FAR_GUN_WARY), error, "marks.inc"
.assert missile_bursting = FAR_SHOTS_OF + 2 * 6, error, "memory.inc: the shots 16 to 18 are the original's weapon 6"
.assert shots_living = FAR_SHOTS_OF + shots_all - shots_of, error, "memory.inc: how many shots there are"
.assert SHOT_HEAD = WINDOW_OF(FAR_SHOT_HEAD), error, "marks.inc"
.assert sh_next = SHOT_HAS_NEXT .and sh_type = SHOT_HAS_TYPE, error, "marks.inc"
.assert UNIT = 512, error
NUMBERS_AT	= SLOTS_AT + 16		; 16 rising numbers of 16 bytes (numbers.s)
TRAIL_AT	= SLOTS_AT + 32		; 28 trails of 32 bytes (effects.s)
TRAILS		= 28
SLOTS_END	= SLOTS_AT + TRAILS * SLOT_SIZE
.assert SLOTS_END <= WINDOW_OF($41FC00), error, "Block 15"

; ---- The original's numbers in the unit and the steps of this build: V_n a speed, A_n what changes a speed, n as the original has it in hex;
; T_n steps. (Names, because SPEED and the others take everything behind them for their number.)
; At 60 steps a shot has a clock of 50 of its own: it stands still in one of six frames, counted from its first one, and makes the original's whole step in the
; others. So the files of its acts, which set OWN_CLOCK, have the original's numbers. What he, the effects and his stars do has those of the build.
.if .defined(OWN_CLOCK) .or STEPS = 50
V_80	= POS($80)
V_100	= POS($100)
V_200	= POS($200)
V_3FF	= POS($3FF)
V_400	= POS($400)
V_5FF	= POS($5FF)
V_800	= POS($800)
V_A00	= POS($A00)
V_1400	= POS($1400)
A_10	= POS($10)
A_20	= POS($20)
A_2A	= POS($2A)
A_33	= POS($33)
A_40	= POS($40)
A_55	= POS($55)
A_80	= POS($80)
A_AA	= POS($AA)
A_100	= POS($100)
A_200	= POS($200)
T_4	= 4
T_5	= 5
.else
V_80	= SPEED($80)
V_100	= SPEED($100)
V_200	= SPEED($200)
V_3FF	= SPEED($3FF)
V_400	= SPEED($400)
V_5FF	= SPEED($5FF)
V_800	= SPEED($800)
V_A00	= SPEED($A00)
V_1400	= SPEED($1400)
A_10	= ACCEL($10)
A_20	= ACCEL($20)
A_2A	= ACCEL($2A)
A_33	= ACCEL($33)
A_40	= ACCEL($40)
A_55	= ACCEL($55)
A_80	= ACCEL($80)
A_AA	= ACCEL($AA)
A_100	= ACCEL($100)
A_200	= ACCEL($200)
T_4	= FRAMES(4)		; these two count in every frame
T_5	= FRAMES(5)
.endif

.define FAR_OF(name) $41E000 + name - WINDOW

; Which looks at the button count: the original's 50 a second. At 60 steps the main CPU makes them, between the pictures (src/platform/vblank.s)
.if STEPS = 50
	.define FIRE_HELD pad_held
	.define FIRE_NEW pad_pressed
.else
	.define FIRE_HELD fire_held
	.define FIRE_NEW fire_new
.endif


; ---- Locals, seen through D = WL
WL		= $3300
; What an object's routine may call (effect_new, number_new, smoke_right, object_dies ...) keeps its own in the locals of the engine's walls, which
; are free while an object acts: the page of WL belongs to the compiled routines then. Those of list.s and map.s are not free: they are called here.
WS		= w_left
.assert WS + 34 <= WL && t_8 + 2 <= WL, error, "The engine's variables have reached the weapons' locals"

; ---- Acts: what the walk jumps to
.enum
	DO_FIRST		; the first step of every shot
	DO_GONE		; hits used up: it goes without a word
	DO_STRAIGHT_R		; one for each DIR_*, in its order
	DO_STRAIGHT_L
	DO_STRAIGHT_U
	DO_STRAIGHT_D
	DO_BOTH		; two directions at once
	DO_GUN_2		; Machine Gun, level 2
	DO_GUN_3
	DO_SNAKE		; level 1
	DO_SNAKE_X		; levels 2 and 3, thrown to the side
	DO_SNAKE_Y		; up or down
	DO_FIRE		; Fireball
	DO_MISSILE_X
	DO_MISSILE_Y
	DO_NEMESIS
	DO_NEMESIS_1
	DO_SPUR
	DO_STAY		; Spur's trail
	DO_STAY_HIT
	DO_BUBBLE_1
	DO_BUBBLE_2
	DO_BUBBLE_3
	DO_OTHER		; everything rare: one copy, by its type
	DO_COUNT
.endenum
DO_LAST	= DO_COUNT	; behind the last shot

.global shot_acts, shot_first, shot_other, shot_unlink, shot_set_act, shot_hit, shots_vs_map, shots_vs_objects, shots_vs_boss, shots_act
.global fire_weapons, unmark, marks_all, marks_again, shot_data, stars_step, numbers_step, effects_events, bit_near, low_near
.global shot_ends, trail_new, effect_three, use_ammo, shot_stops, shot_stops_quiet, missile_bursts, missile_smoke, nemesis_smoke, spur_trail, stay_due, bubble_last
.global bubble_thorn, bubble_bounces, missile_walls, bubble_walls, effects_clear, trails_step, view_back

; ---- The numbers of a type, 32 bytes (make_tables.py): first the seven words from sh_bits on
SD_WEAPON	= 14		; 2 * the original's count of weapons, for shots_of
SD_REACH	= 16		; marks: 0 = its cell and those beside it, else how many to each side
SD_MAIN		= 18		; 65536 * 256 / its top speed along its direction, 0 = never moves. For free ones: in x
SD_CROSS	= 20		; the same across, 0 = none. For free ones: in y
SD_FIRST	= 22		; 2 * FIRST_...
SD_SPEED	= 24
SD_LIFE		= 26		; steps from the first act to the one in which it is over
SD_PICTURE	= 28		; its first picture
SD_EXTRA	= 30		; what the type needs: narrower box, free or not (see make_tables.py)
SD_SIZE		= 32
SD_FREE		= $8000		; in SD_EXTRA: moves in any direction
SD_BOTH		= $4000		; along its direction, but forward and back
.global shot_class

; A = a bit of shots_still -> that of the next frame
.macro NEXT_CLOCK
	asl a
	bit #SHOT_CLOCKS
	bne :+
	lda #SHOT_CLOCKS & -SHOT_CLOCKS
:
.endmacro
