; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Quote's side of every interface: what others may call and read, and what he takes from them.
; Everything here: SA-1, A16, X16, DB = 0. x and y are the engine's (UNIT parts of a pixel, 4 bytes, the middle of a tile at its
; coordinate), speeds UNIT parts of a pixel for each step, times steps.
.ifndef PLAYER_INC
PLAYER_INC = 1

; ---- What he takes ----
; The buttons of this step, bits of the SNES controller with jump on B and fire on Y. Never PAD_LEFT and PAD_RIGHT together, nor PAD_UP and
; PAD_DOWN: the controller cannot do it either
.global pad_held, pad_pressed
; The engine: p_*, game_flags, map_*, water_*, WALL_MAP, ROW_START, random_between, event_new, sound_new, create_object,
; player_hurt, script_start (memory.inc, engine.inc)
; object_of_event: X = handle of the first living object with event A, carry set = none. The original's <MYD and <FON also take an object
; that is dead and still in its list, <MYB does not: player_look_at and camera_on_object are the same as
; the original only with a search that finds those too
.global object_of_event
; The interface's: his picture writes it, so that the line of life blinks with him
.global hud_hurt
; flag_test: jsl, is story flag A set? Z = no. Of the scripts, which want D = $3000
.global flag_test
.global random_between, random_below, event_new, sound_new, create_object, player_hurt, script_start, set_tile

; The weapons': the smoke of his death, when his own step has killed him
.global death_early
; ... and the stars of the Whimsical Star: at him, whenever he is put somewhere
.global stars_place

; ---- The step: jsr, D = 0 before and after, segment ENGINE ----
.global step_player		; his step: time, air, buttons, movement. First of all in a step
.global step_player_walls	; what stops him, and water, spikes, currents. After the objects' step; p_touch must be 0
.global step_view		; camera, picture, and where he is drawn. Last of all in a step, after the effects

; For the scripts, src/script/script.inc: jsl, any D. They change A, X, Y. Directions as there: 0 right, 1 left, 2 up, 3 down
.global player_look		; <MYD	A = direction, 0-3
.global player_look_at		; <MYD	A = event: he turns to that object
.global player_push		; <MYB	A = 1 or 0: he looks there and is thrown the other way, and up
.global player_push_from	; <MYB	A = event: away from that object
.global player_stop		; <MM0
.global player_hide, player_show	; <HMC, <SMC
.global player_steady		; <PRI: he does not blink any more
.global player_place		; <MOV	A = column, X = row. The camera comes after him; at a door camera_place comes behind it
.global player_unit		; <UNI	A = 0 as always, 1 without weight, 2 stands still
.global player_new		; <INI	a new game. Life is set by the scripts
.global player_equip		; A = the new equipment
.global player_heal		; + A life
.global player_start		; a room begins, map_width and map_height are the new ones. Then player_place, then camera_place
.global camera_on_player	; <FOM	A = the original's divisor: 1, 16, 32 or 64; one between them is taken for the next higher
.global camera_on_object	; <FON	A = event, X = divisor
.global camera_on_point		; for <FOB: X = address in bank $40 of x (4 bytes) and y (4), A = divisor
.global camera_quake		; <QUA	A = the script's number: weak
.global camera_quake_strong	; the same, strong
.global camera_place		; the camera at once on him, or where a script's still picture stands
.global camera_event		; a script begins: A = event, X = room * 2: whom the camera goes with in it (lean.s, cast.inc)
.global camera_scene		; behind it at a room's beginning: A = room. In a scene without him the camera gets a place of its own and stands there
.global tile_break		; the shot block at column X, row Y breaks: next block number, sound, smoke

; ---- Bits of p_touch that are his own. The engine must not use them ----
TOUCH_54	= $04			; one of the four tiles around him is a floor that rises to the left, steep half: attribute $54 or $74
TOUCH_55	= $08
TOUCH_56	= $40
TOUCH_57	= $80
TOUCH_SPIKES	= $2000
TOUCH_STAND	= TOUCH_FLOOR | TOUCH_SLOPE_L | TOUCH_SLOPE_R
TOUCH_CURRENT_UP = 2 * TOUCH_CURRENT
TOUCH_RARE	= TOUCH_CURRENTS | TOUCH_SLOPE_L | TOUCH_SLOPE_R | TOUCH_SPIKES | TOUCH_54 | TOUCH_55 | TOUCH_56 | TOUCH_57

