; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Where the engine keeps its things.

; ---- Cartridge RAM ----
RECORDS		= $404000	; 256 records of 128 bytes; a handle is the distance from here. Record 0 is nobody
MOST_OBJECTS	= 255
RECORD_BLOCK	= 2		; window block of the first of them
WINDOW		= $6000
EVENTS		= $40E800	; 64 of 16 bytes
PLACE_RECORDS	= $40F500	; for each of the original's 512 places the number of its record, 0 = free 
TILE_KINDS	= $40F700	; attribute of each block number, a byte each
POOL		= $40DC00	; src/pools: 64 small things of 16 bytes, for a room whose map leaves no place for more (Oside)
POOL_LARGE	= $418B00	; ... and 128 for all others, with an empty record behind them: behind the map in WALL_MAP
POOL_WAITS	= $41DC00	; ... and what of a burst waits for the next step: 32 of 16 bytes, behind the map in NEAR_MAP
POOL_WAITS_FEW	= $41E300	; ... or 16, in Oside, whose map reaches to $419550. Behind WALL_MAP nothing is free: from $419552 on src/sprites/turns.s and draw.s keep theirs
BLOCK_MAP	= $410000	; block numbers, width x height
WALL_MAP	= $414C00	; attribute of each tile, with a rim of empty ones: 2 columns, 2 rows above, 2 below
NEAR_MAP	= $419800	; the same tiles: what is around the 2 x 2 tiles that begin there, NEAR_*
MAP_SPACE	= 18944		; each of the two. Oside, the largest room, needs 18,769 with the rim. Behind them: platform.inc, at WALL_MAP
missile_bursting = $41F460	; how many plain missiles burst at this moment: the weapons' own count of the original's shots 16 to 18 (shots_of, weapon 6; shot.inc
				; checks the address). The armadillo (134), Curly (118), Toroko (140) and Omega ask it, always as f:missile_bursting
shots_living	= $41F474	; ... and how many shots there are altogether (shots_all; shot.inc checks this one, too)
ROW_START	= $41FC00	; where each row of tiles begins in WALL_MAP and NEAR_MAP, from row -2 on

; The page of what the objects keep, 256 bytes from $40:F800 on. Each thing gets its place from VAR, behind the one before it: so no two lie in one
; place, and a page that is too full stops the build. All others ask for these places by their names
.macro VAR name, size
	name = VAR_AT
	VAR_AT .set VAR_AT + (size)
.endmacro
VAR_AT .set $40F800
VAR OBJECT_VARS, 162		; variables that several types look at (the crystal's place, Sue's state ...): object.inc names them
VAR REST_BITS,	32		; rest.s: a bit for each record that rests by the table, four bytes for the records of a step
VAR REST_NOTES,	48		; ... and what the object was like that it noted in the step before
VAR POOL_NOISE,	2		; src/pools: its own noise for pictures that flicker
VAR TURNS,	2		; with RESTING: the picture of all fans, 0 to 2, and of all pieces of a wall of light, 0 to 3, a byte each (step.s)
VAR pool_fifth,	2		; the first picture of the last cloud of smoke, 0 to 4
VAR BOSS_EYE_PLACE, 8		; src/bosses: x and y of the part that the camera follows. The parts are in bank $41, camera_on_point reads bank $40
.assert VAR_AT <= $40F900, error, "The page of what the objects keep is too full"
REST_NOTE	= 48
REST_ALL	= $8000		; in rest_slice

; ---- Registers of the SA-1 ----
.ifndef BMAP
BMAP		= $2225
DCNT		= $2230
SDA		= $2232
DDA		= $2235
DTC		= $2238
CFR		= $2301
CIC		= $220B
.endif
MATH_MODE	= $2250		; 0 = multiply, 1 = divide. Always left at 0
FACTOR_1	= $2251
FACTOR_2	= $2253		; the write starts it
PRODUCT		= $2306
QUOTIENT	= $2306
REMAINDER	= $2308

