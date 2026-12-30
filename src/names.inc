; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The table of names: everything that one part of the game calls or reads in another. One name, one owner, one place.
;
; A file of the game includes it LAST, behind the include files of its own part. Then every name in it is known, and the linker
; finds it: in the owner's files, or, where the owner does not give it, in the empty routines (tools/names/empty.py, names.lib).
; No file declares or defines a name of another part itself. tools/names/check.py --map FILE.map lists the names that a linked
; game took from names.lib, and says when the sources have one all the same.
;
; NAME_OF name, how, owner, users, more, size	; what goes in and out
;	how	FAR	called with jsl, ends in RTL
;		NEAR	called with jsr, ends in RTS. All of it stands in the engine's bank, segment ENGINE
;		CHIP	a variable in on-chip RAM, reached with DB = 0 (or D = its page)
;		CART	a variable in cartridge RAM. Always declared far, so lda name takes the long address by itself: DB is 0 in most of the
;			game, and a short address would read another bank without a word. An owner whose DB is $40 writes lda a:name
;		ROM	an address of data
;	more	a routine: what the empty one answers: C1 carry set, C0 clear, A0 A = 0. A variable: its bytes, 2 if nothing is said
;	size	far, when the owner of a routine declares it so (".global name : far"). ca65 refuses two sizes in one file
; NUMBER_OF name, value, owner, users		; a number that several parts use
; INSTEAD_OF old, new, who, same		; two names for one place or routine: `new` is the one to use, `old` is not. who = the parts that the line concerns.
;	same: both mean the same, bit for bit; names.lib then answers to the old name as well
;
; ALSO_OF "names", owner, users			; names that few files share: each of them declares them itself (.import), nothing here does. The line only
;	says that they go from one part to another. room_[0-9]* stands for all names like that, made by a program
;
; Unless a line says otherwise: SA-1, A16, X16, DB = 0. A, X, Y are lost. FAR wants D = $3000 and keeps it; NEAR wants D = 0 and
; leaves D = 0. Routines whose line says "any D" do not care.
;
; Parts: platform, sound, engine (list, walls, contact, events, what the types do), bosses, pools (small things), player (Quote, camera), weapons,
; script, ui (status display, box, all screens), colour, backgrounds, draw, room (a room is loaded, its blocks change),
; main (the program around it all: modes, order of the calls, saved game).
;
; ---- One place for each value that several parts use; the lines below say it name by name
; life		p_hp, p_hp_most (engine's page, TIME has no part in it). The display and the scripts read and write them there:
;		no copy to keep in step. He can have less than 0 in the step of his death: the display must show that as 0
; equipment	p_equipment. Scripts change it with player_equip, which also ends a flight whose booster is taken away
; game_flags	engine's page: the engine reads it several times a step with D = 0, the scripts a few times
; script_start	in a step (jsr, engine): it asks; script_wanted keeps the number, the last one counts, he
;		stands still from that moment on. script_start_event (jsl, script): it runs now. The program's step_scripts hands the one to
;		the other at the head of the next step: about 8 cycles in a step in which nobody asked. So a script never runs in the middle of
;		the walk over the objects, as in the original, where the event runs after all of them
; story flags	story_flags, the first 1,000 bytes of STORY_FLAGS ($40EC00, the segment SCRIPTBW). flag_test and flag_set for all
; weapons	weapon_type to weapon_ammo (scripts, BWREST, in the order of the saved game) are the truth. hud_weapon is the number of the one in use,
;		nobody else has it. hud_icon, hud_level, hud_ammo, hud_max_ammo are the display's copy (40 bytes on-chip): who changes weapon_*
;		calls weapons_show; a shot writes both numbers itself
; clock of 50	step50, set once a frame by the platform
; camera	view_x, view_y (player: where it wants to be, quake included) become cam_x, cam_y (platform: what this frame shows) in fcamera_show
; air		p_air, p_air_shown in steps of the game. Full = 1200 at 60 steps a second, so one of the display's 100 % is 12, not TIME(10) = 10
.ifndef NAMES_INC
NAMES_INC = 1
.p816

.macro NAME_OF name, how, owner, users, more, size
	.ifndef name
	.if .xmatch({how}, {CART})
	.global name : far
	.elseif .not .blank({size})
	.global name : size
	.else
	.global name
	.endif
	.endif
.endmacro
.macro NUMBER_OF name, value, owner, users
	.ifdef name
	.assert name = value, error, .concat("src/names.inc has another value for ", .string(name))
	.else
name	= value
	.endif
.endmacro
.macro INSTEAD_OF old, new, who, same
.endmacro
.macro ALSO_OF names, owner, users
.endmacro

; ================================================================ platform
NAME_OF game_init, FAR, "main", "platform"				; once, while the first packet is open
NAME_OF game_frame, FAR, "main", "platform"			; every frame
NAME_OF pad_held, CHIP, "platform", "player weapons ui main engine"	; buttons of this frame, PAD_*
NAME_OF pad_pressed, CHIP, "platform", "player weapons script ui main engine"	; those that are new in this frame
NAME_OF fire_held, CHIP, "platform", "weapons main engine"	; BUTTON_FIRE at the last of the original's 50 looks a second (src/platform/sa1.s, packet_begin)
NAME_OF fire_new, CHIP, "platform", "weapons main engine"	; ... and is it new in this frame's step
NAME_OF step50, CHIP, "platform", "script ui weapons colour backgrounds main bosses engine pools player draw"	; THE clock of 50: 1 in five of six frames, 0 in the sixth, the same all through a frame
NAME_OF steps_left, CHIP, "platform", "main engine bosses"		; how long that clock still runs: the pause gives it back with step50. 4, 3, 2, 1, 0 in the frames that count, 5 in the one that does not
NAME_OF pad_last, CHIP, "platform", "main"				; buttons of the last frame, from which pad_pressed is made
NAME_OF pad_words, CART, "platform", "ui", 16				; what each button of the controller means (buttons.inc), by its bit: R, L, X, A; START, SELECT, Y, B
NAME_OF fpad_layout, FAR, "platform", "ui"			; pad_words has changed. A = PAD_CHOSEN: a button that is held means nothing until it is let go; 0: it goes on with its new meaning
NAME_OF pkt_base, CHIP, "platform", "sound ui colour backgrounds bosses draw main"	; the packet that is being filled, its place in bank $40
NAME_OF cam_x, CHIP, "platform", "weapons colour backgrounds bosses draw main engine ui"	; the room pixel at the left edge of the screen, as fcamera_show got it. Everything that is drawn counts from here
NAME_OF cam_y, CHIP, "platform", "weapons colour backgrounds bosses draw main engine ui"
NAME_OF cam_max_x, CHIP, "platform", "room main"			; highest place of the camera
NAME_OF cam_max_y, CHIP, "platform", "backgrounds room main"
NAME_OF room_w, CHIP, "platform", "bosses ui room"			; size of the room in blocks
NAME_OF room_h, CHIP, "platform", "backgrounds ui room"
NAME_OF room_attrs, CHIP, "platform", "ui", 3			; long pointer: the kind of each block number of this room
NAME_OF bg2_x, CHIP, "platform", "colour backgrounds bosses ui"		; place of layer 2 in this frame. backgrounds writes it
NAME_OF bg2_y, CHIP, "platform", "colour backgrounds bosses ui"
NAME_OF bg3_x, CHIP, "platform", "backgrounds"		; ... of layer 3, the text's
NAME_OF bg3_y, CHIP, "platform", "backgrounds"
NAME_OF level_layer, CHIP, "platform", "colour backgrounds bosses main"
NAME_OF level_shift, CHIP, "platform", "backgrounds"		; pixels that the room's layer stands further left than the camera has it
NAME_OF fcamera_show, FAR, "platform", "main room colour"		; X, Y = view_x, view_y. Before all sprites
NAME_OF map_valid, CHIP, "platform", "colour"			; 0 = fcamera_show draws the whole map of the level next time
NAME_OF froom_load, FAR, "platform", "room"			; X = room descriptor, A = its bank. Dark packet only
NAME_OF fmap_set_block, FAR, "platform", "room main"			; X, Y = column, row, A = block: the picture of one block
NAME_OF fmap_in_front, FAR, "platform", "engine"			; all blocks of the room stand in front of things from now on
NAME_OF fscreen_set, FAR, "platform", "ui room main"		; A = brightness 0-15, or $80 = dark, or SLOW with a brightness: the picture before stays until this packet is through
NAME_OF scene_rises, FAR, "platform", "main", , far		; in the first dark packet of the opening: its scene comes up out of the dark as behind the screen at power-on
NAME_OF screen_wanted, CHIP, "platform", "ui main"			; what it was called with last
NAME_OF fupload, FAR, "platform", "ui colour backgrounds bosses draw room weapons", C0	; up_src, up_bank, up_dest, up_size, A = UP_*. Carry set = refused
NAME_OF farena_take, FAR, "platform", "ui backgrounds bosses draw", C1	; A = bytes. Out: X = place in bank $40; carry set = none left
NAME_OF up_src, CHIP, "platform", "ui colour backgrounds bosses draw room weapons"
NAME_OF up_bank, CHIP, "platform", "ui colour backgrounds bosses draw room weapons"
NAME_OF up_dest, CHIP, "platform", "ui colour backgrounds bosses draw room weapons"
NAME_OF up_size, CHIP, "platform", "ui colour backgrounds bosses draw room weapons"
NAME_OF up_left, CHIP, "platform", "ui bosses draw backgrounds colour"		; bytes that this vertical blank can still carry. A job of UP_SAVE_... takes SAVE_COST more (platform.inc)
NAME_OF fsprite16, FAR, "platform", "ui backgrounds bosses weapons"	; X, Y = place on the screen, A = tile word, spr_who
NAME_OF fsprite8, FAR, "platform", "ui backgrounds bosses weapons"
NAME_OF spr_who, CHIP, "platform", "bosses draw ui weapons"	; WHO_*: who gives way when a line is full
NAME_OF spr_tile, CHIP, "platform", "bosses"
NAME_OF oam_next, CHIP, "platform", "bosses draw backgrounds main ui"
NAME_OF oam_end, CHIP, "platform", "bosses backgrounds"		; the end of the 128 entries
NAME_OF oam_high, CHIP, "platform", "backgrounds draw ui", 32		; the high table that is being filled
NAME_OF spr_counting, CHIP, "platform", "bosses"		; not 0: count every sprite, so take the slow way
NAME_OF high_word, ROM, "platform", "bosses draw backgrounds"	; the word of oam_high for an entry
NAME_OF high_small, ROM, "platform", "bosses draw backgrounds"
NAME_OF high_left, ROM, "platform", "bosses"
NAME_OF high_small_left, ROM, "platform", "bosses"
NAME_OF oam_limit, CHIP, "platform", "bosses"			; where the quick way of adding a sprite ends
NAME_OF pl_tmp, CHIP, "platform", "sound draw", 5			; scratch: any routine may change it
ALSO_OF "SAVE_PROOF", "platform", "ui"
; Saved games: A = KIND_*
NAME_OF fsave_look, FAR, "platform", "ui main", C0			; carry set = there is one
NAME_OF fsave_load, FAR, "platform", "ui", C0			; into SAVE_IMAGE. Carry clear = there is none
NAME_OF fsave_take, FAR, "platform", "ui"				; the same, right after fsave_look has found it: nothing is checked again
NAME_OF fsave_start, FAR, "platform", "ui", C0			; begins to write SAVE_IMAGE. Carry set = one is still being written
NAME_OF fsave_step, FAR, "platform", "ui", C0			; once a frame. Carry set = still writing
NAME_OF fsave_finish, FAR, "platform", "ui"
NAME_OF fxpak_key, ROM, "platform", "ui"				; four bytes: 0 until src/join/finish.sh writes the FXPak key
NAME_OF fsave_erase, FAR, "platform", "ui"				; the block of KIND A is empty then, in one frame
NAME_OF save_state, CHIP, "platform", "ui"				; 0 = nothing is being written
NAME_OF save_result, CHIP, "platform", "ui"
NAME_OF save_mended, CART, "platform", "ui"				; not 0: a damaged copy of a saved game was written again and read back: MENDED_*. Whoever tells of it makes it 0
NAME_OF save_size, CHIP, "platform", "ui"				; bytes in the block looked at last
INSTEAD_OF tick, step50, "weapons", same
INSTEAD_OF ticks, step50, "colour"
INSTEAD_OF camera_x, cam_x, "weapons", same
INSTEAD_OF camera_y, cam_y, "weapons", same
NAME_OF sh_busy, CHIP, "platform", "main"					; the last frame's busy time in 16 cycles
NAME_OF sh_clock, CHIP, "platform", "main ui"				; CLOCK_* of src/main/clock.inc: how many of the limits this frame has passed. Counted by line_irq (src/platform/vblank.s)

; ================================================================ sound
NAME_OF fsound_effect, FAR, "sound", "script ui main"		; A = the original's number. Any D. Changes A, X. The step uses sound_new instead
NAME_OF fsound_step_events, FAR, "sound", "main"			; X = event_end: the sounds among the events of the step. Any D
NAME_OF fsound_music, FAR, "sound", "main"				; A = song, 0 = silence
NAME_OF fsound_music_back, FAR, "sound", "script main"		; the song before goes on where it stopped
NAME_OF fsound_music_fade, FAR, "sound", "script main"
NAME_OF fsound_loop, FAR, "sound", "script bosses main"		; A = LOOP_*: the endless sound
NAME_OF fsound_set, FAR, "sound", "main"				; A = soundtrack, + SOUND_INTROS
NAME_OF fsound_stop, FAR, "sound", "main bosses"			; A = the original's number: this effect stops
NAME_OF fsound_effects_stop, FAR, "sound", "main"
NAME_OF fsound_room, FAR, "sound", "room"				; A = the room whose loading begins: the sounds that only it needs. Changes A, X
NAME_OF fsound_weapon, FAR, "sound", "main script"		; A = a weapon that he gets, the original's number. Changes A, X
NAME_OF fsound_pause, FAR, "sound", "main"				; A = 1 music waits, 0 it goes on
NAME_OF sound_reprises, ROM, "sound", "main"				; ... in which song 42 is a song of its own
NAME_OF sound_there, ROM, "sound", "main"				; a word: the soundtracks in this ROM, bit 0 Original, bit 1 Retro, bit 2 Modern
NAME_OF sound_packet, NEAR, "sound", "platform"			; D = $3000, bank 0: the requests of the frame into the packet
NAME_OF sound_clear, NEAR, "sound", "platform"			; main CPU, before the first interrupt
NAME_OF sound_boot, NEAR, "sound", "platform"			; main CPU
NAME_OF sound_take, NEAR, "sound", "platform"			; main CPU
NAME_OF sound_main, NEAR, "sound", "platform"			; main CPU
NAME_OF start_sound_boot, FAR, "sound", "platform", , far	; main CPU, A8, D = 0, on the screen at power-on: once, in the dark
NAME_OF start_sound_play, FAR, "sound", "platform", , far	; ... once, with the first letter
NAME_OF start_sound_frame, FAR, "sound", "platform", , far	; ... in every picture, A = how loud, 15 to 0
NAME_OF start_sound_end, FAR, "sound", "platform", , far	; ... once, when it is dark again
NAME_OF snd_state, CHIP, "sound", "main"				; low byte = the endless sound, LOOP_*
NAME_OF song_now, CHIP, "sound", "main"				; number of the song that plays, for the saved game
NAME_OF song_old, CHIP, "sound", "main"				; ... and of the one before it, + $8000 when song_now has been told to fade

; ================================================================ engine: objects, walls, contact, events
NAME_OF engine_start, NEAR, "engine", "main room"			; an empty world
NAME_OF engine_forgets, NEAR, "engine", "main"			; a game begins, new or saved: what the original forgets then
NAME_OF engine_step, NEAR, "engine", "main"			; one step of the game: calls the step_* below in the original's order
NAME_OF engine_stands, NEAR, "engine", "main"			; a step in which a script holds the game: what its commands deleted goes, what they made is not seen yet
NAME_OF make_maps, NEAR, "engine", "room"				; from BLOCK_MAP, TILE_KINDS, map_width, map_height
NAME_OF list_start, NEAR, "engine", "room"				; no objects at all
NAME_OF create_object, NEAR, "engine", "player weapons room", C1	; A = type, Y = first place of the original's list; new_*. Out: X = handle; carry set = full, X = 0
NAME_OF object_delete, NEAR, "engine", "weapons"		; X = handle. Keeps X
NAME_OF object_become, NEAR, "engine", "weapons"		; X = handle, A = type. Keeps X
NAME_OF object_hit_box, NEAR, "engine", ""			; X = handle, t_1 to t_4 = front, top, back, bottom in pixels
NAME_OF rewards_top, CART, "engine", "weapons"				; REWARD_SIZE * so many beaten objects still have to leave something (src/weapons/drops.s). A new room has none
NAME_OF object_shake, NEAR, "engine", "weapons"		; X = handle, A = steps
NAME_OF object_rest, NEAR, "engine", ""			; X = handle. Keeps X
NAME_OF object_wake, NEAR, "engine", "weapons"
NAME_OF object_of_event, NEAR, "engine", "player", C1	; A = event. Out: X = handle of the first living object with it; carry set = none. Any D
NAME_OF list_sweep, NEAR, "engine", "weapons"				; takes what is gone out of the list
NAME_OF event_new, NEAR, "engine", "player weapons", C1	; A = kind EVENT_*, Y = number. Out: X = its place in EVENTS; carry set = no room
NAME_OF sound_new, NEAR, "engine", "player weapons"	; A = the original's number: a sound of this step
NAME_OF event_end, CHIP, "engine", "weapons main"			; bytes used in EVENTS
NAME_OF player_hurt, NEAR, "engine", "player"		; A = life lost
NAME_OF script_start, NEAR, "engine", "player weapons"	; A = event: it is asked for and runs from the head of the next step on; the last one counts
NAME_OF script_wanted, CHIP, "engine", "player main ui"		; its number, 0 = none. step_scripts gives it to script_start_event and clears it
NAME_OF set_tile, NEAR, "engine", "player weapons room"	; A = block, X, Y = column, row: maps and walls; an EVENT_TILE for the picture
NAME_OF change_tile, NEAR, "engine", "room"		; the same with three clouds of smoke
NAME_OF change_column, NEAR, "engine", ""			; the same for t_4 tiles from row Y down
NAME_OF void_boxes, NEAR, "engine", "room weapons"
NAME_OF random_between, NEAR, "engine", "player weapons", A0	; A = random(X, Y), both included. Any D. The order of the calls is the original's
NAME_OF random_next, NEAR, "engine", "weapons", A0			; A = the generator's next 15 bits, for who wants no range
NAME_OF frandom_between, FAR, "engine", "backgrounds room", A0	; the same from another bank
NAME_OF random_below, NEAR, "engine", "player", A0
NAME_OF sine_times, NEAR, "engine", "weapons", A0		; A = angle, w_1 = length
NAME_OF cosine_times, NEAR, "engine", "weapons", A0
NAME_OF seed, CHIP, "engine", "main", 4				; of the random generator
NAME_OF new_x, CHIP, "engine", "player weapons room main", 4	; what create_object, shot_new and effect_new take
NAME_OF new_y, CHIP, "engine", "player weapons room main", 4
NAME_OF new_xspeed, CHIP, "engine", "player weapons room"
NAME_OF new_yspeed, CHIP, "engine", "player weapons room"
NAME_OF new_dir, CHIP, "engine", "player weapons room"
NAME_OF new_parent, CHIP, "engine", "player weapons room"
NAME_OF map_width, CHIP, "engine", "player weapons room"		; blocks
NAME_OF map_height, CHIP, "engine", "player weapons room"
NAME_OF map_pitch, CHIP, "engine", "player weapons"		; bytes of a row in WALL_MAP
NAME_OF map_right, CHIP, "engine", "weapons"
NAME_OF map_bottom, CHIP, "engine", "weapons"
NAME_OF missile_bursting, CART, "weapons", ""		; how many plain missiles burst at this moment: the weapons' count of the living shots 16 to 18
NAME_OF water_moves, CHIP, "engine", "player room"		; not 0: the room has a level of water
NAME_OF water_y, CHIP, "engine", "player backgrounds colour", 4
; The step's other parts. Each belongs to another folder
NAME_OF step_scripts, NEAR, "main", "engine"			; script_wanted, then script_step in a frame of step50
NAME_OF step_player, NEAR, "player", "engine main"
NAME_OF step_boss, NEAR, "bosses", "engine"
NAME_OF boss_after, NEAR, "bosses", "engine"			; behind the second walk: Quote against the parts of a boss, the parts against the map
NAME_OF step_player_walls, NEAR, "player", "engine main"		; p_touch is 0 before
NAME_OF step_shots, NEAR, "weapons", "engine"
NAME_OF step_effects, NEAR, "weapons", "engine"
; Asked by the scripts. FAR; direction = DIR_*, the number of the script itself is in script_dirparam
NAME_OF obj_state, FAR, "engine", "script"				; <ANP	A = event, X = state, Y = direction. Only the first living object with it
NAME_OF obj_change, FAR, "engine", "script"			; <CNP	A = event, X = type, Y = direction. All with it
NAME_OF obj_delete, FAR, "engine", "script"			; <DNP	A = event. All with it, their flags set
NAME_OF obj_delete_type, FAR, "engine", "script bosses"			; <DNA	A = type. With smoke
NAME_OF obj_unborn, FAR, "engine", "script"				; <PRI	what had no turn yet in this room is not seen before the game goes on
NAME_OF obj_move, FAR, "engine", "script"				; <MNP	A = event, X, Y = column, row, direction in script_direction
NAME_OF obj_type_lives, FAR, "engine", "script", C0		; <NCJ	A = type. Carry set = one is there
; Bosses
NAME_OF obj_boss_state, FAR, "bosses", "script"			; <BOA	A = state
NAME_OF obj_boss_bar, FAR, "bosses", "script"			; <BSL	A = event of the object whose life the bar shows, 0 = the room's boss
NAME_OF boss_life, FAR, "bosses", "ui"				; hud_boss = the life that the bar shows now. While there is a bar
NAME_OF camera_on_boss, FAR, "bosses", "script"			; <FOB	A = part, X = divisor. Ends in camera_on_point
NAME_OF boss_start, FAR, "bosses", "room"				; A = the boss of the room, 0 to 9 (0 = none). Every room, behind engine_start. With a boss it empties the parts and the boss's own memory; without one it touches nothing: Oside and Cent have blocks there
NAME_OF boss_there, CHIP, "bosses", "weapons draw main"		; 0 = no boss in this room
NAME_OF boss_sleeps, CHIP, "bosses", "weapons"			; not 0 = he waits for the script, and no shot can hit him
NAME_OF boss_records, CART, "bosses", "weapons", 2560	; 20 records like those of objects
NAME_OF draw_boss, FAR, "bosses", "main"				; the parts of a boss, behind all objects. Behind draw_camera, D = the drawing's page
NAME_OF boss_mark, CART, "bosses", "main"			; the drawing's next entry behind the last object: his row on the floor stands behind what comes later (boss_front)
NAME_OF boss_waits, FAR, "bosses", "main"			; a screen stands in front of the room: his body stays on layer 2
NAME_OF boss_bar, CHIP, "bosses", "weapons"			; handle of the record whose life the bar shows, 0 = nobody's

; ================================================================ player: Quote and the camera
; He keeps what the engine and he read in every step: life, equipment, flags of the game. One page, D = $3400 reaches all of it.
NAME_OF p_x, CHIP, "engine", "player weapons draw backgrounds main", 4	; his middle
NAME_OF p_y, CHIP, "engine", "player weapons draw backgrounds main", 4
NAME_OF p_xspeed, CHIP, "engine", "player weapons"
NAME_OF p_yspeed, CHIP, "engine", "player weapons"
NAME_OF p_dir, CHIP, "engine", "player weapons main draw"
NAME_OF p_touch, CHIP, "engine", "player draw"
NAME_OF p_flags, CHIP, "engine", "player weapons main draw"
NAME_OF p_unit, CHIP, "engine", "player main draw"
NAME_OF p_invincible, CHIP, "engine", "player"
NAME_OF p_question, CHIP, "engine", "player weapons"
NAME_OF p_hp, CHIP, "engine", "player weapons script ui main"	; LIFE, the only place. Below 0 in the step of his death
NAME_OF p_hp_most, CHIP, "engine", "player script ui main"		; ... and the most that he can have
NAME_OF p_equipment, CHIP, "engine", "player weapons script ui main draw"	; EQUIP_*, the only place. To change it: player_equip
NAME_OF game_flags, CHIP, "engine", "player weapons script main colour"	; GAME_*, the only place
NAME_OF p_up, CHIP, "player", "weapons engine draw"				; not 0: he looks up
NAME_OF p_down, CHIP, "player", "weapons engine draw"				; ... down, in the air
NAME_OF p_air, CHIP, "player", "ui"				; AIR, the only place. It counts steps of the game: full = 1000 * STEPS / 50 = 1200 at 60 steps a second (player.inc)
NAME_OF p_air_shown, CHIP, "player", "ui"				; steps for which it is still shown
NAME_OF p_exp_shown, CHIP, "player", "weapons"			; experience without a number yet: who gives some adds it
NAME_OF p_stars, CHIP, "weapons", "weapons main"		; stars of the Whimsical Star, 0 to 3. In the window at block 15 ($41:E000): others use SHOTS_FAR + p_stars (main.inc)
NAME_OF view_x, CHIP, "player", "main bosses room draw"				; the camera's place after step_view, for fcamera_show
NAME_OF view_y, CHIP, "player", "main bosses room draw"
NAME_OF draw_x, CHIP, "player", "main draw colour"			; room pixel of his picture's upper left corner. What he carries is placed from here
NAME_OF draw_y, CHIP, "player", "main draw colour"
NAME_OF p_frame, CHIP, "player", "main draw engine"
NAME_OF p_shown, CHIP, "player", "main draw"			; 0: he is not drawn in this picture
NAME_OF step_view, NEAR, "player", "main weapons"			; camera, picture, where he is drawn. After step_effects
NAME_OF player_look, FAR, "player", "script"			; <MYD	A = direction 0-3. Any D, like all of these
NAME_OF player_look_at, FAR, "player", "script"			; <MYD	A = event
NAME_OF player_push, FAR, "player", "script"			; <MYB	A = DIR_LEFT or DIR_RIGHT
NAME_OF player_push_from, FAR, "player", "script"			; <MYB	A = event
NAME_OF player_stop, FAR, "player", "script"			; <MM0
NAME_OF player_hide, FAR, "player", "script"			; <HMC
NAME_OF player_show, FAR, "player", "script"			; <SMC
NAME_OF player_steady, FAR, "player", "script"			; <PRI: he does not blink any more
NAME_OF player_place, FAR, "player", "script room main"		; <MOV	A = column, X = row
NAME_OF player_unit, FAR, "player", "script main"			; <UNI	A = 0 to 2
NAME_OF player_new, FAR, "player", "script main"			; <INI
NAME_OF player_start, FAR, "player", "room"			; a room begins. Then player_place, then camera_place
NAME_OF player_equip, FAR, "player", "script main"			; <EQ+, <EQ-	A = the new equipment
NAME_OF player_heal, FAR, "player", "script ui"			; <LI+	A = life
NAME_OF player_away, CHIP, "player", "script"			; not 0 = he looks away. The end of a script clears it
NAME_OF player_up, CHIP, "player", "script"			; KEY clears it
NAME_OF player_shock, CHIP, "player", "script"			; = p_invincible. The start of a script, KEY and PRI clear it
NAME_OF player_on_floor, CHIP, "player", "script"			; not 0 = he stands, for <WAS
NAME_OF camera_on_player, FAR, "player", "script main"			; <FOM	A = divisor
NAME_OF camera_on_object, FAR, "player", "script"			; <FON	A = event, X = divisor
NAME_OF camera_on_point, FAR, "player", "bosses"			; A = divisor, X = place in bank $40 of x and y (4 bytes each)
NAME_OF camera_quake, FAR, "player", "script main bosses engine"		; <QUA	A = steps: weak
NAME_OF camera_quake_strong, FAR, "player", "main bosses engine"		; ... strong
NAME_OF camera_place, FAR, "player", "room main"			; at once on Quote, or where the still picture of the room's first script has it
NAME_OF camera_scene, FAR, "player", "room"			; A = room: in a scene without Quote it stands at a place of its own
NAME_OF camera_event, FAR, "player", "script"			; A = event, X = room * 2: a script begins. Whom does the camera go with in it?
NAME_OF tile_break, FAR, "player", "weapons"			; X, Y = column, row: a block that shots break
INSTEAD_OF quake_small, camera_quake, "backgrounds"		; the player's camera has the quakes, as the original's routine 0x40EE70
INSTEAD_OF quake_large, camera_quake_strong, "backgrounds"
INSTEAD_OF quake_stop, player_new, "backgrounds"
INSTEAD_OF quake_step, step_view, "backgrounds"
INSTEAD_OF quake_x, view_x, "backgrounds"				; the quake is in there
INSTEAD_OF quake_y, view_y, "backgrounds"

; ================================================================ weapons
NAME_OF weapons_start, NEAR, "weapons", "room"			; a room begins: no shots, effects, numbers
NAME_OF shot_make, NEAR, "weapons", "engine", C1			; A = type, X = DIR_*, new_x, new_y. Out: Y = the shot; carry set = all are in use
NAME_OF shots_clear, NEAR, "weapons", "room script engine"
NAME_OF effect_new, NEAR, "weapons", "player main engine"		; A = type, X = the original's direction number, new_x, new_y
NAME_OF number_new, NEAR, "weapons", "player engine"		; A = value, X = handle, or NUMBER_PLAYER
NAME_OF number_behind, NEAR, "weapons", "main"			; X = handle of an object that has shaken: its damage rises
NAME_OF object_dies, NEAR, "weapons", "engine"			; X = handle: sound, smoke, drops, flag, number
NAME_OF object_kill, NEAR, "weapons", "engine"			; X = handle: it dies in this step's step_shots (the original's "alive |= 8")
NAME_OF drop_reward, NEAR, "weapons", "engine"			; new_x, new_y, A = experience: a heart, missiles or the experience, as a beaten object leaves them
NAME_OF smoke_right, NEAR, "weapons", "engine"			; new_x, new_y, A = spread in pixels, X = clouds
NAME_OF smoke_up, NEAR, "weapons", "engine"
NAME_OF death_early, NEAR, "weapons", "player engine"		; behind player_hurt, by whoever calls it before the walk over the objects is at its end: the smoke of his death, if he died of it. D = 0
NAME_OF object_smokes, NEAR, "weapons", "engine"			; X = handle: the sound and the smoke of its death, nothing else (<DNA). D = 0. Keeps X
NAME_OF blade_or_missile, NEAR, "weapons", "engine", C0		; carry set while one flies
NAME_OF weapon_exp_add, NEAR, "weapons", "main engine"		; A = amount
NAME_OF weapon_exp_lose, NEAR, "weapons", "main engine"		; A = life lost
NAME_OF missiles_add, NEAR, "weapons", "main engine"		; A = number
NAME_OF ammo_full, NEAR, "weapons", "engine"
NAME_OF stars_start, NEAR, "weapons", "main"
NAME_OF stars_place, NEAR, "weapons", "player engine"		; the three stars are where he is (player_place). DB = 0, any D. Changes A, Y
NAME_OF weapon_next, NEAR, "weapons", "main"
NAME_OF weapon_previous, NEAR, "weapons", "main"
NAME_OF effects_events, NEAR, "weapons", "main"			; what the events ask for: effects, numbers, experience, missiles
NAME_OF stars_step, NEAR, "weapons", "engine"				; behind step_player

