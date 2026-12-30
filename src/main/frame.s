; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; A frame of the game: every call, in the original's order. This file stands in the engine's bank, because most of what it calls is there (jsr);
; what runs rarely is in modes.s.
; D changes on the way: 0 for the engine's near routines, $3000 for the far ones, DRAW_D while sprites are drawn.
; TO_NEAR, TO_FAR and TO_DRAWING mark the places. DB stays 0.
; Nothing here keeps A, X or Y.
.include "main.inc"
.export game_frame, step_scripts, small_left, small_limit

; Who is shown only in part: src/sprites/cuts.s. 8 cycles when there is nobody
.macro CUTS what
	.local @nobody
	lda f:drawn_cuts
	beq @nobody
	jsl what
@nobody:
.endmacro

.import pool_draw : far			; the small things (src/pools/draw.s)

.segment "MAINRAM"
main_mode:	.res 2			; MODE_*
play_time:	.res 4			; frames of the game since it began, without screens and loading
small_left:	.res 2
event_begun:	.res 2			; the frame (play_time) in which the last event began
main_front:	.res 2			; sprites of the interface in this frame: the first ones of the table
small_limit:	.res 2			; what small_left began with in this frame

.segment "ENGINE"
.a16
.i16

; game_frame: far, D = $3000, DB = 0, and leaves them so. A mode of its own has the frame, or the game.
; The pause comes before the step, as the original's Esc does (0x410400), whatever has the frame. The question costs 9 cycles.
game_frame:
	lda <pad_pressed
	bit #BUTTON_PAUSE
	bne @pause
	ldx main_mode
	beq play
	jml other_mode
@pause:	jml pause_asked

AIM_LEAVES	= POOL_LEAVES << SMALL_COSTS
.if STEPS <> 50
; two parts of `shown_again` that are seldom gone through
	.align 2
aim_great:				; a boss's great burst has to hide him
	lda #GREAT_AIM + AIM_LEAVES
	bra aimed
	.align 2
aim_late:				; the last frame was longer than it may be
	.repeat SMALL_COSTS
	sec
	ror a
	.endrepeat
	clc
	bra aim_changes
.endif

; ---------------------------------------------------------------- the game
; play: a whole frame in which the world makes a step, then its picture. modes.s comes here too, by jsl or jml.
; In: D = $3000. Out: D = $3000, rtl. Changes everything that moves. When a script gives the frame
; to a mode of its own, the step is not finished (step_scripts).
play:
	TO_NEAR
	jsr engine_step			; scripts, Quote, objects, boss, walls, contact, shots, effects. step_scripts, below, may end it
	lda event_end
	beq :+
	jsr events			; before the camera: a quake shows in the same step
:
	jsr step_view
	lda pad_pressed
	beq :+
	jsr buttons
:
	TO_FAR
	ldx event_end			; last: Quote's footstep, the change of weapon and a new level have made theirs just now
	beq :+
	jsl fsound_step_events
:
	jsl back_step

; ---------------------------------------------------------------- the picture. A game that stands still for a script goes on here
; stands: a frame of the game without a step: time goes by, the picture is drawn. shown_again: the picture alone.
; shows: the same with A = how many small things may be drawn.
; In: D = $3000. Out: as play. Changes small_left, main_front; shown_again at 60 steps small_limit, too; stands also play_time and the bubble's count
stands:
	inc play_time
	bne :+
	inc play_time + 2
:	jsl bubble_counts
shown_again:				; the same picture once more, and no time goes by: the room is still dark (modes.s, waits). shown_paused, below: the pause stands in front of it
	.if STEPS = 50
	lda #SMALL_MOST			; the comparison build shows all of them
	.else
	; How many small things may be drawn: as many as the last frame showed, and more or fewer by what it left
	ldx a:smoke_first
	bne aim_great
	lda #FRAME_AIM + AIM_LEAVES	; POOL_LEAVES more than are counted
aimed:	sec				; the time that was left, 2 ^ SMALL_COSTS units for one more small thing
	sbc a:sh_busy			; in 16 cycles
	bcc aim_late
	.repeat SMALL_COSTS
	lsr a
	.endrepeat