; ---- I-RAM ----
VAR_AT .set $3200
VAR places_free, 2		; from 256 on all places below this one are taken
VAR last_early,	2		; the last object at a place below 256
VAR resting,	2		; how many objects rest
VAR room_pictures, 4		; address of the room's table: for each sprite its first picture (r_pics), 0 = none. The loader sets it
VAR seed,	4		; the original's random generator
VAR free_first,	2		; records without an object, a queue
VAR free_last,	2
VAR free_count,	2
VAR dead_first,	2		; objects that are gone but still in the list, chained by e_floor
VAR ends_first,	2		; objects that a shot killed in this step and that ends_due (src/weapons/drops.s) still has to end, chained by e_floor
VAR ends_last,	2
VAR shake_first, 2		; objects with e_shaking > 0
VAR event_end,	2		; bytes used in EVENTS
VAR boxes_void,	2		; not 0: tiles have changed, so objects have to test their walls again:
BOXES_BETWEEN	= 1		;	those with a box that knows a tile between void_left and void_right, void_top and void_bottom
BOXES_ALL	= 2
BOXES_TOLD	= 3		;	the objects know it already (rest_wake), but Quote's walls and the boss, who come later in the step, do not
VAR void_left,	2		; places of tiles, as x and y are from their second byte on
VAR void_right,	2
VAR void_top,	2
VAR void_bottom, 2
VAR wide_objects, 2		; SHAPE_BROAD: some hit box reaches further than REACH_NARROW, SHAPE_VAST: than REACH_X
VAR reach_class, 2		; walk_after: the wide_objects that these are for
VAR reach_x,	2		; an object that can touch him is so near, + 1
VAR reach_y,	2
VAR reach_wide,	2		; twice that, + 1
VAR reach_high,	2
VAR way_now,	2		; and which of the ways ret_walls and ret_object show
VAR map_right,	2		; width and height of the room, as x and y from their second byte on
VAR map_bottom,	2
VAR map_pitch,	2		; bytes from one row to the next in WALL_MAP
VAR map_width,	2
VAR map_height,	2
VAR cell_at,	18		; where the 9 tiles of the original's order are, from the first one in WALL_MAP
VAR ret_walls,	4		; walk_after: where the slow ways go back to, for the lower and the upper record
VAR ret_object,	4
VAR window_base, 2		; handle of the first record in the window
VAR water_moves, 2		; not 0: the room has a level of water. Whoever changes water_y sets it, nothing more
VAR water_y,	4
VAR level_was,	2		; the boxes hold while the level stays near here (void_boxes, after.s)
VAR level_near,	2		; not 0: this object is near the level, so cells.s asks for it behind each tile
; Few shots, as nearly always: the second walk notes the objects that they are near to, so the weapons need no walk of their own (pass.s, hits.s)
VAR shots_few,	2		; 0: no. 1 (SHOTS_KNOWN): shots_from ... are right. 2 (SHOTS_NOTED): so is near_list
SHOTS_KNOWN	= 1
SHOTS_NOTED	= 2
VAR shots_from,	2		; the shots' lowest and highest x from its second byte on
VAR shots_to,	2
VAR shots_low,	2		; walk_after: the lowest e_x + 1 that can touch him or a shot, less 1, and how many there are
VAR shots_width, 2
VAR near_end,	2		; bytes used in near_list
VAR tiles_changed, 2		; not 0: set_tile was called since the shots last met the walls, so none of them knows any more how far its way is free (shots_vs_map)
VAR rest_hits,	2		; the first of the resting objects that a shot can hit, 0 = none; e_low of each leads to the next one, e_page to the one before (hit_resting)
VAR rest_at,	2		; rest.s: the object that it looks at next, of those that are awake
VAR rest_slice,	2		; ... and the eighth of the records whose resting objects it asks next; REST_ALL: all wake at the next step
VAR rest_px,	2		; where Quote was when it last looked, in half pixels
VAR rest_py,	2
VAR rest_cx,	2		; ... and the camera, in pixels
VAR rest_cy,	2
VAR rest_noted,	2		; the object of REST_NOTES, 0 = none
VAR pool_top,	2		; src/pools: the end of the highest small thing in POOL, 0 = there is none
VAR pool_seek,	2		; where it looks for a free one first
VAR pool_made,	2		; how many it made in this step
VAR pool_fly,	2		; the pictures of the room that it is in: the rows of what flies
VAR pool_rest,	2		; ... and of the rest. pool_room sets both
VAR pool_up,	2		; the rows of smoke with the direction up: the room's, or those in the cells of a weapon (pool_smoke_up)
VAR pool_up_less,	2	; ... how far behind pool_fly they are, one less
VAR pool_base,	2		; where the pool of this room begins and ends, as distances from POOL
VAR pool_stop,	2
; What create_object takes
VAR new_x,	4
VAR new_y,	4
VAR new_xspeed,	2
VAR new_yspeed,	2
VAR new_dir,	2
VAR new_parent,	2
VAR new_type,	2
VAR new_place,	2
VAR new_pic,	2		; r_pic of what is made now: 0 while the objects have their turn, else UNBORN_ROW: the original draws nothing before its first one
; Locals. Nothing in here survives a call; w_* belong to the walls and the contact, t_* to list.s and map.s
VAR t_1,	2
VAR t_2,	2
VAR t_3,	2
VAR t_4,	2
VAR t_5,	2
VAR t_6,	2
VAR t_7,	2
VAR t_8,	2
VAR w_masks,	18		; cells.s: the masks of the tiles, in the original's order
VAR w_reached_x, 6
VAR w_reached_y, 6
.assert POOL_LARGE + 129 * 16 <= WALL_MAP + 18769 && POOL_WAITS >= NEAR_MAP + POOL_LARGE - WALL_MAP && POOL_WAITS + 512 <= NEAR_MAP + 18769 && POOL_WAITS_FEW >= NEAR_MAP + MAP_SPACE, error, "The pool behind the map"
.assert VAR_AT <= $3300, error, "map.s, rest.s (in the walls' and the helpers' names) and src/pools reach these through the direct page LISTS"
VAR w_1,	2
VAR w_2,	2
VAR w_left,	2		; the four sides, relative to the tile (after.s)
VAR w_right,	2
VAR w_top,	2
VAR w_bottom,	2
VAR w_x,	2		; the object relative to the first of its tiles (cells.s)
VAR w_y,	2
VAR w_cx,	2		; relative to the tile that is tested
VAR w_cy,	2
VAR w_index,	2
VAR w_column,	2
VAR w_row,	2
VAR w_cells,	2
VAR w_cell,	2
VAR w_height,	2
VAR w_half,	2
VAR w_half_2,	2
VAR w_place_y,	4
VAR w_span_x,	2
VAR w_span_y,	2
VAR w_touch,	2
VAR w_bits,	2
VAR w_xspeed,	2
VAR w_yspeed,	2
VAR w_back,	2		; hit box
VAR w_upper,	2
VAR w_lower,	2
VAR w_dx,	2		; the player from the object (contact.s)
VAR w_dy,	2
VAR w_wet_x,	2
VAR w_wet_y,	2
VAR w_wall_x,	2
VAR w_wall_y,	2
w_slopes = w_wet_x			; mixed.inc: 2 * number + 2 of the slope in each row of the column in the middle, 3 words, 0 = none. Behind mixed_big only
VAR w_seen,	2
VAR w_walls,	2
VAR w_all,	2
VAR w_from_x,	4		; where the object came to: after.s, remember
VAR w_from_y,	4
VAR w_from_yspeed, 2
VAR w_fall,	2		; after.s, near: how far an object that rests has fallen for a moment
VAR w_way_on,	2
VAR w_level,	2		; after.s, level: TOUCH_WATER when it is far below the level, 0 when it is far above
VAR w_level_this, 2
VAR w_level_link, 2
ENGINE_LOCALS_END = VAR_AT	; the locals of the types' routines follow
; Locals of a type's routine: nothing in them survives the end of the routine, and no helper of the engine touches them
o_1		= ENGINE_LOCALS_END
o_2		= ENGINE_LOCALS_END + 2
o_3		= ENGINE_LOCALS_END + 4
o_4		= ENGINE_LOCALS_END + 6
o_5		= ENGINE_LOCALS_END + 8
o_6		= ENGINE_LOCALS_END + 10
o_7		= ENGINE_LOCALS_END + 12
o_8		= ENGINE_LOCALS_END + 14
; What the helpers take and give (helpers.s), in the walls' locals, which are free while the objects act
way_x		= w_masks		; angle_of: the way across and down, 4 bytes each, signed
way_y		= w_masks + 4
h_count		= w_masks + 8
h_range_x	= w_masks + 10
h_range_y	= w_masks + 12
h_how		= w_masks + 14
h_1		= w_masks + 16
h_at_x		= w_reached_x		; a place that a helper keeps: 4 bytes each
h_at_y		= w_reached_x + 4
h_2		= w_reached_y + 2
h_3		= w_reached_y + 4
near_list	= $337E		; the handle of each, and behind the last one 0. From walk_after to the end of shots_vs_objects
NEAR_AWAKE	= $40		; the walk notes so many bytes of handles, no more: shots_vs_objects may put them all onto the stack,
NEAR_SPACE	= $80		; ... and with those that rest there is space for so many
near_shots	= $3680		; the same places: a bit for each shot that is near. The lower end of the stack, which has 256 bytes for all programs: the drawing and the line
				; manager have it, but later in the frame. As near_list from walk_after to the end of shots_vs_objects