; ================================================================ script
NAME_OF script_init, FAR, "script", "main"				; once after power-on, behind ui_init
NAME_OF script_step, FAR, "script", "main ui"			; in a frame of step50, before ui_begin
NAME_OF script_start_event, FAR, "script", "main room"		; A = event: this script runs now; whatever ran before is over. In the step: script_start
NAME_OF script_go_on, FAR, "script", "room ui main"		; an entry that came back with carry clear is finished
NAME_OF script_answer, FAR, "script", "ui main"			; the same, and the script jumps to event A
NAME_OF script_language, FAR, "script", "main ui"			; A = language
NAME_OF script_room, FAR, "script", "main room"			; A = room: its scripts from now on
NAME_OF script_new_game, FAR, "script", "main"			; no flags, items, weapons, maps. Life 3
NAME_OF stage_record, FAR, "script", "room main"			; A = room. Out: X = its record in bank ^DATA_STAGES
NAME_OF script_locks, FAR, "script", "ui", A0				; A = number of an event. Out: carry set = it begins by taking the controls
NAME_OF flag_test, FAR, "script", "player room main engine", A0	; A = number. Out: Z clear = set
NAME_OF flag_set, FAR, "script", "weapons engine main"	; A = number
NAME_OF flag_clear, FAR, "script", "main"
NAME_OF weapons_show, FAR, "script", "weapons main"		; weapon_* to the status display: after every change that is not a shot
NAME_OF weapon_values, FAR, "script", "weapons ui"			; the experience only
NAME_OF script_mode, CHIP, "script", "main ui room player"		; 0 = no script
NAME_OF script_value, CHIP, "script", "ui"			; steps of a <WAI
NAME_OF script_dirparam, CHIP, "script", "engine main"
NAME_OF script_direction, CHIP, "script", "engine"
NAME_OF script_stopped, CHIP, "script", "main"
NAME_OF script_stop, FAR, "script", ""				; X = a text in the scripts' bank, A = opcode: for a command that no script of the game runs
NAME_OF weapon_type, CART, "script", "weapons main draw", 16		; WEAPONS, the only place: 8 words each, type 0 ends the list. This block, the four
NAME_OF weapon_level, CART, "script", "weapons main draw", 16		; behind it, items, teleporter and maps stand in the order of the saved game; the flags are elsewhere
NAME_OF weapon_xp, CART, "script", "weapons main", 16
NAME_OF weapon_max_ammo, CART, "script", "weapons main", 16
NAME_OF weapon_ammo, CART, "script", "weapons main", 16
NAME_OF inventory, CART, "script", "main ui", 64			; ITEMS words, 0 ends the list
NAME_OF teleporter, CART, "script", "main ui", 32			; pairs: place, event
NAME_OF seen_maps, CART, "script", "main ui", 16			; a bit per room
NAME_OF story_flags, CART, "script", "main", 1000			; FLAGS, the only place: bit n & 7 of byte n >> 3. Use flag_test, flag_set
NAME_OF skip_flags, CART, "script", "main", 8
NAME_OF item_selected, CART, "script", "ui main"
NAME_OF jars_more, CART, "script", "main ui"				; jars of Jellyfish Juice besides the one in the list, 0 to 3
NAME_OF script_strings, CART, "script", "main", 4			; long pointer to the list of texts of the language
NAME_OF script_over, FAR, "script", "main"				; the script that runs ends as with <END, box closed
NAME_OF script_page, CHIP, "script", "main"				; whose scripts script_start_event looks through: number of a room or PAGE_SCRIPTS_*, * 2

