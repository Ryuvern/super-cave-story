; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The script interpreter: what the game may use of it, and what it needs from the game.
;
; Order inside one frame:
;	jsl script_step			before ui_begin. It works in the frames in which step50 is not 0: 50 steps a second
;	jsl ui_begin, the game, jsl ui_end
; All routines: SA-1, A16, X16, D = $3000, DB = 0. They change A, X, Y, the interface's scratch u_... and end in RTL.
.ifndef SCRIPT_INC
SCRIPT_INC = 1
.include "ui.inc"
.include "data.inc"

; A number that other parts have in their include files too
.macro SHARED name, value
	.ifndef name
name = value
	.endif
.endmacro

; ---------------------------------------------------------------- for the game
.global script_init		; once after power-on, behind ui_init: no script, values of a new game, first language
.global script_step		; once per frame
.global script_start_event	; A = event number: this script runs from this step's script_step on. As the original's: whatever ran before is over
.global script_locks : far	; A = event number. Out: carry set = it begins by taking the controls. Another part asks: the status display
.global script_go_on		; an entry that came back with carry clear is finished: the script runs on in the next step
.global script_answer		; the same, and the script jumps to the event A
.global script_language		; A = language number: its texts from now on
.global script_room		; A = room: its scripts from now on. script_init and TRA do it themselves; a loaded game needs it
.global script_new_game		; no flags, items, weapons, places of the teleporter, maps
.global stage_record		; A = room. Out: X = offset of its record in bank ^DATA_STAGES
.global flag_test		; A = number. Out: A not 0 and Z clear = the flag is set. Changes A, X, Y
.global flag_set, flag_clear	; A = number. Change A, X, Y
.global weapons_show		; copies the weapons to the status display. After every change that is not a shot
.global weapon_values		; the same for the experience only, when the weapon in use has changed or gained some
.global sprites_level: far	; <- sprites, jsl: the weapon in use or its level is another one. Any D, any bank. Changes A, X

; script_mode. 0 = no script
SCRIPT_OFF	= 0
SCRIPT_RUNS	= 2
SCRIPT_BUTTON	= 4			; waits for a button (<NOD)
SCRIPT_WAITS	= 6			; <WAI
SCRIPT_FADES	= 8			; <FAO, <FAI
SCRIPT_ASKS	= 10			; <YNJ
SCRIPT_LANDS	= 12			; <WAS: until Quote stands on the floor
SCRIPT_BUSY	= 14			; something else is on the screen, or a room is loaded: until script_go_on
SCRIPT_GOES	= 16			; that is over: the turn that it has broken off goes on
WAIT_FOREVER	= 9999

; ---- on-chip RAM, words
.global script_mode
.global script_at		; the next command, in bank ^DATA_SCRIPTS
.global script_dirparam		; for the entries with a direction: the number exactly as the script has it
GAME_FOUND	= $4C44		; ... or, where no direction is so large: <LDP has found the saved game and loads it in the next step. Nothing may write one in between
.global script_stopped		; opcode of a command that the game does not use, once one was met; 0 = none
; Bits of game_flags, the original's
SHARED GAME_MOVES, 1			; objects, shots and Quote move. PRI stops them
SHARED GAME_CONTROL, 2			; the player has the controls. KEY and PRI take them; hud_locked says the same for the interface
SHARED GAME_SCRIPT, 4			; a script runs
SHARED GAME_CREDITS, 8
; Bits of p_equipment
SHARED EQUIP_BOOSTER1, $01
SHARED EQUIP_MAP, $02
SHARED EQUIP_ARMS, $04
SHARED EQUIP_TURBO, $08
SHARED EQUIP_AIR_TANK, $10
SHARED EQUIP_BOOSTER2, $20
SHARED EQUIP_MIMIGA, $40
SHARED EQUIP_WHIMSTAR, $80
SHARED EQUIP_COUNTER, $100

; ---- cartridge RAM, bank $40: declared far, so that `lda name` takes a long address by itself. The four of BWREST stand in the order in which a
; saved game has them, story_flags follow there but lie in SCRIPTBW, $40:EC00
.global weapon_type: far, weapon_level: far, weapon_xp: far, weapon_max_ammo: far, weapon_ammo: far	; WEAPONS words each. Type 0 ends the list
.global inventory: far		; ITEMS words, 0 ends the list
.global teleporter: far		; TELEPORTS pairs: place, event
.global seen_maps: far		; a bit per room
.global story_flags: far		; bit n & 7 of byte n >> 3
.global skip_flags: far		; the same; they are not saved, and a new game keeps them
.global item_selected: far		; in the inventory
.global script_number: far		; what <NUM writes
.global jars_more: far		; jars of Jellyfish Juice besides the one in the list: 0 to JARS_MOST - 1, and 0 without the item
.global set_jars: far		; <- the interface: the option for them, 0 = one at a time, as in the original
.global script_strings: far	; long pointer to the language's table of texts, 4 bytes
SHARED WEAPONS, 8
ITEMS		= 32
ITEM_JUICE	= 8			; Jellyfish Juice, the one item of which he may have several
JARS_MOST	= 4
JARS_FULL	= 72			; <ITJ with this number jumps when he has a jar and may not take another, ...
JARS_MANY	= 73			; ... and with this one when he has a jar and may take more than one along. tools/data/tsc.py writes them
TELEPORTS	= 8
FLAG_BYTES	= 1000
SKIP_BYTES	= 8
MAP_BYTES	= 16
; Life, equipment and the weapon in use are elsewhere: p_hp, p_hp_most, p_equipment, hud_weapon