.assert near_list + NEAR_SPACE + 2 <= $3400 && near_shots + NEAR_SPACE <= $3700, error, "The list of the objects near the shots"
; While the objects act: where the one that acts was (objects/shared_between.inc), and the box without walls that a new one found last
; None of this outlives a frame: the shots are noted here, and the drawing sorts its sprites here. engine_step sets found_type and sight_count before
; the scripts, whose <CNP lets an object act at once, and again before the walk
way_from_x	= near_list + 66
way_from_y	= near_list + 68
found_type	= near_list + 70	; whose, 0 = nobody's yet in this step
found_box_x	= near_list + 72
found_box_y	= near_list + 74
found_box_w	= near_list + 76
found_box_h	= near_list + 78
sight_count	= $33CE			; goes down with everybody who is near enough to be shown between two steps; negative: nobody is (OUT_OF_SIGHT, objects/shared_between.inc)
.assert sight_count = near_list + 80, error, "sight_count stands behind found_box_h"
; Whom the picture shows between two steps: SIGHT is more than the widest picture and what the camera goes in a frame, in half pixels
SIGHT		= 2 * 112
SIGHT_WIDE	= 2 * 256 + 2 * SIGHT	; so far left of sight_from
SIGHT_MOST	= 26			; and nobody in the six frames of a group when so many of them were so near in the last step before it, each living shot counted as four of
				; them, that it is more than that: the case in about one frame in a hundred of
				; the story, and in four of five of the frames that are fuller than 88 %