; ================================================================ ui: status display, box, screens
NAME_OF ui_init, FAR, "ui", "main"					; a dark packet with room for about 7 KB
NAME_OF ui_begin, FAR, "ui", "main"				; after the scripts, before the game's sprites
NAME_OF ui_end, FAR, "ui", "main"					; last of all
NAME_OF ui_pressed, CHIP, "ui", "script"				; buttons since the last step of 50
NAME_OF ui_sound, CHIP, "ui", "main"				; sounds it asks for, a bit each
NAME_OF health_shown, CHIP, "ui", "engine player script main"	; the life that the display shows: it falls slowly behind p_hp. Who heals him sets it as well (0x419C60)
NAME_OF menu_on, CHIP, "ui", "main script room draw"				; the open screen, 0 = none
NAME_OF menu_frame, FAR, "ui", "main", C0, far			; first in each frame. Carry set = this frame is done
NAME_OF menu_pause_open, FAR, "ui", "main", C0, far		; START. Carry set = the pause begins, and the frame is its first
NAME_OF menu_pause_step, FAR, "ui", "main", A0, far		; in each frame of it, before the picture. A = new buttons. Out: A = 0, 1 = the game goes on, 2 = to the title
NAME_OF pause_prompts, FAR, "ui", "main", , far			; ... once in each of its frames, before the picture
NAME_OF menu_pause_draw, FAR, "ui", "main", , far		; ... and behind the picture
NAME_OF menu_picture, FAR, "ui", "main", , far			; the picture of the open screen without a step of it
NAME_OF cells_new_room, FAR, "ui", "main"				; in the dark frame that sends a new room's colours, behind them
NAME_OF menu_opening_over, FAR, "ui", "main", , far		; right after menu_opening_open: the opening ends in its first step
NAME_OF menu_items_open, FAR, "ui", "main", , far
NAME_OF menu_title_open, FAR, "ui", "main", , far
NAME_OF menu_load_open, FAR, "ui", "main", , far
NAME_OF menu_load_used, FAR, "ui", "main", C0, far			; the game that was used last, without a screen. Carry clear = there is none
NAME_OF menu_load_seen, FAR, "ui", "main", , far			; <LDP, inside game_load: the same, right after fsave_look has found it
NAME_OF menu_save_open, FAR, "ui", "main", , far
NAME_OF menu_save_own, FAR, "ui", "main", C0, far			; <SVP: the game in play goes into its own place. Carry clear = it has none, or the player wants another: the list
NAME_OF menu_save_write, FAR, "ui", "main", , far			; ... in each frame until menu_save_done, behind the picture: some steps of it
NAME_OF menu_save_done, FAR, "ui", "main", A0, far			; ... and before the next one. A = 0 not yet, 1 written, 2 failed: the list opens and says so
NAME_OF files_own, CART, "ui", "main"				; the place of the game in play, bit 15 = none: a new game
NAME_OF menu_options_open, FAR, "ui", "main", , far
NAME_OF menu_map_open, FAR, "ui", "main", , far
NAME_OF menu_warp_open, FAR, "ui", "main", , far
NAME_OF menu_credits_open, FAR, "ui", "main", , far
NAME_OF settings_load, FAR, "ui", "main", , far			; once after power-on, before the first song
NAME_OF settings_save, FAR, "ui", "main", , far
NAME_OF set_soundtrack, CART, "ui", "main"
NAME_OF set_credits_song, CART, "ui", "main"
NAME_OF set_language, CART, "ui", "main script"
NAME_OF set_soft_flashes, CART, "ui", "colour main"
NAME_OF set_text_speed, CART, "ui", "main"
NAME_OF set_numbers_off, CART, "ui", "weapons main draw"
NAME_OF set_best_time, CART, "ui", "main", 4
NAME_OF set_jars, CART, "ui", "script"
NAME_OF set_last_slot, CART, "ui", "main"
NAME_OF points_due, CART, "ui", "platform"				; not 0: the rest of this frame is for the next big picture of the credits (src/ui/points.s)
NAME_OF points_run, FAR, "ui", "platform", , far			; ... and this unpacks it until the main CPU takes the packet
NAME_OF box_open, FAR, "ui", "script"				; A = BOX_*
NAME_OF box_close, FAR, "ui", "script main"
NAME_OF box_reset, FAR, "ui", "script"
NAME_OF box_jump, FAR, "ui", "script"
NAME_OF box_clear, FAR, "ui", "script"
NAME_OF box_say, FAR, "ui", "script", C1				; X = address, A = bank. Carry set = go on in this turn
NAME_OF box_number, FAR, "ui", "script"				; A = number
NAME_OF box_set_face, FAR, "ui", "script"				; A = face, 0 = none
NAME_OF box_whole, FAR, "ui", "script"
NAME_OF box_ask, FAR, "ui", "script"
NAME_OF box_asked, FAR, "ui", "script", A0				; Out: A = $FFFF not yet, 0 No, 1 Yes
NAME_OF box_picture, FAR, "ui", "script"				; A = as <GIT gives it
NAME_OF box_cursor, FAR, "ui", "script"				; A = 1 while the script waits for a button
NAME_OF box_turn, FAR, "ui", "script", C1				; carry set = the next command
NAME_OF box_text, CHIP, "ui", "script", 4
NAME_OF box_next_whole, CART, "ui", "script"
NAME_OF box_on, CHIP, "ui", "player"
NAME_OF box_high, CHIP, "ui", "player"
NAME_OF box_face, CHIP, "ui", "player"					; 0 = none
NAME_OF turn_clock, CHIP, "ui", "script"
NAME_OF cursor_time, CHIP, "ui", "script"
NAME_OF fade_out, FAR, "ui", "script main"				; A = direction as in the scripts
NAME_OF fade_in, FAR, "ui", "script main"
NAME_OF fade_busy, CHIP, "ui", "script main"
NAME_OF fade_state, CHIP, "ui", "player script main"		; FADE_*
NAME_OF fade_full, FAR, "ui", "main", , far			; faded out at once, with every cell covered
NAME_OF load_light, FAR, "ui", "main", , far			; how a room is loaded. Out: A = for fscreen_set: slow behind a fade that covers the screen, else dark
NAME_OF load_light_first, FAR, "ui", "room", , far		; the same for the loader's first packet, whose own picture comes before its transfers
NAME_OF fade_redraw, CHIP, "ui", "script main"
NAME_OF name_show, FAR, "ui", "script main"			; X = address, A = bank
NAME_OF u_ptr, CHIP, "ui", "script", 4				; scratch of the interface: nothing in it survives a call
NAME_OF u_a, CHIP, "ui", "script"
NAME_OF u_b, CHIP, "ui", "script"
NAME_OF u_c, CHIP, "ui", "script"
NAME_OF hud_locked, CHIP, "ui", "script main"			; not 0 while a script holds the controls. The scripts write it with GAME_CONTROL
NAME_OF hud_hurt, CHIP, "ui", "player draw"				; not 0 in the frames in which he is drawn blank. The player's picture writes it, beside p_shown
NAME_OF hud_weapon, CHIP, "ui", "weapons script main draw"		; THE WEAPON IN USE, the only place: 0 to hud_weapons - 1
NAME_OF hud_weapons, CHIP, "ui", "script"				; how many. This and the next six are the display's copy: only weapons_show, weapon_values
NAME_OF hud_icon, CHIP, "ui", "script", 10				;	and use_ammo write them, and uncharge the level
NAME_OF hud_level, CHIP, "ui", "script weapons", 10
NAME_OF hud_ammo, CHIP, "ui", "script weapons", 10
NAME_OF hud_max_ammo, CHIP, "ui", "script", 10
NAME_OF hud_xp, CHIP, "ui", "script"
NAME_OF hud_max_xp, CHIP, "ui", "script"
NAME_OF hud_xp_flash, CHIP, "ui", "weapons"			; steps the bar still flashes
NAME_OF hud_boss, CHIP, "ui", "bosses"				; life of the boss for the bar
NAME_OF hud_boss_max, CHIP, "ui", "script bosses main"			; 0 = no bar
NAME_OF hud_clock_on, CHIP, "ui", "main script"
NAME_OF hud_slide, FAR, "ui", "weapons"				; X = new weapon, A = 0 next, 1 previous
NAME_OF hud_icons_changed, FAR, "ui", "script"
NAME_OF set_water, CART, "ui", "main"
NAME_OF set_gradients, CART, "ui", "main"
NAME_OF set_glow, CART, "ui", "main"
NAME_OF menu_credits_picture, FAR, "ui", "main", , far
NAME_OF menu_credits_cells, FAR, "ui", "room", , far			; the figures of the credits go with the cells of a new room (src/room/load.s)
NAME_OF menu_credits_busy, FAR, "ui", "main", , far			; behind it: carry set = stay dark. Changes A, X
NAME_OF menu_credits_climb, FAR, "ui", "main", , far			; a picture behind a door in which the clock of 50 has a step: the list goes on
NAME_OF menu_counter_save, FAR, "ui", "main", , far
NAME_OF menu_island_open, FAR, "ui", "main", , far			; <XX1	A = 0 or 1. The film of the falling island is a screen like the others and ends with host_answer
NAME_OF menu_opening_open, FAR, "ui", "main", , far			; at power-on and after <ESC: host_opening, then the interface looks for its end in each frame of the opening

