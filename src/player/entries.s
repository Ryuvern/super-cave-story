; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What scripts, rooms and items do to Quote and the camera, and the blocks that break.
; SA-1, A and X 16 bits, DB = 0. Rare, so D may be anything: these read and write with whole addresses, and D stays. What stands in src/names.inc is
; called with jsl from any bank. All change A, X and Y unless a line says otherwise.
.include "engine.inc"
.include "player.inc"
.include "numbers.inc"
.include "original.inc"
.global view_inside, place_exactly, him_shares, picture, lean_none, hold_asks, hold_ends, still_there
.segment "ENGINE"

.export player_up, player_away, player_shock, player_on_floor
; Read by the weapons, the drawing, the interface and the platform (src/names.inc)
.export p_up, p_down, p_exp_shown, p_air, p_air_shown, p_frame, p_shown, view_x, view_y, draw_x, draw_y
player_up	= p_up
player_away	= p_away
player_shock	= p_invincible
player_on_floor	= p_on_floor

FIRST_SMOKE	= 256			; place in the original's list from which on it looks for a free one

; The share for step_view's usual way, when he is the one that it follows. X = cam_mode
.macro SHARE_OF_HIM
	.if STEPS = 60
	ldx cam_mode
	lda f:him_shares,x
	sta cam_share
	.endif
.endmacro
; ... or somebody else: step_view takes its long way
.macro NOT_HIM
	.if STEPS = 60
	stz cam_share
	.endif
.endmacro
; player_new: a new game: all of him from the beginning, and then what a room begins with (player_start). Life is set by the scripts, which know
; what a saved game has. <INI, 0x414B50.
player_new:
	jsr stands_still
	lda #PLAYER_ALIVE
	sta p_flags
	stz p_sx
	stz p_sy
	stz p_dir			; to the right
	stz p_unit
	stz p_equipment
	stz p_invincible
	stz p_question
	stz p_touch
	stz p_exp_shown
	lda #T_1000
	sta p_air
	stz p_air_shown
	stz p_splashed
	stz p_wet
	stz p_wind
	stz p_on_floor
	stz p_up
	stz p_down
	stz p_odd
	stz p_walks
	stz p_frame
	stz p_frame_time
	stz keys
	stz taps
	stz boost_way
	stz boost_fuel
	stz look_x
	stz look_y
	stz cam_who
	stz cam_cast
	lda #0
	sta f:cam_held
	lda #16
	jsr divisor
	SHARE_OF_HIM
	; and what a room begins with

; MOST: how far the camera goes: 8 pixels less than the room. In the original they come from the 16 x 16 tiles it does not draw
.macro MOST size, screen, to
	lda size
	asl a
	asl a
	asl a
	asl a
	sec
	sbc #(screen) + 8
	sta to
	stz to + 2
	cmp #$8000
	ror a
	ror to + 2
	.repeat 6			; x 512
	cmp #$8000
	ror a
	ror to + 2
	.endrepeat
	sta to + 4
.endmacro
; player_start: a room begins: 0x420BE0. He stays as he was, hidden too, and his water goes on: who comes from water into water makes no splash. The
; camera follows him, because the object that it followed is gone. Behind it come player_place and camera_place.
; In:      map_width, map_height = those of the new room; p_unit.
player_start:
	stz quake_weak
	stz quake_strong
.if STEPS <> 50
	stz quake_seen_x
	stz quake_seen_y
.endif
	lda cam_who
	beq :+
	stz cam_who
	SHARE_OF_HIM
:	lda f:cam_held
	and #STILL			; the script behind the door has a picture of its own: camera_place
	sta f:cam_held
	stz cam_phase
	jsr lean_none
	lda #$FFFF			; the walls look at the map again
	sta at_x
.if CAMERA_AFTER
	stz slope_time
	stz slope_ys
.endif
	jsr sides
	MOST map_height, SCREEN_H, cam_most_y
	rtl