aim_changes:
	adc small_limit			; C may be 1: one more or less is nothing
	sec
	sbc small_left			; limit less left: so many were drawn, without the effects
	bmi @least
	cmp #SMALL_LEAST
	bcs :+
@least:	lda #SMALL_LEAST
:	cmp #SMALL_MOST
	bcc :+
	lda #SMALL_MOST
:	sta small_limit
	.endif
shows:	sta small_left
	jsl ui_begin			; its sprites come first: in front of all others
	lda ui_sound
	beq :+
	jsl host_sounds
:
	ldx view_x
	ldy view_y
	jsl fcamera_show
	lda <oam_next			; both are in the platform's page, which D shows here
	sec
	sbc <pkt_base
	lsr
	lsr
	sta main_front
	lda fade_state
	cmp #FADE_DONE
	bne :+
	jmp covered
:
	.if STEPS <> 50
	lda f:ride_x
	ora f:ride_y
	ora f:ride_last
	beq :+
	jsl ride_shown			; he stands on something, or it pushes him: he goes with its picture. All others below place what is his from draw_x, draw_y
:
	.endif
	jsl colour_world		; where the water and Quote's light are, and whether the fire burns
	jsl back_frame			; before the colours: a sky's shades go with its rows
	jsl colour_frame
	jsl currents_frame

	; The sprites. D shows their page from draw_begin to draw_lines.
	; Later = in front. The original's order: boss, objects, shots, Quote, stars, effects, numbers
	lda main_front
	clc
	adc #DRAW_LATER
	.if STEPS <> 50
	ldx a:smoke_first
	beq :+
	jsr smoke_keeps
:	.endif
	tax
	lda game_flags			; the world is held (<PRI, "Want to retry?"): what stands still is chosen as in the picture before. When a line is too full nobody takes turns then: that
	lsr				; is for what moves. draw_begin adds the 1 again
	bcs :+
	lda f:KEPT_FRAME
	dec
	sta f:KEPT_FRAME
:
	ldy room_draws
	TO_DRAWING
	lda a:pkt_base
	jsl draw_begin
	jsl draw_camera			; takes nothing: it knows the camera's exact place, cam_x and cam_y are whole pixels only
	lda #0				; bytes to leave for jobs that come later: none, the water has asked already
	jsl sprites_send		; Quote's picture, a new weapon, what the room's sprites wait for
	jsl draw_boss
	CUTS cuts_before		; 8 cycles
	lda a:level_layer		; bit 15: a sky of clouds, no room (71 and 78). The original makes its clouds at the head of its list: behind everybody
	bpl :+
	jsl pool_draw
:
	ldy draw_first
	jsl draw_fair			; draw_objects, and once more when the places were shared out wrongly
	lda boss_there			; without a boss his words are walls of the two largest rooms (src/bosses/frame.s)
	beq :+
	lda f:d_at
	sta f:boss_mark			; what comes later is in front of all objects
:
	CUTS cuts_after			; ... and what is seen of their pictures
	lda main_front			; from here on everybody may take what is left, but he is always seen: draw_player gives back what he does not need
	clc
	adc #QUOTE_KEPT
	tax
	jsl draw_leave
	lda a:level_layer
	bmi :+				; done
	jsl pool_draw			; objects in the original
:
	jsl draw_shots
	jsl draw_player
	jsl draw_stars
	lda a:flash_left
	ora a:star_state
	bne white_all
last_drawn:
	jsl draw_effects
	jsl draw_numbers
	.if STEPS <> 50
	lda a:smoke_first
	beq :+
	lda main_front			; for the count of what everybody wanted: these are the smoke's and are not shared out in the next frame
	clc
	adc #QUOTE_KEPT
	jsr smoke_keeps
	tax
	jsl draw_leave
:	.endif
	jsl draw_end
sprites_done:
	jsl sprites_look		; ... and what they will need soon
	lda f:KEPT_FRAME
	jsl draw_lines
	TO_FAR
	jsl ui_end
	rtl
white_all:	; a hard flash, or the star when it covers the screen: white in front of the room; effects, numbers and the interface in front of the white (0x410400)
	lda f:colour_white
	beq last_drawn
	ldx main_front
	jsl draw_anew
	bra last_drawn