; ================================================================ colour, backgrounds, draw
NAME_OF screen_flash, FAR, "colour", "script engine"		; <FLA
NAME_OF star_start, FAR, "colour", "bosses"			; the white star of a beaten boss, its middle at star_x, star_y
NAME_OF star_gone, FAR, "colour", "bosses"			; the step in which the boss goes, under the white star
NAME_OF star_x, CHIP, "colour", "bosses"			; ... in the room, in pixels
NAME_OF star_y, CHIP, "colour", "bosses"
NAME_OF colour_boot, FAR, "colour", "main"
NAME_OF colour_room, FAR, "colour", "room ui"
NAME_OF colour_cover, FAR, "colour", "main"				; the last thing in a frame: its packet shows nothing but dark blue
NAME_OF colour_world, FAR, "colour", "main"				; before back_frame and colour_frame: where the water and Quote's light are, and whether the fire burns
NAME_OF colour_frame, FAR, "colour", "main ui"				; behind back_frame
NAME_OF colour_screen, FAR, "colour", "backgrounds"			; A = BG2SC: layer 2 shows a boss's map; 0 = the room's own again
NAME_OF colour_start, NEAR, "colour", "platform"			; main CPU
NAME_OF colour_vblank, NEAR, "colour", "platform"			; main CPU
NAME_OF colour_prime, NEAR, "colour", "platform"			; main CPU
NAME_OF colour_none, NEAR, "colour", "platform"			; main CPU: a picture without effects
INSTEAD_OF flash_start, screen_flash, "colour"
NAME_OF back_boot, FAR, "backgrounds", "main"
NAME_OF back_room, FAR, "backgrounds", "room ui"			; X = record
NAME_OF back_kind, CHIP, "backgrounds", "engine ui"		; 2 * the kind of the room's background: 10 and 12: what lies about is blown to the left
NAME_OF back_step, FAR, "backgrounds", "main ui"			; every step in which GAME_MOVES is set
NAME_OF back_frame, FAR, "backgrounds", "main ui"			; every frame, after fcamera_show and before colour_frame
NAME_OF back_layers, FAR, "backgrounds", "platform"		; packet_end, in a room that is shown in mode 0
NAME_OF back_boss, FAR, "backgrounds", "bosses"
NAME_OF back_boss_gone, FAR, "backgrounds", "bosses"
NAME_OF currents_frame, FAR, "backgrounds", "main"
; The small things (smoke, drops, clouds ...) are the engine's pool, src/pools. Its step is part of the engine's
NAME_OF pool_room, FAR, "pools", "room", , far				; A = the room's number: which pictures are its own. Behind pool_clear
NAME_OF pool_draw, FAR, "pools", "main", , far				; D = the drawing's page. Behind draw_objects
NAME_OF pool_smoke_up, FAR, "pools", "draw", , far			; A = where the cells have a missile's burst, 0 = nowhere (src/sprites/weapon.s). Any D
NAME_OF water_lines, FAR, "backgrounds", "ui"
; The sprites (src/sprites): from draw_begin to draw_lines D = DRAW_D ($3600), any DB
NAME_OF draw_begin, FAR, "draw", "main"				; A = pkt_base, X = entries to leave, Y = the room's block of pictures
NAME_OF draw_camera, FAR, "draw", "main"				; takes nothing from main: reads the exact place itself, cam_x_at + cam_phase and cam_y_at
NAME_OF ride_x, CART, "player", "engine bosses main draw"		; who holds him from the side in this step, or on whom he stands: a handle, 0 = nobody. 60 steps only
NAME_OF ride_y, CART, "player", "engine bosses main draw"		; on whom he stands
NAME_OF ride_last, CART, "player", "main draw"			; ride_x of the picture before
NAME_OF ride_shown, FAR, "draw", "main"				; behind fcamera_show, before all who read draw_x, draw_y. 60 steps only
NAME_OF draw_use, FAR, "draw", "main"					; Y = another block of pictures, X = entries to leave
NAME_OF draw_sprite, FAR, "draw", "backgrounds"			; one sprite without an object: A, X = place on the screen, Y = tile word
NAME_OF draw_objects, FAR, "draw", "main"				; Y = the first object
NAME_OF draw_fair, FAR, "draw", "main"					; the same for the room's chain, twice when the places were shared out wrongly
NAME_OF d_at, CHIP, "draw", "bosses main", 2, far		; the next entry of the sprite table (src/join/draw_names.s)
NAME_OF draw_leave, FAR, "draw", "main"
NAME_OF draw_shots, FAR, "draw", "main"				; later = in front: shots, draw_player, the stars of the Whimsical Star, effects and trails, numbers
NAME_OF draw_player, FAR, "draw", "main"				; Quote, his gun, the bubble around him: from draw_x, draw_y, p_frame, p_shown
NAME_OF draw_stars, FAR, "draw", "main"
NAME_OF draw_effects, FAR, "draw", "main"
NAME_OF draw_numbers, FAR, "draw", "main"
NAME_OF draw_end, FAR, "draw", "main"
NAME_OF draw_forget, FAR, "draw", "main"				; in place of draw_end: nothing that was drawn is shown
NAME_OF draw_anew, FAR, "draw", "main"					; the same, but what is drawn from here on is shown
NAME_OF draw_lines, FAR, "draw", "main"				; after draw_end. A = KEPT_FRAME: the line manager (src/sprites/lines.s)
NAME_OF sprites_room, FAR, "draw", "room", , far			; A = the room's number, before its first object is made. Any D
NAME_OF sprites_send, FAR, "draw", "main"				; behind draw_camera. A = bytes of the vertical blank to leave for who comes later
NAME_OF sprites_look, FAR, "draw", "main"				; behind draw_end: what will be needed soon
NAME_OF sprites_busy, FAR, "draw", "main", C0			; behind sprites_look in a dark picture: carry set = stay dark. Any D
NAME_OF sprites_weapon, FAR, "draw", "weapons", , far		; A = type of a new shot: are its pictures there? Any D. Changes A, X
NAME_OF sprites_level, FAR, "draw", "script", , far		; the weapon in use or its level is another one: its pictures come before its first shot. Any D. Changes A, X
NAME_OF KEPT_FRAME, CART, "draw", "main"
NAME_OF bubble_time, CART, "draw", "main"			; 0 when a game begins
NAME_OF bubble_counts, FAR, "draw", "main"			; a step of the game is drawn: the bubble around Quote turns by these
NAME_OF light_rises, CART, "colour", "main"			; how far a teleporter's light has come: it stands still in the pause
NAME_OF current_px, CHIP, "backgrounds", "main"			; the dots in moving water
NAME_OF current_part, CHIP, "backgrounds", "main"		; ... only at 60 steps
NAME_OF pool_noise, CART, "pools", "main"				; the chance of pictures that flicker: another one in each picture
NAME_OF drawn_cuts, CART, "draw", "main"			; not 0: there are pictures that are shown in part (CUT_ANY). Then cuts_before and cuts_after are called
NAME_OF drawn_dark, CART, "draw", "main"			; not 0: a small core beside the Undead Core goes dark (DARK_ASKED, engine.inc and draw.inc). For the linker, which compares the two (src/join/agree.s)
NAME_OF cuts_before, FAR, "draw", "main"				; in front of draw_objects. Any D
NAME_OF cuts_after, FAR, "draw", "main"				; behind it. Any D
; Three places have two names, the platform's (its files, the loader and the interface) and the engine's: BLOCK_KINDS = TILE_KINDS, OBJECTS = RECORDS,
; MAP_BLOCKS = BLOCK_MAP
ALSO_OF "MAP_BLOCKS", "platform", "ui bosses room"
NAME_OF colour_on, CHIP, "colour", "main backgrounds"		; a bit for each switch. The backgrounds read Gradients: the skies sink only with it
NAME_OF colour_soft, CHIP, "colour", "main"
NAME_OF colour_layers, CHIP, "colour", "ui"				; TM of this frame ...
NAME_OF colour_zero, CHIP, "colour", "ui"				; ... colour 0
NAME_OF colour_screens, CHIP, "colour", "bosses ui"				; ... TS and TMW: for the lines on which the interface wants others
NAME_OF colour_black, CHIP, "colour", "main"				; not 0: colour 0 of the looks is black, for the opening
NAME_OF colour_rest, CHIP, "colour", "main ui"				; REST_*. 0 outside of the two places where main sets it
NAME_OF flash_left, CHIP, "colour", "main ui"				; steps of a flash still to come. The display stands in front of a hard one, and of the star
NAME_OF star_state, CHIP, "colour", "main ui"				; ... of a beaten boss: 0 = none
NAME_OF colour_white, CART, "colour", "main ui"				; not 0: one of the two covers the whole screen in this frame, all but the interface. Only while one of them runs
ALSO_OF "water_here", "ui", "colour"
ALSO_OF "light_[0-9]", "colour", "bosses"			; the tables of light: those of the wall behind a boss lie in them, too (make_looks.py)
NAME_OF draw_first, CHIP, "draw", "main"				; link to the first object that is drawn, $8000 = none