; ---------------------------------------------------------------- the table of entry points
; What a script asks from the rest of the game. A name is a routine that ends in RTL, or a variable that DB = 0 can reach. The
; linker is the table: each part exports the names of its group. A = first
; number of the command, X = second, Y = third, unless it says otherwise. They may change A, X, Y, u_... and all other scratch.
; A script engine that finds one of them missing does not link.

; Directions that an entry gets are the ones of the compiled objects; the scripts have others.
.ifndef DIR_RIGHT
SHARED DIR_RIGHT, 0
SHARED DIR_LEFT, 1
SHARED DIR_UP, 2
SHARED DIR_DOWN, 3
.endif
SHARED DIR_FACE, 4			; towards Quote: left when he stands left of the object, else right
SHARED DIR_KEEP, 5			; leave it as it is
; A few commands have quite another number in that place, for objects that read it as a setting (NXEngine's dirparam). It is in
; script_dirparam at every such call; the direction is then DIR_RIGHT, because that is what "not left" shows in the original.

; ---- the clock and what all parts share (src/platform, src/engine; the table src/names.inc has the same names)
.global step50			; variable: not 0 = this frame has one of the original's 50 steps a second. The same all through a frame
.global game_flags		; variable: GAME_...
.global p_hp, p_hp_most		; variables: life, and the most he can have
.global health_shown		; variable: the life that the display shows, which falls slowly behind it
.global p_equipment		; variable: EQUIP_...

; ---- objects (src/engine). "event" is the number an object of the room carries
.global obj_state		; <ANP	A = event, X = state, Y = direction. Only the FIRST living object with it
.global obj_change		; <CNP	A = event, X = type, Y = direction. All with it. The new type's routine runs at once
.global obj_delete		; <DNP	A = event. All with it: gone, their flags set
.global obj_delete_type		; <DNA	A = type. All of it, with smoke
.global obj_unborn		; <PRI	Objects that had no turn yet in this room are not seen before the game goes on
.global obj_move		; <MNP	A = event, X = column, Y = row, direction in script_direction. Only the first
.global obj_type_lives		; <NCJ	A = type. Out: carry set = one is there
.global obj_boss_state		; <BOA	A = state
.global obj_boss_bar		; <BSL	A = event of the object whose life the bar shows, 0 = the room's boss
.global script_direction	; variable of ours, see <MNP

; ---- Quote (src/player)
.global player_look		; <MYD	A = direction, 0-3. 3: he looks away, the picture from behind; the others end that. He stops
.global player_look_at		; <MYD	A = event: he turns to that object, and his turned back ends. Nobody has it: only that
.global player_push		; <MYB	A = DIR_LEFT or DIR_RIGHT: he looks there and is thrown the other way, and up
.global player_push_from	; <MYB	A = event: away from that object. Nobody has it: thrown up only, and his turned back ends
.global player_stop		; <MM0
.global player_hide, player_show	; <HMC, <SMC
.global player_steady		; <PRI
.global player_place		; <MOV	A = column, X = row
.global player_unit		; <UNI	A = 0 as always, 1 without weight, 2 stands still
.global player_new		; <INI	as at the start of a game: no weightlessness, nothing worn. Life is set by us
.global player_equip		; <EQ+, <EQ-	A = the new equipment, for p_equipment
.global player_heal		; <LI+	A = life more, up to p_hp_most
.global player_away		; variable: not 0 = he looks away. The end of a script clears it
.global player_up		; variable: not 0 = he looks up. KEY clears it
.global player_shock		; variable: steps he cannot be hurt. The start of a script, KEY and PRI clear it
.global player_on_floor		; variable: not 0 = he stands. For <WAS

; ---- rooms (src/room)
.global room_enter		; <TRA	A = room, X = column, Y = row. Everything a door does but the scripts, whose event starts when it is
				;	finished. Carry set = finished at once; clear = script_go_on will be called
.global room_set_block		; <CMP	A = column, X = row, Y = block. Nothing when it is there already; else three clouds of smoke
.global room_dec_block		; <SMP	A = column, X = row

; ---- camera and screen (src/engine)
.global camera_on_player	; <FOM	A = divisor
.global camera_event		; a script begins	A = event, X = room * 2: whom does the camera go with in it?
.global camera_on_object	; <FON	A = event, X = divisor. Only the first
.global camera_on_boss		; <FOB	A = part, X = divisor
.global camera_quake		; <QUA	A = steps
.global screen_flash		; <FLA

; ---- sound: the names of src/sound/own/sound.inc
.global fsound_effect		; <SOU and our own	A = number
.global fsound_weapon		; <AM+	A = the weapon, if he did not have it
.global room_song : far	; <CMU	A = number: src/main has it, for the one room whose song is another one
.global fsound_music_back	; <RMU
.global fsound_music_fade	; <FMU
.global fsound_loop		; <SSS, <SPS, <CSS, <CPS	A = LOOP_...

; ---- screens: src/main/entries.s, begin_game in save.s.
; Carry set = finished at once; clear = script_go_on, or script_answer, will be called
.global game_save		; <SVP. The script does not wait for the writing
.global game_saved		; <LDP	Out: carry set = there is a saved game. If not, a new game starts
.global game_load		; <LDP	reads it, fills all of the above, enters its room: src/main has it, and calls menu_load_seen
.global begin_game : far	; <INI	what every beginning has in common: no noise, boss or stars, the usual camera, no playing time; dark
.global game_title		; <ESC	the script is over
.global screen_map		; <MLP
.global screen_teleporter	; <SLP	ends with script_answer, A = event, 0 when nothing was chosen
.global screen_island		; <XX1	A = 0 or 1
.global counter_stop		; <STC
.global credits_start		; <CRE
.global credits_picture		; <SIL	A = number, 0 = none (<CIL)

; script_stop: for the commands that no script of the game runs (never.s). X = address of a text in the bank of the scripts' code, A = the command's number
.global script_stop

.endif