.if STEPS <> 50
; smoke_keeps: A + the entries that the objects leave for the smoke of a boss's great burst (boss_smokes). C = 0 in and out. DB = 0, any D
smoke_keeps:
	pha
	lda a:smoke_first
	asl a
	cmp #SMOKE_KEEPS
	bcc :+
	lda #SMOKE_KEEPS
	clc
:	adc 1,s
	sta 1,s
	pla
	rts
.endif

; shown_paused: far, D = $3000. shown_again for the pause (modes.s): with as many small things as the picture before it had. Its frames are short, so by the
; rule above a burst that he stops in the middle of would go on growing
shown_paused:
	.if STEPS = 50
	lda #SMALL_MOST
	.else
	lda small_limit
	.endif
	jmp shows

; Faded out: nothing but the interface can be seen, so no sprite of the game is shown. The objects' chain is gone through all the same, because it asks
; for the pictures: they have to be there when the light comes back.
; In: D = $3000. Out: as play
covered:
	jsl back_frame
	; The dots of moving water go on unseen, as the original's counter does in every step (0x413E40): currents_frame without its tiles
.if STEPS = 60
	lda current_part		; 5/3 pixels
	clc
	adc #2
	cmp #3
	bcc :+
	sbc #3
:
	sta current_part		; C = one pixel more
	lda current_px
	adc #1
.else
	lda current_px
	clc
	adc #2
.endif
	and #15
	sta current_px
	ldx #REST_FADE			; a flash goes on over it
	lda colour_rest
	beq :+
	ldx #REST_MENU			; but not in a pause
:	stx colour_rest
	jsl colour_frame
	stz colour_rest
	lda main_front
	clc
	adc #DRAW_LATER			; the same number as in every other frame: draw_begin
	tax
	ldy room_draws
	TO_DRAWING
	lda a:pkt_base
	jsl draw_begin
	jsl draw_camera
	lda #0
	jsl sprites_send
	jsl draw_boss
	CUTS cuts_before
	ldy draw_first
	jsl draw_objects
	lda boss_there
	beq :+
	lda f:d_at
	sta f:boss_mark			; boss_front comes here, too: a mark from the packet before would lead it through everything between the two
:
	CUTS cuts_after
	ldx main_front
	jsl draw_forget			; in place of draw_end; the interface's entries stay
	jmp sprites_done

; load_look: far. A frame of the loader: only the interface, as it stands. No time goes by.
.export load_look : far
; Called by room_step (src/room/room.s). In: D = $3000, and keeps it. Changes step50, which is 0 behind it: no letter, no step of a fade
load_look:
	stz step50
	lda menu_on
	cmp #SCREEN_CREDITS		; their figures stand where the room's sprites come: they are gone until the new ones have come with those (menu_credits_cells)
	beq :+
	jsl ui_begin
:
	jsl ui_end
	rtl

; ---------------------------------------------------------------- the head of a step
; step_scripts: the engine's step calls it first. D = 0, and leaves it so. What was asked for in the step before begins; the script goes on, in a
; frame of step50 (script_step asks for itself). When a script stops the game, opens a screen or enters a room, the rest of this step must not
; happen: then this routine doesn't go back to engine_step, but drops its return address and that of game_frame.
; Without a script: 24 cycles with the call.
step_scripts:
	lda script_wanted
	bne @wanted
	lda script_mode
	bne @runs
	rts
@wanted:
	stz script_wanted
	D_FAR
	jsl script_start_event
	lda play_time
	tax
	dec a
	cmp event_begun
	stx event_begun
	beq @step			; one began in the last frame, too: he stands in a trigger whose script ends at once (Sand Zone 340), and the clock would never miss a frame
	lda #1				; its first turn comes in this frame, whatever the clock of 50 says: else one time in six the world makes a step with his buttons
	sta step50			; in the scene (jump, shot, another weapon) before <KEY takes them. As behind a door: scripts_step
	bra @step
@runs:
	TO_FAR
@step:
	jsl script_step
	; While a script has the controls no press is for the gun, as in the original, where one look serves both. Ours at the fire button can come a frame later
	; (packet_begin): by then the text that this press has closed may be gone, and he would fire
	lda pad_pressed
	and #BUTTON_FIRE
	beq :+
	lda game_flags
	bit #GAME_CONTROL
	bne :+
	lda #BUTTON_FIRE
	tsb fire_held
	stz fire_new			; whichever of the two looks it was