; ================================================================ room
NAME_OF room_enter, FAR, "room", "script main", C1			; A = room, X, Y = column, row. Carry clear = script_go_on will be called
NAME_OF room_set_block, FAR, "room", "script"			; <CMP	A = column, X = row, Y = block
NAME_OF room_dec_block, FAR, "room", "script"			; <SMP	A = column, X = row
NAME_OF load_look, FAR, "main", "room", , far			; the picture of a frame that the loader has for itself: the interface, as it stands. No time goes by
NAME_OF room_step, FAR, "room", "main", C1				; first in each frame while room_state is not 0. Carry set = the room is there
NAME_OF room_state, CART, "room", "main"
NAME_OF room_number, CART, "room", "main bosses ui"
NAME_OF room_draws, CHIP, "room", "main"				; address of the room's block of pictures, for draw_begin (ROOM_BANK and so on)

; ================================================================ main: what the screens and the scripts ask from the program around them
NAME_OF game_save, FAR, "main", "script", C1			; <SVP
NAME_OF game_saved, FAR, "main", "script", C0			; <LDP	carry set = there is a saved game
NAME_OF game_load, FAR, "main", "script", C1			; <LDP	it calls menu_load_seen
NAME_OF game_title, FAR, "main", "script"				; <ESC
NAME_OF screen_map, FAR, "main", "script", C1			; <MLP
NAME_OF screen_teleporter, FAR, "main", "script", C1		; <SLP	ends with script_answer
NAME_OF screen_island, FAR, "main", "script", C1			; <XX1	A = 0 or 1
NAME_OF counter_stop, FAR, "main", "script", C1			; <STC
NAME_OF credits_start, FAR, "main", "script", C1			; <CRE
NAME_OF credits_picture, FAR, "main", "script", C1			; <SIL	A = number, 0 = none
NAME_OF host_event, FAR, "main", "ui", , far			; A = number: a script of the page in host_page
NAME_OF host_event_stop, FAR, "main", "ui", , far
NAME_OF main_covers, CART, "main", "ui"			; not 0: the screen is one dark blue until the room is there
NAME_OF host_covers, FAR, "main", "ui", , far			; the title's choice is made: from here on it is
NAME_OF host_ended, FAR, "main", "ui", , far			; the credits stand at their very end: from the next frame on a button leads to the opening. Changes A
NAME_OF host_page, CART, "main", "ui"			; PAGE_*
NAME_OF host_inventory, CART, "main", "ui", 64		; = inventory
NAME_OF host_places, CART, "main", "ui", 32			; = teleporter
NAME_OF host_jars, CART, "main", "ui"				; = jars_more
NAME_OF host_stage, CART, "main", "ui"
NAME_OF host_quote_x, CART, "main", "ui"
NAME_OF host_quote_y, CART, "main", "ui"
NAME_OF host_stage_name, FAR, "main", "ui", , far			; A = stage. Out: X = address, A = bank
NAME_OF room_song, FAR, "main", "script", , far			; <CMU: = fsound_music, but for the song of Cthulhu's Abode
NAME_OF host_sounds, FAR, "main", "ui", , far			; A = the sounds that the open screen asks for in this frame, bits as in ui_sound. Only called with one
NAME_OF host_song, FAR, "main", "ui", , far			; = fsound_music
NAME_OF host_sets, CART, "main", "ui"
NAME_OF host_soundtrack, FAR, "main", "ui", , far			; A = 0 Original, 1 Retro, 2 Modern
NAME_OF host_reprises, ROM, "main", "ui", , far			; soundtracks with a song 42 of their own
NAME_OF host_effect, FAR, "main", "ui", , far			; = fsound_effect. These seven are the sound test's
NAME_OF host_loop, FAR, "main", "ui", , far			; = fsound_loop
NAME_OF host_song_back, FAR, "main", "ui", , far			; = fsound_music_back
NAME_OF host_song_waits, FAR, "main", "ui", , far		; = fsound_pause
NAME_OF host_song_state, FAR, "main", "ui", , far
NAME_OF host_loop_state, FAR, "main", "ui", , far
NAME_OF host_song_set, FAR, "main", "ui", , far
NAME_OF host_answer, FAR, "main", "ui", , far			; map or teleporter is closed. A = event of the place that was chosen, 0 = none: a script goes on
NAME_OF host_settings, FAR, "main", "ui", , far
NAME_OF host_gather, FAR, "main", "ui", , far			; fill SAVE_IMAGE from SAVE_STAGE on
NAME_OF host_saved, FAR, "main", "ui", , far			; A = 1 saved, 0 not
NAME_OF host_enter, FAR, "main", "ui", , far			; take over SAVE_IMAGE and enter its stage
NAME_OF host_new_game, FAR, "main", "ui", , far
NAME_OF main_first, CART, "main", "ui"				; not 0: the main program itself enters the room, and its script waits for the first step
NAME_OF main_loaded, CART, "main", "ui"				; not 0: the room belongs to a saved game
NAME_OF small_left, CHIP, "main", "weapons pools draw"				; small things that may still be drawn in this frame
NAME_OF small_limit, CHIP, "main", "pools"					; ... as many as it was at the frame's beginning
NAME_OF smoke_first, CHIP, "engine", "main pools"				; not 0: the objects leave places for the smoke of a boss's great burst
NAME_OF host_room, FAR, "main", "ui", , far				; once in each frame of an open screen with the room behind it: its colours stand still
NAME_OF begin_game, FAR, "main", "script", , far			; what every beginning has in common: noise, boss, camera, stars, time, dark. For <INI, too
NAME_OF host_opening, FAR, "main", "ui", , far				; the opening's room and script, without Quote