; ---- Bits of p_flags. $80 alive, 2 hidden, 1 looks for something to talk to: engine.inc ----
PLAYER_WIND	= $20			; set by a fan or the Core: no friction in his next step

; What he wears, bits of p_equipment. Another part's include file may have the same names already
.macro WORN name, bit
	.ifndef name
name	= bit
	.endif
	.assert name = bit, error, "What he wears has two numbers"
.endmacro
	WORN EQUIP_BOOSTER1, $01	; Booster 0.8
	WORN EQUIP_ARMS, $04
	WORN EQUIP_AIR_TANK, $10
	WORN EQUIP_BOOSTER2, $20	; Booster 2.0
	WORN EQUIP_WHIMSTAR, $80

; Directions of effects are the original's numbers. In the event they stand behind the place
FX_LEFT		= 0
FX_UP		= 1
FX_RIGHT	= 2
FX_DOWN		= 3
FX_STAYS	= 5
.ifndef NUMBER_PLAYER
NUMBER_PLAYER	= 1			; the same place in the event of a rising number: it rises from him
.endif

.ifndef PAD_B
PAD_B		= $8000
PAD_Y		= $4000
PAD_UP		= $0800
PAD_DOWN	= $0400
PAD_LEFT	= $0200
PAD_RIGHT	= $0100
.endif
.include "../platform/buttons.inc"
PAD_JUMP	= BUTTON_JUMP
PAD_FIRE	= BUTTON_FIRE

SCREEN_W	= 256
SCREEN_H	= 224