:
	lda main_mode
	cmp #MODE_STOPS
	bcs @other
	lda room_state
	bne @door
	lda game_flags
	lsr				; GAME_MOVES
	bcc @frozen
	TO_NEAR
	rts

@door:	; the first dark frame of the loader is this one: nothing is in its packet yet
	jsl left_room
@other:
	pla
	pla
	lda main_loaded
	bne @loads
	jml other_mode
@loads:	; <LDP: the saved game has been read in this frame. With the pictures of a big room it would take longer than a frame. So the loader begins with
	; the next one, and this one's packet is dark blue as the screen behind the fade
	jml colour_cover
@frozen:
	TO_NEAR
	pla
	pla
	lda event_end			; <CMP and the like work in a frozen game, too: their smoke is there at once
	beq :+
	jsr effects_events
	jsr events
	ldx event_end
	jsl fsound_step_events
:
	jsr engine_stands
	TO_FAR
	jmp stands

; ---------------------------------------------------------------- behind the step
; events: what the parts have noted in this step, but the sounds: those come behind all that can add one. D = 0. The weapons have taken effects, numbers, hits, experience and
; missiles already.
events:
	ldx #0
@one:
	lda f:EVENTS,x
	cmp #EVENT_TILE
	bcc @next			; sounds, effects, numbers: the most
	cmp #EVENT_SHAKEN + 1
	bcs @next
	phx
	asl
	pha
	lda f:EVENTS + 2,x
	tay				; its number
	plx
	jsr (.loword(event_ways) - 2 * EVENT_TILE,x)
	plx
@next:
	txa
	clc
	adc #EVENT_SIZE
	tax
	cpx event_end
	bcc @one
	rts
; Behind the table: Y = the event's number, D = 0, and D is 0 again behind them. They may change everything else but the stack, on which `events` keeps the
; event's place
event_ways:	.addr tile_event, quake_event, shaken_event	; from EVENT_TILE on
.assert EVENT_QUAKE = EVENT_TILE + 1 && EVENT_SHAKEN = EVENT_TILE + 2, error
shaken_event:				; the damage of an object that was hit and has shaken
	tyx
	jmp number_behind
quake_event:
	tya
	jsl camera_quake
	rts
tile_event:				; the picture of a block
	lda 3,s				; the event's place, behind the return address
	tax
	phy
	lda f:EVENTS + 8,x
	tay				; row
	lda f:EVENTS + 4,x
	tax				; column
	lda 1,s
	D_FAR
	jsl fmap_set_block
	TO_NEAR
	ply
	rts

; buttons: the original asks for them behind the step and before the scripts: list of items and map without a script, the weapon's two while he has the
; controls. D = 0, and is lost.
buttons:
	ldy main_mode
	bne @done			; the opening has no Quote
	lda game_flags
	bit #GAME_SCRIPT
	bne @weapon
	lda pad_pressed
	bit #BUTTON_ITEMS
	bne @items
	bit #BUTTON_MAP
	beq @weapon
	lda p_equipment
	bit #EQUIP_MAP
	beq @weapon
	TO_FAR
	jsl open_map
	bra @opened
@items:
	TO_FAR
	jsl open_items
@opened:
	stz pad_pressed			; or the screen would take the same press for "away from here"
	rts
@weapon:
	lda game_flags
	bit #GAME_CONTROL
	beq @done
	lda pad_pressed
	bit #BUTTON_NEXT
	bne @right
	bit #BUTTON_PREVIOUS
	beq @done
	jmp weapon_previous
@right:
	jmp weapon_next
@done:
	rts

; ---------------------------------------------------------------- for modes.s, which is in another bank: far, any D
; near_start: power-on: an empty world (engine_start). near_stars: a game begins, new or saved, or he has got
; another place in it: no stars, and no enemy has shot.
; Both keep D.
near_start:				; power-on: an empty world
	phd
	D_NEAR
	jsr engine_start
	pld
	rtl
near_stars:				; a game begins: no stars, and no enemy has shot
	phd
	D_NEAR
	jsr stars_start
	jsr engine_forgets
	pld
	rtl