; sides: how far the camera goes to the left and right: cam_least_x, cam_most_x. Changes A.
; Without weight he is in Ironhead's arena, where the original's picture stands still (0x40F020 is not told where he is): ours never shows what that one does not.
.macro PIXEL_AT to, pixel
	lda #pixel
	sta to
	lda #.loword((pixel) * PIXEL)
	sta to + 2
	lda #.hiword((pixel) * PIXEL)
	sta to + 4
.endmacro
ARENA		= 320 + 8		; the left edge of the original's picture there
sides:
	lda p_unit
	cmp #1
	bne @room
	PIXEL_AT cam_least_x, ARENA
	PIXEL_AT cam_most_x, ARENA + 320 - SCREEN_W
	rts
@room:	PIXEL_AT cam_least_x, 8
	MOST map_width, SCREEN_W, cam_most_x
	rts

; stands_still: no speed. Changes no register.
stands_still:
	stz p_xspeed
	stz p_yspeed
	stz q_xs
	stz q_ys
	stz k_xs
	stz k_ys
	rts

; player_place: he stands in a tile and has no speed. The camera comes after him in its own way: at a door camera_place comes behind it. <MOV, 0x416AC0.
; In:      A = column, X = row.
player_place:
	stx p_y + 2			; tile x TILE: x 65536, then down
	ldx #0
	stx p_x
	stx p_y
	sta p_x + 2
.repeat 16 - TILE_SHIFT
	lsr p_x + 2
	ror p_x
	lsr p_y + 2
	ror p_y
.endrepeat
	stz p_sx
	stz p_sy
	stz look_x
	stz look_y
	lda #PLAYER_ASKS
	trb p_flags
	jsr stands_still
.if !CAMERA_AFTER
	jsr follow_him
.endif
	phd				; the picture shows him there at once
	lda #PLAYER_PAGE
	tcd
	jsr place_exactly
	pld
	jsr stars_place			; 0x420FA0: the three stars of the Whimsical Star begin where he is now, or they would come flying from where he was
	rtl
.if !CAMERA_AFTER
; follow_him: the place that the camera goes after is where he is now: follow_x, follow_y = p_x, p_y. Changes A
follow_him:
.repeat 2, N
	lda p_x + 2 * N
	sta follow_x + 2 * N
	lda p_y + 2 * N
	sta follow_y + 2 * N
.endrepeat
	rts
.endif

; player_look: he turns there and stands still. <MYD, 0x416B70. His picture changes at once, because a script may hold everything.
; In:      A = DIR_RIGHT, DIR_LEFT, or DIR_DOWN: away from us. Anything else counts as right.
player_look:
	cmp #DIR_DOWN
	beq @away
	cmp #DIR_LEFT
	beq :+
	lda #DIR_RIGHT
:	sta p_dir
	lda #PLAYER_ASKS
	trb p_flags
	bra stop_sideways
@away:
	lda #PLAYER_ASKS
	tsb p_flags
	sta p_away
	sta p_odd			; his step looks after PLAYER_ASKS
stop_sideways:
	stz p_xspeed
	stz k_xs
	stz q_xs
	stz keys			; as without a button
	phd
	lda #PLAYER_PAGE
	tcd
	jsr picture
	pld
	rtl

; player_look_at: he turns to the first living object with event A and stands still. When nobody has it he only looks at us again. <MYD with an
; event.
player_look_at:
	jsr where_is
	bcs @none
	sta p_dir
	lda #PLAYER_ASKS
	trb p_flags
	bra stop_sideways
@none:	lda #PLAYER_ASKS		; nobody has it: he neither turns nor stops, but he looks at us again (0x416B70)
	trb p_flags
	rtl

; player_push: he looks to side A, DIR_LEFT or DIR_RIGHT, and is thrown the other way, and up. <MYB, 0x470150.
player_push:
	cmp #DIR_LEFT
	beq thrown
	lda #DIR_RIGHT
thrown:
	sta p_dir
	tax
	lda #U_200
	cpx #DIR_LEFT
	beq :+
	lda #.loword(-U_200)
:	sta p_xspeed			; not k_xs: his step sees the change
thrown_up:
	lda #.loword(-U_200)
	sta p_yspeed
	lda #PLAYER_ASKS
	trb p_flags
	rtl