; ---- His variables, behind the engine's in the same page. "read": others may read them ----
PLAYER_PAGE	= $3400
VAR_AT .set $342C
VAR p_sx,	2		; what is finer than UNIT in x and y: 65536 parts of it
VAR p_sy,	2
VAR q_xs,	2		; his speeds, 1/8192 pixel for each step
VAR q_ys,	2
VAR k_xs,	2		; p_xspeed and p_yspeed as he left them: if they are different now, somebody has pushed him
VAR k_ys,	2
VAR xs_before,	2		; the speeds before this step changed them, for MIDSTEP
VAR ys_before,	2
VAR keys,	2		; buttons that count: 0 without control
VAR taps,	2		; ... and those of them that are new in this step
VAR p_up,	2		; read. Not 0: looks up, down (in the air)
VAR p_down,	2
VAR boost_way,	2		; read. 0, 1 sideways or Booster 0.8, 2 up, 3 down
VAR boost_fuel,	2
VAR p_odd,	2		; his step needs the long way: he was pushed
VAR p_wind,	2		; not 0: a fan or the Core blows in this step, so there is no friction
VAR p_splashed,	2		; not 0: he has had his splash and is in the water still
VAR p_wet,	2		; touches spikes in water. Only good together with TOUCH_SPIKES
VAR p_air,	2		; read. Counts every step of the game: full = 1000 x STEPS / 50 = 1200. A hundredth of it is 12
VAR p_air_shown, 2		; read. Not 0: the status line shows it
VAR p_exp_shown, 2		; experience that is not shown as a rising number yet: who gives it adds it here
VAR look_x,	2		; how far the camera looks ahead, 1/256 pixel
VAR look_y,	2		; ... up (below 0) or down
; Walls: the four tiles around him
VAR at_x,	2		; which ones: his x and y without the place inside of the tile
VAR at_y,	2
VAR at_way,	2		; how they are tested, offset in `ways`
VAR at_test,	18		; the tests of the slow way, a list of offsets in `tests`
VAR rx,		2		; his place relative to the middle of the upper left one
VAR ry,		2
VAR bx,		2		; the same before the tests
VAR by,		2
CAMERA_STANDS	= 3
; Camera and picture
VAR cam_x_at,	4		; the camera, UNIT parts: room pixel at the left edge of the screen
VAR cam_y_at,	4
VAR cam_mode,	2		; share of the way for each step, offset in camera_shares
VAR cam_who,	2		; 0 = him, 1 = the object cam_from, 2 = the point at cam_from, CAMERA_STANDS = nobody: it stands (camera_scene)
VAR cam_from,	2
.if STEPS = 60
VAR cam_share,	2		; the same share for the usual way: 0 = it does not follow him, or is on him at once
.endif
VAR cam_most_x,	6		; its highest place: whole pixels, then the same as cam_x_at
VAR cam_most_y,	6
VAR cam_least_x, 6		; its lowest: the room's edge, or the arena's while he swims without weight
; The camera goes with who walks and speaks in a scene: lean.s
VAR cam_cast,	2		; the script's people: offset in `casts`. 0 = as in play, $FFFF = only on its way back to Quote
VAR lean_x,	2		; so many pixels the picture stands beside the camera's own place. 0 while cam_cast is 0
VAR lean_y,	2
VAR lean_at,	4		; the same finer, 1/256 pixel, x and y; its speed; and where it goes, pixels
VAR lean_speed,	4
VAR lean_goal,	4
VAR lean_who,	2		; whom it follows, his number in the entry x 2; negative = nobody
VAR lean_kept,	2		; the same in the step before
VAR lean_there,	4		; where he was on the screen then
VAR lean_near,	2		; for so many steps the one it follows has been too near to the upper or lower edge
VAR lean_rest,	2		; steps since somebody walked or spoke
VAR lean_him,	4		; from here on only of use within a step
lean_half	= xs_before		; 4 bytes, ys_before with it: his own step writes both before it reads them
lean_face	= ys_before		; whose face the box shows, as long as lean_half + 2 is not needed yet
VAR lean_place,	2
VAR lean_both,	2
.if STEPS = 50
VAR follow_x,	4		; what the camera follows: where he was before his movement, and how far he looks
VAR follow_y,	4
.endif
lean_base	= at_test		; 4 bytes. Where the script's camera stands: view_x and view_y, or the place beside it while the picture is held. These four are of use within scene_lean only, and
lean_see	= at_test + 4		; the walls look at the map again behind it. 4 bytes: where the camera is on its way to, when a script has it on somebody; else as it stands
lean_edge	= at_test + 8		; ... and where the original's picture begins then
lean_stays	= at_test + 12		; not 0: the picture with its lean shows the one that the script's camera is on
lean_pan	= at_test + 14		; not 0: he is on a walk to a place beside the picture, and it goes there slowly: which share of its way is left in this part of the walk
lean_pace	= at_test + 16		; ... and how fast he goes through its parts
.assert lean_pace + 2 <= at_test + 18, error, "at_test"
; A script turns the camera to somebody whom the picture shows already: view.s, "held". In the cartridge's RAM, 14 bytes
.global cam_held : far, hold_x : far, hold_y : far, far_x_at : far, far_y_at : far
VAR quake_weak,	2		; steps of the original that a quake still lasts
VAR quake_strong, 2
.if STEPS = 60
VAR quake_seen_x, 2		; where a jolt has put a picture that stands near the room's edge, for a frame in which the clock of 50 stands still. 0 = nothing to keep
VAR quake_seen_y, 2
.endif
VAR cam_phase,	2		; fine adjustment sideways, 0 to 511
VAR view_x,	2		; read. The room pixel at the left edge and the top of the screen: this is what the picture shows
VAR view_y,	2
VAR draw_x,	2		; read. Room pixel of the upper left corner of his 16 x 16 picture. On the screen: draw_x - view_x
VAR draw_y,	2
VAR p_frame,	2		; read. His picture, 0 to 11 as in the original: frame_cells makes a cell of it
VAR p_frame_time, 2		; steps that he has shown it while he walks
VAR p_walks,	2		; not 0: he has walked, so the sound of a step comes when he stands
VAR p_shown,	2		; read. 0: he is not drawn in this picture. While he blinks (hud_hurt not 0) his gun is still drawn
.if STEPS = 60
VAR steady_x,	2		; his place on the screen in the last picture: pixels
VAR steady_y,	2
VAR steady_fx,	2		; x 512, the low word
VAR steady_fy,	2
VAR slope_py,	2		; his height and his speed down in the last picture
VAR slope_ys,	2
VAR slope_time,	2		; pictures for which he still counts as walking on a slope
VAR carried_py,	2		; the lower word of p_y in the last picture in which something carried him, or a slope
.endif
VAR p_away,	2		; 0 = he does not look away any more, whatever p_flags says: the end of a script clears it
VAR p_on_floor,	2		; read. Not 0 = he stands, for <WAS
PLAYER_END	= VAR_AT
.ifdef POOL_VARS
.assert VAR_AT <= POOL_VARS, error, "Too many variables of the player"
.else
.assert VAR_AT <= $3500, error, "Too many variables of the player"
.endif

; The names that the scripts use for variables: entries.s exports them
.global player_away, player_up, player_shock, player_on_floor
.endif