SIGHT_ROOM	= $4000			; sight_count at the beginning of a step, and with the other sign in a crowd: more than there are objects
.assert near_list >= ENGINE_LOCALS_END + 16, error, "The list of the objects near the shots"
.assert VAR_AT <= $3400, error, "Too many variables of the engine"

VAR_AT .set $3400
; The player. The names are the original's; the numbers in the unit of time.inc
VAR p_x,	4
VAR p_y,	4
VAR p_xspeed,	2
VAR p_yspeed,	2
VAR p_dir,	2
VAR p_touch,	2		; TOUCH_*
VAR p_flags,	2		; the original's: $80 alive, 2 hidden, 1 looks for something to talk to
VAR p_hp,	2
VAR p_unit,	2		; 1 = the flying battery of the ending
VAR p_invincible, 2
VAR p_question,	2
VAR p_equipment, 2
VAR p_low_x,	2		; the lowest e_x + 1 that can touch him, less 1
VAR p_low_y,	2
VAR game_flags,	2		; the original's: 1 runs, 2 the buttons move him, 4 a script
VAR script_wanted, 2		; its number
VAR steps,	2
VAR p_hp_most,	2		; as much life as he can have
VAR p_point_x,	2		; walk_after: low words of p_x + PLAYER_POINT, p_y + PLAYER_POINT
VAR p_point_y,	2
.assert VAR_AT <= $342C, error, "Too many variables of the player: player.inc has its own from there on"
POOL_VARS	= $34F0		; the end of Quote's page, which he may fill up to here (player.inc): no direct page shows these
VAR_AT .set $34F0			; POOL_VARS
VAR sight_from, 2		; whose e_x + 1 is less than SIGHT_WIDE below this is shown between two steps (step.s, objects/shared_between.inc). 
VAR ends_made,	2		; how many of those that <DNA ended in this step had smoke (object_smokes, src/weapons/drops.s)
VAR pool_window, 2		; src/pools: what makes of a distance from POOL the place in the window
VAR pool_allow,	2		; so many clouds of bursts may come in this step
VAR pool_first,	2		; where the notes of this room begin, from POOL_WAITS on: 0, or in Oside WAITS_FEW,
VAR pool_in,	2		; ... where the next burst is noted,
VAR pool_out,	2		; ... and the one whose turn it is. Equal: none waits
VAR smoke_first, 2		; so many steps on a boss's great burst comes before the objects (boss_smokes)
.assert VAR_AT = $3500, error, "The variables behind Quote's"