; player_push_from: he looks at the first living object with event A and is thrown away from it; when nobody has it, only up. <MYB with an event.
player_push_from:
	jsr where_is
	bcc thrown
	bra thrown_up			; nobody has that event: only up

; where_is: on which side of him is the first living object with event A?
; Out:     A = DIR_LEFT or DIR_RIGHT; carry set = nobody has it. At his own x it counts as right.
; Changes: X.
where_is:
	jsr object_of_event
	bcs @none
	lda f:RECORDS + r_x,x		; he stands right of it: it is on his left
	cmp p_x
	lda f:RECORDS + r_x + 2,x
	sbc p_x + 2
	bvc :+
	eor #$8000
:	bmi @left
	lda #DIR_RIGHT
	clc
	rts
@left:	lda #DIR_LEFT
	clc
@none:	rts

; player_stop: he stops sideways. <MM0. Changes no register.
player_stop:
	stz p_xspeed
	stz k_xs
	stz q_xs
	rtl
; player_hide: he is not seen and does not move, until player_show. <HMC, <SMC. They change A.
player_hide:
	lda #PLAYER_HIDDEN
	tsb p_flags
	stz p_shown			; at once, also in a frozen world, where no step_view does it
	rtl
player_show:
	lda #PLAYER_HIDDEN
	trb p_flags
	lda p_flags
	and #PLAYER_ALIVE
	sta p_shown
	rtl
; player_steady: he is not hurt any more, so he and the status display don't blink: both are seen from this picture on. Changes A.
player_steady:
	stz p_invincible
	stz hud_hurt
	lda p_flags
	bit #PLAYER_HIDDEN
	bne :+
	and #PLAYER_ALIVE
	sta p_shown
:	rtl
; player_unit: how he moves: A = 0 as always, 1 without weight, 2 not at all. <UNI. The camera has other limits without weight (sides). Changes A.
player_unit:
	sta p_unit
	jsr sides
	lda #1				; the usual step may have a PLAYER_ASKS to look after
	sta p_odd
	rtl
; player_equip: A = all that he wears now, EQUIP_*. Without a booster its flight ends. Changes A.
player_equip:
	sta p_equipment
	and #EQUIP_BOOSTER1 | EQUIP_BOOSTER2
	bne :+
	stz boost_way
	stz boost_fuel
:	rtl

; player_heal: A more life, as much as he can have. 0x419C60. What the interface shows of a loss, the number and the long bar, follows at once: it
; does not fall any more. When he has less than 0 even then, he stays dead and the display is not told. Changes A.
player_heal:
	clc
	adc p_hp
	bmi @dead
	cmp p_hp_most
	bcc :+
	lda p_hp_most
:
	.import health_shown
	sta health_shown
@dead:	sta p_hp
	rtl

; ---------------------------------------------------------------- camera

; camera_on_player: the camera follows Quote again. A = the original's divisor. <FOM.
camera_on_player:
	jsr divisor
	lda cam_who
	cmp #CAMERA_STANDS
	beq @done				; a scene without him, whose script says <FOM all the same: only the next room ends that
	lda cam_who
	beq @him
	jsr hold_ends
	stz cam_who
@him:	SHARE_OF_HIM
	lda f:cam_held
	bit #STILL
	beq @done
	NOT_HIM				; the picture stands all the same (view.s)
@done:	rtl
; camera_on_object: it follows the first living object with event A; X = the divisor. <FON.
camera_on_object:
	phx
	jsr object_of_event
	bcc :+
	plx				; nobody: it stays as it was, with the divisor that it had (0x40F250)
	rtl
:	jsr hold_asks			; the picture may stand, when it shows him already (view.s)
	stx cam_from
	pla
	jsr divisor
	lda #1
	sta cam_who
	NOT_HIM
	rtl
; camera_on_point: it follows a point, for bosses. A = the divisor, X = where in bank $40 its x and y stand, 4 bytes each. It is read in every step.
camera_on_point:
	jsr divisor
	jsr hold_ends
	stx cam_from
	lda #2
	sta cam_who
	NOT_HIM
	rtl