; ================================================================ numbers that more than one part writes down
NUMBER_OF SCREEN_CREDITS, 14, "ui", "main room"
NUMBER_OF SCRIPT_WAITS, 6, "script", "ui"			; script_mode while a <WAI runs
NUMBER_OF DIR_RIGHT, 0, "engine", "player weapons script room"	; directions of the objects. The maps and the scripts have 2, 0, 1, 3
NUMBER_OF DIR_LEFT, 1, "engine", "player weapons script room"
NUMBER_OF DIR_UP, 2, "engine", "player weapons script room"
NUMBER_OF DIR_DOWN, 3, "engine", "player weapons script room"
NUMBER_OF DIR_FACE, 4, "script", "engine"			; towards Quote
NUMBER_OF DIR_KEEP, 5, "script", "engine"
NUMBER_OF GAME_MOVES, 1, "engine", "script player main"	; bits of game_flags
NUMBER_OF GAME_CONTROL, 2, "engine", "script player weapons main"
NUMBER_OF GAME_SCRIPT, 4, "engine", "script player main"
NUMBER_OF GAME_CREDITS, 8, "engine", "script main"
NUMBER_OF EQUIP_BOOSTER1, $01, "script", "player"		; bits of p_equipment
NUMBER_OF EQUIP_MAP, $02, "script", "main ui"
NUMBER_OF EQUIP_ARMS, $04, "script", "player weapons"		; Arms Barrier
NUMBER_OF EQUIP_TURBO, $08, "script", "weapons"
NUMBER_OF EQUIP_AIR_TANK, $10, "script", "player"
NUMBER_OF EQUIP_BOOSTER2, $20, "script", "player"
NUMBER_OF EQUIP_MIMIGA, $40, "script", "player draw"
NUMBER_OF EQUIP_WHIMSTAR, $80, "script", "weapons draw"
NUMBER_OF EQUIP_COUNTER, $100, "script", "main ui"
NUMBER_OF WEAPONS, 8, "script", "weapons main"			; places for weapons
INSTEAD_OF EQUIP_AIR, EQUIP_AIR_TANK, "player"
; ================================================================ names that their few users declare themselves
; The drawing: its direct page for the bosses' drawing (src/join/draw_names.s), the bosses' routines of their own, its records
ALSO_OF "drawn_frames drawn_last drawn_link drawn_page drawn_records drawn_unborn drawn_x", "draw", "main"
; Numbers of another part that a file writes down: src/join/agree.s and agree_platform.s compare them with their owners'
ALSO_OF "cells_say_* cuts_say_* draw_says_* shots_say_* slots_say_* turns_say_* weapon_says_*", "draw", "main"
ALSO_OF "parts_say_* picture_says_*", "bosses", "main"
ALSO_OF "foot_says_* skull_says_* sight_near", "engine", "main"
ALSO_OF "room_says_*", "room", "main"
; What carries Quote (src/join/ride.s): his picture beside its picture
ALSO_OF "exact scan_camera", "draw", "main"
ALSO_OF "part_shown", "bosses", "main"
ALSO_OF "t[0-9]*_[0-9]*", "draw", "main bosses"
ALSO_OF "d_cam_x d_cam_y d_held_x d_held_y d_low_x d_low_y", "draw", "bosses main"
ALSO_OF "d_bits d_group d_gy d_half d_left d_sx d_usual one_known s_[0-9]*_[0-9]* sprites_part sprites_spare", "draw", "bosses"
ALSO_OF "sprites_next sprites_ready", "draw", "pools"
ALSO_OF "boss_comes", "bosses", "draw"
ALSO_OF "sprites_end", "draw", "platform"
ALSO_OF "cells_lent", "ui", "draw"
ALSO_OF "pause_screen", "ui", "main"
ALSO_OF "up_next", "platform", "bosses draw ui"
ALSO_OF "up_end", "platform", "draw ui"
ALSO_OF "CREDITS_SCREEN", "ui", "draw"
ALSO_OF "map_fronts", "platform", "bosses"
; Gates between banks (gates.s, src/join/boss_gates.s, banks.s): the engine's routines for who does not stand in its bank, Quote's for the engine
ALSO_OF "far_create_object far_object_of_event far_player_hurt far_random_between far_script_start far_sound_new", "engine", "bosses player"
ALSO_OF "far_angle_to_player far_change_tile far_cosine_times far_place_player far_random_below far_sine_times far_smoke_around far_solid_soft far_type_delete", "engine", "bosses"
ALSO_OF "between_parts own_number_new own_smoke_right sine", "engine", "bosses"
ALSO_OF "far_death_early far_event_new far_set_tile far_stars_place", "engine", "player"
ALSO_OF "qfar_step_player qfar_step_player_walls", "main", "engine"
; The pool of small things and the engine
ALSO_OF "pool_clear", "pools", "engine room"
ALSO_OF "pool_delete pool_kind_of pool_new pool_step", "pools", "engine"
ALSO_OF "pool_unborn", "pools", "engine"
ALSO_OF "pool_behind", "pools", "weapons"
ALSO_OF "pool_burst", "pools", "engine weapons"
ALSO_OF "pool_settle", "pools", "weapons"
ALSO_OF "seeds_on", "pools", "weapons"
; What a shot killed ends behind the frame (src/weapons/drops.s)
ALSO_OF "hide_here shake_clean", "engine", "weapons"
ALSO_OF "ends_due", "weapons", "platform room"
; The search for near sprites, too
ALSO_OF "sprites_scan", "draw", "platform"
ALSO_OF "class_of divide", "engine", "pools"
; While a room is loaded
ALSO_OF "list_linked list_open listed_place nobody_listed object_listed", "engine", "room"
ALSO_OF "ROOM_BLOCKS SPRITE_TABLES", "draw", "room"
ALSO_OF "back_records", "backgrounds", "room"
ALSO_OF "font_chr", "main", "platform"
; The water of the Core and the sky of the title
ALSO_OF "back_water", "backgrounds", "colour ui"
ALSO_OF "back_water_again jobs_53", "backgrounds", "ui"
; The room's picture on the text layer, behind a boss who has layer 2
ALSO_OF "behind_lines", "backgrounds", "ui"
ALSO_OF "behind_colours", "ui", "backgrounds bosses"
ALSO_OF "behind_from behind_to behind_bits", "ui", "bosses"
.endif