; divisor: cam_mode from the original's divisor in A, which says what part of the way the camera goes in a step: 1 = all of it at once, up to 16, up
; to 32, more = 64. Keeps X. Changes Y.
divisor:
	ldy #0
	cmp #2
	bcc :+
	ldy #2
	cmp #17
	bcc :+
	ldy #4
	cmp #33
	bcc :+
	ldy #6
:	sty cam_mode
	rts

; camera_quake, camera_quake_strong: the ground shakes for A steps of the original. <QUA. They change no register.
camera_quake:				; `quake` counts them with the clock of 50
	sta quake_weak
	rtl
camera_quake_strong:
	sta quake_strong
	rtl

; camera_place: the camera at once on Quote, he in the middle, and then inside of the room; when the script behind the door has a still picture,
; there. 0x40F130.
camera_place:
.macro PLACE_CAMERA at, player, half
	.local offset
	offset = (8 - (half)) * PIXEL
	lda player
	clc
	adc #.loword(offset)
	sta at
	lda player + 2
	adc #.hiword(offset)
	sta at + 2
.endmacro
	PLACE_CAMERA cam_x_at, p_x, SCREEN_W / 2
	PLACE_CAMERA cam_y_at, p_y, SCREEN_H / 2
	stz cam_phase
	jsr view_inside
	lda f:cam_held
	bit #STILL
	beq :+
	jsr still_there
:	rtl

; camera_scene: a scene without Quote has a place of its own for the camera, behind camera_place at a room's beginning. The original shows such a
; scene as one fixed picture of 320 x 240, with Quote hidden in a corner; ours is smaller, and following him it would cut off half of the people.
; scenes.inc has the list. In: A = room. In all other rooms nothing happens.
.macro SCENE room, column, row
	.assert (column) < 128 && (row) < 128, error, "camera_scene writes 16 bits of a place in 1/512 pixel"
	.word room, (column) * PIXEL, (row) * PIXEL
.endmacro
scenes:
.include "scenes.inc"
SCENES_SIZE	= * - scenes
camera_scene:
	ldx #0
:	cmp f:scenes,x
	beq @there
	inx
	inx
	inx
	inx
	inx
	inx
	cpx #SCENES_SIZE
	bne :-
	rtl
@there:
	lda f:scenes + 2,x
	sta cam_x_at
	stz cam_x_at + 2
	lda f:scenes + 4,x
	sta cam_y_at
	stz cam_y_at + 2
	lda #CAMERA_STANDS
	sta cam_who
	NOT_HIM
	jsr view_inside
	rtl

; ---------------------------------------------------------------- blocks

; tile_break: a shot has met the block at column X, row Y, attribute $43. The next lower block number takes its place. 0x4029B0: sound, four
; clouds of smoke. The shot itself, and its effect 2, are the caller's. Changes new_*, t_*, too.
tile_break:
	stx keep_x
	sty keep_y
	lda #SOUND_BREAK
	jsr sound_new
.macro TILE_TO from, to
	lda from
	sta to + 2
	stz to
	.repeat 16 - TILE_SHIFT
	lsr to + 2
	ror to
	.endrepeat
.endmacro
	TILE_TO keep_x, new_x
	TILE_TO keep_y, new_y
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
	lda #4
@smoke:
	pha
	ldx #.loword(-U_200)
	ldy #U_200
	jsr random_between
	sta new_yspeed			; the original's order: the last argument first
	ldx #.loword(-U_200)
	ldy #U_200
	jsr random_between
	sta new_xspeed
	lda #TYPE_CLOUD
	ldy #FIRST_SMOKE
	jsr create_object
	pla
	dec a
	bne @smoke
	; The block's number, less one
	lda map_width
	sta FACTOR_1
	lda keep_y
	sta FACTOR_2
	lda keep_x
	clc
	adc PRODUCT
	tax
	lda f:BLOCK_MAP,x
	dec a
	and #$00FF
	ldx keep_x
	ldy keep_y
	jsr set_tile
	rtl

keep_x	= rx				; free between two steps of the walls
keep_y	= ry
