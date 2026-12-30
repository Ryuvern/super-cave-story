; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Colour effects, SA-1 side: queues the gradient's table and the layer of light when a room is entered, and fills the packet's effect
; block and the window table every frame. The backgrounds (src/backgrounds) load the pictures and move them.
; All routines: SA-1, A16, X16, D = $3000, DB = 0; those that other files call end in RTL.
.include "platform.inc"
.include "snes.inc"
.include "colour.inc"
.export scene, look
.import up_left : abs		; bytes that this packet may still send
.import water_here : far		; the interface's: the room has the Core's water on layer 3
.import game_flags : abs		; bit 0 = the world moves: a flash waits while it stands

DARK_BLUE	= $1000			; the backdrop of the original (0, 0, $21)

; Layers in TM, TS, TMW and CGADSUB
LEVEL		= $01
PICTURE		= $02
TEXT		= $04
OBJ		= $10
BACKDROP	= $20
ON_SUB		= $02			; CGWSEL: the other colour comes from the sub screen
IN_WINDOW	= $10			; CGWSEL: math inside the window only
RED		= $20			; COLDATA: which channel
GREEN		= $40
BLUE		= $80

LIGHT_MIDDLE	= 128			; the light in its map of 512 x 512, dark everywhere further away
LIGHT_FAR	= 128			; a light this far outside the screen leaves it dark

NO_LAMPS	= $FFFF			; lamps_shown: neither
LIT_COST	= LIT_PALETTES - LIGHT_PALETTE	; bytes that the vertical blank has to send more with them than COLOUR_COST counts

SKY_MAP_HALF	= 256			; lines of the upper half of a sky's map
SKY_ROWS_AT	= PKT_FX + FX_TABLES + WINDOW_BYTES + 3	; the backgrounds' table of a sky: y of its still part

.segment "COLOURDP"			; nothing here survives a call
work:		.res 8
row_top:	.res 2			; window tables, all in room pixels: first line without an entry,
row_end:	.res 2			;   end of the run being written,
row_bottom:	.res 2			;   end of the picture
row_next:	.res 2			; address of the next run
row_out:	.res 2			; end of the table being built, offset in bank $40
row_start:	.res 2			;   and its start
span:		.res 2 * 4		; two spans: left, right, left, right

.segment "COLOURRAM"
colour_on:	.res 2			; setting: COLOUR_WATER, COLOUR_GRADIENTS, COLOUR_GLOW; 0 = the original look
colour_soft:	.res 2			; setting: 1 = flashes are soft
colour_rest:	.res 2			; REST_...: what covers the room or stands in front of it
colour_layers:	.res 2			; TM of this frame, and
colour_screens:	.res 2			; TS and, in the high byte, TMW: for the interface's table of layers
colour_zero:	.res 2			; colour 0 of this frame's look
channels_now:	.res 2			; HDMA channels of this frame
scene:		.res 2			; address of the scene record
look:		.res 2			; address of the look in use
on_shown:	.res 2			; the value of colour_on that it was chosen for
next_frame:	.res 2			; sh_frames, when colour_frame is called in every frame; else the registers are set again
half_lines:	.res 2			; bytes from FX_PRIME_AT to FX_SECOND in this room
surface_y:	.res 2			; water level in the room
light_x:	.res 2			; centre of the light on the screen
light_y:	.res 2
lamps_on:	.res 2			; 1 = the fire burns, 0 = it is out; or how bright a light is that comes and goes
light_left:	.res 2			; a fire: ticks to the next palette,
light_step:	.res 2			;   its number * bytes of a palette,
light_first:	.res 2			;   where the palettes for lamps_shown begin
lamps_shown:	.res 2			; lamps_on when the colours in use were chosen
lamp_at:	.res 2			; world.s: record of the fireplace, the teleporter or the wave, 0 = not looked for yet
boss_screen:	.res 2			; BG2SC while a boss has layer 2, 0 = the room has it. High byte: BG1SC or 0
window_at:	.res 2			; window table in use: WINDOW_A or WINDOW_B
window_key:	.res 4			; what it was built for
flash_left:	.res 2			; steps of the flash still to come, or FLASH_OVER: none, but this frame is white
star_state:	.res 2			; 0 = none, 1 = growing, 2 = shrinking
star_size:	.res 4			; half its width: fraction in 1/512 (upper nine bits), then whole pixels
star_speed:	.res 2			; whole pixels per step
star_x:		.res 2			; its centre in the room, in pixels
star_y:		.res 2
colour_black:	.res 2			; not 0: colour 0 is black, not the look's: the opening (colour.inc)

.segment "BWREST1" : far		; read seldom, so not on-chip; not in BWREST, which is full
colour_white:	.res 2			; not 0: a hard flash or the star covers the whole screen in this frame, all but the interface. Only while one of them runs
.export colour_white : far, flash_left, star_state
light_rises:	.res 2			; world.s: how far a light has come that comes and goes, in pictures
dots_at:	.res 2			; SCENE_DOTS of the room
dots_shown:	.res 2			; COLOUR_GLOW = the blocks above the lava have their light

.segment "MAINRAM"			; COLOURRAM's area, 128 bytes for four parts, is full
star_cam_x:	.res 2			; the camera of the picture before: as in the original the star follows the quake and the camera a picture late
star_cam_y:	.res 2

.segment "GAMECODE"
.a16
.i16

; TABLE_BANK: DB = the bank with the effects' tables; I-RAM is there too. The caller has pushed DB.
.macro TABLE_BANK
	pea COLOUR_BANK << 8 | COLOUR_BANK
	plb
	plb
.endmacro

; FX2: store two neighbouring bytes of the packet's effect block at once.
.macro FX2 field, low, high
	lda #(low) | (high) << 8
	sta f:BWRAM + PKT_FX + field,x
.endmacro

; ---------------------------------------------------------------- start

; colour_boot: called once by game_init. All effects are on and flashes are soft until the caller sets colour_on and colour_soft
; from the player's settings. Changes A.
colour_boot:
	lda #COLOUR_ALL
	sta colour_on
	lda #1
	sta colour_soft
	stz colour_rest
	stz flash_left
	stz star_state
	stz boss_screen
	stz colour_black
	rtl

; ---------------------------------------------------------------- entering a room

NO_KEY	= $FFFF				; window_key: fits no camera position

; colour_room: prepare the effects of a stage, set its registers, and queue its table of lines and its light, straight from ROM: up to 18 KB. Call it
; behind back_room (which writes over FX_COLOUR), in a packet that keeps the screen dark (screen_set $80), when the packet before was dark too.
; In: A = number of the stage. Changes A, X, Y.
colour_room:
	phb
	TABLE_BANK
	asl
	tay
	ldx a:colour_scenes,y
	stx scene
	lda #NO_KEY
	sta window_key
	lda sh_frames			; the next colour_frame sets the registers again
	dec
	sta next_frame
	lda #SCREEN_H * 16		; far below, until the game says otherwise (world.s)
	sta surface_y
	lda #1
	sta lamps_on
	stz light_left
	stz light_step
	stz lamp_at
	lda #0
	sta light_rises
	lda a:SCENE_DOTS,x
	sta dots_at
	lda #COLOUR_GLOW		; so the loader has left them
	sta dots_shown
	stz boss_screen
	stz flash_left			; 0x40EE60: a flash or the star of the room before ends with it
	stz star_state
	lda #WINDOW_A
	sta window_at
	; What the stage never changes goes into both packets now, not in every frame: the bytes to set up above line 0, the first
	; of layer 2's colours, and the lines of a gradient that hangs on the screen. Nothing but colour.s writes behind the first byte
	; of a packet's effect block (the window tables live there too).
	lda a:SCENE_COLOUR,x
	sta f:BWRAM + PACKET_A + PKT_FX + FX_COLOUR
	sta f:BWRAM + PACKET_B + PKT_FX + FX_COLOUR
	lda a:SCENE_PRIME,x
	sta f:BWRAM + PACKET_A + PKT_FX + FX_PRIME
	sta f:BWRAM + PACKET_B + PKT_FX + FX_PRIME
	clc
	adc #HALF_LINES * LINE_BYTES
	sta half_lines
	lda #LINES_AT + LEAD * LINE_BYTES
	sec
	sbc a:SCENE_PRIME,x
	sta f:BWRAM + PACKET_A + PKT_FX + FX_LINES
	sta f:BWRAM + PACKET_A + PKT_FX + FX_PRIME_AT
	adc a:SCENE_SHIFT,x		; (carry is set, so one less:)
	dec
	sta f:BWRAM + PACKET_B + PKT_FX + FX_LINES
	sta f:BWRAM + PACKET_B + PKT_FX + FX_PRIME_AT
	clc
	adc half_lines
	sta f:BWRAM + PACKET_B + PKT_FX + FX_SECOND
	sec
	sbc a:SCENE_SHIFT,x
	sta f:BWRAM + PACKET_A + PKT_FX + FX_SECOND
	lda a:SCENE_LINES_SIZE,x
	beq @light
	sta <up_size
	lda a:SCENE_LINES,x
	sta <up_src
	lda a:SCENE_LINES + 2,x
	and #$00FF
	sta <up_bank
	lda #LINES_AT
	sta <up_dest
	lda #UP_WRAM
	jsl fupload
	ldx scene
@light:	; on layer 2, where the room has no picture of its own
	ldy a:SCENE_JOBS,x
	lda a:$0000,y
	beq @done
	sta <work
	iny
	iny
@job:
	ldx #0
@field:
	lda a:$0000,y
	sta <up_src,x
	iny
	iny
	inx
	inx
	cpx #JOB_BYTES
	bne @field
	lda <up_bank + 1
	and #$00FF
	phy
	jsl fupload
	ply
	dec <work
	bne @job
@done:	; The room's registers and the place of layer 2's map go out with the room itself, in the original's look: a script may open a film
	; (<XX1 in 91) before colour_frame has had a turn, and a boss of the room before may have left his own map there.
	ldx <pkt_base
	lda #FX_ROOM
	sta f:BWRAM + PKT_FX + FX_STATE,x
	lda #0
	jsr show_look
	lda f:BWRAM + PKT_FX + FX_BGMODE,x	; with these registers the layers get other numbers, or their usual ones again: bit 15 (sa1.s, packet_end)
	and #$00FF
	bne @usual
	lda #$8000
	tsb level_layer
	bra @leaves
@usual:	lda #$8000
	trb level_layer
@leaves:	plb
	rtl

; ---------------------------------------------------------------- every frame

; colour_frame: everything the effects need in this packet. Call it after camera_show, back_frame and colour_world, once per frame, and before
; anything else that changes the packet's layers or adds HDMA channels. It queues no uploads (but dots_turn, in the frame in which Glow is turned): all
; goes into the packet's own block, for which the platform keeps the time (COLOUR_COST).
; In: cam_x, cam_y; in a dark room light_x, light_y. Changes everything.
colour_frame:
	phb
	TABLE_BANK
	ldx <pkt_base
	lda star_state
	ora flash_left
	ora colour_rest
	bne @special
	lda colour_on
	cmp on_shown
	bne @new
	lda sh_frames			; a frame without effects has put other values into the registers
	cmp next_frame
	bne @again
	lda #1
	sta f:BWRAM + PKT_FX + FX_STATE,x
	dec
	sta f:BWRAM + PKT_FX + FX_PALETTE,x
	ldy look
	jsr body
	plb
	rtl
@again:
	lda colour_on
@new:
	sta on_shown
	jsr room_look
	jsr body
	plb
	rtl
@covered:
	jsr show_covered
	jsr body
@once:	; these registers are for this frame only
	lda sh_frames
	sta next_frame
	plb
	rtl

@menu:	; the game waits: flash and star stand still, unseen, and so do clouds and fires
	ldy <step50
	phy
	stz <step50
	and #REST_MENU
	beq @room_behind
	jsr show_covered
	bra @drawn
@room_behind:
	lda colour_on
	jsr room_look
	sep #$20			; the menu has sprites: the water must not take them behind the level
	.a8
	lda f:BWRAM + PKT_FX + FX_TMW,x
	and #<~OBJ
	sta f:BWRAM + PKT_FX + FX_TMW,x
	rep #$20
	.a16
	lda level_layer			; so the interface needs no table for that
	and #$7FFF
	beq @none_cut
	lda #PICTURE << 8		; but a boss under the room goes on cutting its decoration (src/bosses/body.s, layer_tables)
@none_cut:	sta colour_screens
@drawn:
	jsr body
	pla
	sta <step50
	bra @once

@special:	; a flash, the star, a covered screen or a menu
	lda #0
	sta f:colour_white
	lda colour_rest
	bit #REST_MENU | REST_ROOM
	bne @menu
	lda star_state
	ora flash_left
	beq @covered
	lda star_state
	beq :+
	jsr star_step
:
	; Switches that need what the flash or the star needs rest meanwhile
	ldy scene
	lda colour_on
	ldx star_state
	beq :+
	and a:SCENE_CALM,y
:
	ldx flash_left
	beq :+
	ldx colour_soft
	beq :+
	and a:SCENE_CALM_SOFT,y
:
	ldx <pkt_base
	ldy colour_rest
	beq @seen
	jsr show_covered
	bra @look_is_set
@seen:
	jsr room_look
@look_is_set:
	jsr body
	lda star_state
	beq :+
	jsr star_frame
:
	lda flash_left
	beq :+
	jsr flash_frame
:
	jmp @once

; room_look: show_look, where the room is seen: the blocks above the lava follow the switch Glow (dots_turn), and the colours of lit blocks want more
; time of the vertical blank. In: A = as colour_on, X = packet. Out: Y = the look. Keeps X. Changes A, up_left.
room_look:
	pha
	lda dots_at
	beq :+
	phx
	jsr dots_turn
	plx
:
	pla
	jsr show_look
	lda a:LOOK_COLOURS,y
	cmp #LIT_PALETTES << 8
	bcc :+
	jsr lit_cost
:
	rts

; show_look: the look for the switches in A: its registers, and the colours of layer 2. In: A = as colour_on, X = packet.
; Out: Y = the look. Keeps X. Changes A.
show_look:
	ldy boss_screen
	beq :+
	ldy scene
	and a:SCENE_BOSS,y
:
	and #COLOUR_ALL			; other bits mean nothing
	asl
	adc scene			; (carry is clear)
	tay
	lda a:SCENE_LOOKS,y
	sta look
	tay
	lda a:LOOK_PALETTE,y
	sta f:BWRAM + PKT_FX + FX_PALETTE,x
	lda a:LOOK_COLOURS,y
	sta f:BWRAM + PKT_FX + FX_PALETTE + 2,x
	lda f:BWRAM + PKT_FX + FX_STATE,x	; packet_begin has cleared it, colour_room may have been there
	and #FX_ROOM
	ora #$0081
	sta f:BWRAM + PKT_FX + FX_STATE,x
	.repeat 7, n
	lda a:LOOK_REGISTERS + n * 2,y
	sta f:BWRAM + PKT_FX + FX_BGMODE + n * 2,x
	.if LOOK_REGISTERS + n * 2 = LOOK_REGISTERS + FX_TS - FX_BGMODE
	sta colour_screens
	.endif
	.endrepeat
	sta colour_zero			; the last one is FX_ZERO
	lda colour_black			; the opening: on black. A screen that a fade covers is dark blue all the same (show_covered)
	beq :+
	lda #0
	sta f:BWRAM + PKT_FX + FX_ZERO,x
:
	lda boss_screen
	beq :+
	jsr screen_2
:
	lda a:LOOK_LAYERS,y
	and #$00FF
	sta colour_layers
	lda a:LOOK_LAYERS + 1,y
	and #$00FF
	sta channels_now
	lda #NO_LAMPS			; a fire: its colours come in the same frame
	sta lamps_shown
	rts

; screen_2: BG2SC of this packet, and BG1SC when A's high byte is not 0. In: A = the registers' values, X = packet. Keeps X, Y. Changes A.
screen_2:
	sep #$20
	.a8
	sta f:BWRAM + PKT_FX + FX_BG2SC,x
	xba
	beq :+
	sta f:BWRAM + PKT_FX + FX_BG1SC,x
:
	rep #$20
	.a16
	rts

; colour_screen: from this packet on layer 2 shows a boss's map: A = its BG2SC; 0 = the room's own picture again. The backgrounds call it (back_boss)
; when the bosses draw, behind colour_frame; and once in Fall, with BG1SC in the high byte, before it. Changes A, X, Y.
colour_screen:
	sta boss_screen
	phb
	TABLE_BANK
	ldx <pkt_base
	lda sh_frames			; the next frame sets all registers again: other switches may rest now
	dec
	sta next_frame
	lda f:BWRAM + PKT_FX + FX_STATE,x
	and #$00FF
	beq @done			; a packet without effects shows no room
	ora #$0080			; ... and the registers of this one: those of the look in use, but in a frame of a flash, which has its own already
	cmp f:BWRAM + PKT_FX + FX_STATE,x
	beq :+
	sta f:BWRAM + PKT_FX + FX_STATE,x
	ldy look
	.repeat 7, n
	lda a:LOOK_REGISTERS + n * 2,y
	sta f:BWRAM + PKT_FX + FX_BGMODE + n * 2,x
	.endrepeat
:
	lda boss_screen
	bne :+
	ldy look
	lda a:LOOK_REGISTERS + FX_BG2SC - FX_BGMODE,y
:
	jsr screen_2
@done:
	plb
	rtl

; show_covered: the original's look without the room: nothing but the text layer and sprites. In: X = packet. Out: Y = the look.
; Keeps X. Changes A.
show_covered:
	lda #0
	jsr show_look
	lda #LAYERS_FADED
	sta colour_layers
	stz colour_screens
	stz channels_now
	lda #0				; layer 2 is not seen
	sta f:BWRAM + PKT_FX + FX_PALETTE,x
	lda #DARK_BLUE
	sta colour_zero
	sta f:BWRAM + PKT_FX + FX_ZERO,x
	FX2 FX_COLDATA, RED, GREEN	; the same colour, for a flash
	FX2 FX_COLDATA + 2, BLUE | DARK_BLUE >> 10, <DARK_BLUE	; (and FX_ZERO's low byte once more)
	rts

; colour_cover: this packet shows nothing but dark blue, whatever it holds: no layer, no sprite, no table, colour 0. The next frame sets the registers
; again. The last thing in a frame, behind the interface's part. Any stage must have been there before (colour_room). Changes A, X, Y.
.export colour_cover : far
colour_cover:
	phb
	TABLE_BANK
	ldx <pkt_base
	jsr show_covered
	lda #0
	sta colour_layers
	sta f:BWRAM + PKT_LAYERS,x
	sta f:BWRAM + PKT_HDMA,x
	lda sh_frames
	sta next_frame
	plb
	rtl

; body: what every frame needs: layers, channels, layer 2's place, gradient, window or fire. In: X = packet, Y = look.
; Changes everything.
body:
	lda sh_frames
	inc
	sta next_frame
	lda colour_layers
	sta f:BWRAM + PKT_LAYERS,x
	lda channels_now
	ora f:BWRAM + PKT_HDMA,x
	sta f:BWRAM + PKT_HDMA,x
	ldx a:LOOK_MOVE,y
	beq :+
	jsr (moves,x)
:
	ldx a:LOOK_WORK,y		; (Y is still the look: no routine of moves changes it)
	beq :+
	jmp (works,x)
:
	rts

	.align 2
moves:	.addr 0, move_full, move_dark
works:	; for each effect: with TIE_NONE and TIE_SCREEN, TIE_HALF, TIE_FULL, TIE_PLAIN, TIE_SKY, TIE_SURFACE
	.addr 0, tie_half, tie_full, tie_plain, tie_sky, 0
	.addr water_window, half_water, full_water, plain_water, 0, 0
	.addr surface_window, 0, 0, 0, 0, surface_surface
	.addr light_frame, 0, 0, 0, 0, 0
	.addr lit_frame, half_lit, full_lit, 0, 0, 0
	.addr lit_water, half_lit_water, full_lit_water, 0, 0, 0
	.addr 0, 0, 0, 0, plain_sky, 0
	.assert * - works = 7 * TIES, error, "the table of ties and effects"

; Gradient and effect: a routine for each pair of them that a room has. In: Y = the look. Change A, X, Y. (No routine of ties changes Y.)
half_water:
	jsr tie_half
	jmp water_window
full_water:
	jsr tie_full
	jmp water_window
plain_water:
	jsr tie_plain
	jmp water_window
surface_surface:
	jsr tie_surface
	jmp surface_window
plain_sky:
	jsr tie_sky
	ldx <pkt_base
	lda f:BWRAM + SKY_ROWS_AT,x	; (the backgrounds write it anew in every frame)
	clc
	adc #SKY_MAP_HALF
	sta f:BWRAM + SKY_ROWS_AT,x
	rts
half_lit:
	jsr tie_half
	jmp lit_frame
full_lit:
	jsr tie_full
	jmp lit_frame
half_lit_water:
	jsr tie_half
	bra lit_water
full_lit_water:
	jsr tie_full
lit_water:
	jsr lit_frame
	tya
	clc
	adc #LOOK_LIT_WATER - LOOK_WATER
	tay
	jmp water_window

; ---------------------------------------------------------------- layer 2's place, where it is ours. Changes A, X, never Y (body).

; move_full: with the level, for a layer of light. In: cam_x, cam_y.
move_full:
	lda cam_x
	sta bg2_x
	lda cam_y
	sta bg2_y
	rts

; move_dark: the light map's middle at light_x, light_y, the place on the screen that world.s has set.
move_dark:
	lda light_x
	ldx #SCREEN_W + LIGHT_FAR
	jsr @near
	sta bg2_x
	lda light_y
	ldx #SCREEN_H + LIGHT_FAR
	jsr @near
	sta bg2_y
	rts
@near:	; scroll that puts the light's middle at A; X = the furthest place that makes sense
	cmp #0
	bmi @before
	stx <work
	cmp <work
	bcc @scroll
	txa
	bra @scroll
@before:
	cmp #.loword(-LIGHT_FAR)
	bcs @scroll
	lda #.loword(-LIGHT_FAR)
@scroll:
	eor #$FFFF
	sec
	adc #LIGHT_MIDDLE
	rts

; ---------------------------------------------------------------- gradient: which lines are in view. Changes A, X, never Y (body).

; Each of these works out the line of the room's table that the top of the screen shows, by what the gradient hangs on (TIE_... of colour.inc), and
; goes on in lines_from.
tie_half:
	lda cam_y
	lsr
	bra lines_from

tie_plain:	; the two colours lie in a chequered pattern that goes with the lines
	lda cam_y
	lsr
	sta bg2_y
	bra lines_from

tie_full:
	lda cam_y
	bra lines_from

tie_sky:	; its shades, and the glow around its moon, belong to its rows
	ldx <pkt_base
	lda f:BWRAM + SKY_ROWS_AT,x	; so many are above the screen, less one
	inc
	bra lines_from

tie_surface:	; 224 lines of air end at the surface
	lda #SCREEN_H
	clc
	adc cam_y
	sec
	sbc surface_y
	bpl :+
	lda #0
:
	cmp #SCREEN_H
	bcc lines_from
	lda #SCREEN_H
	; fall through

; lines_from: point HDMA at the table from line A on, in every second packet SCENE_SHIFT bytes later (FX_LINES). The main CPU finds
; line 0 itself, behind the colours that are set up first.
lines_from:
	ldx <pkt_base
	asl
	asl
	adc f:BWRAM + PKT_FX + FX_LINES,x	; (carry is clear: no table has 16,384 lines)
	sta f:BWRAM + PKT_FX + FX_PRIME_AT,x
	adc half_lines			; (and none crosses the end of the bank)
	sta f:BWRAM + PKT_FX + FX_SECOND,x
	rts

; ---------------------------------------------------------------- the shine above the lava

; dots_words: the entries in the map of the blocks above the lava, with their light or empty: what is drawn from now on has them. In: A = COLOUR_GLOW
; or 0, DB = the tables' bank. Changes A, X, Y.
dots_words:
	sta dots_shown
	lda dots_at
	tay
	lda a:$0000,y
	sta <work
@one:
	ldx a:$0002,y
	lda dots_shown
	beq :+
	lda a:$0004,y
:
	sta f:BLOCK_PICTURES,x
	iny
	iny
	iny
	iny
	dec <work
	bne @one
	rts

; dots_turn: Glow has been turned on or off: the whole map goes out again, in this packet or, when that is full, in one of the next. In: DB = the
; tables' bank. Changes A, X, Y.
dots_turn:
	lda colour_on
	and #COLOUR_GLOW
	cmp dots_shown
	beq @same
	jsr dots_words
	phb
	pea 0
	plb
	plb
	stz map_valid
	ldx cam_x
	ldy cam_y
	jsl fcamera_show
	plb
@same:
	rts

; ---------------------------------------------------------------- the light of a fire

; lit_frame: the same light on lit copies of the level's blocks. Their colours go out only while one of them is on the screen: when they come into view,
; as if the fire had gone on. In: Y = look. Changes A, X.
lit_frame:
	lda cam_x
	sec
	sbc a:LOOK_NEAR,y
	cmp a:LOOK_NEAR + 2,y
	bcs @far
	ldx <pkt_base
	lda f:BWRAM + PKT_FX + FX_PALETTE,x
	bne light_frame			; room_look has counted them already
	jsr light_frame
	ldx <pkt_base
	lda f:BWRAM + PKT_FX + FX_PALETTE,x
	bne lit_cost
	rts
@far:
	lda #NO_LAMPS
	sta lamps_shown
	rts
; lit_cost: the vertical blank has to send all palettes of a room with lit blocks: so much less is left for others in this packet (up_left). Changes A.
lit_cost:
	lda <up_left
	sec
	sbc #LIT_COST
	bcs :+
	lda #0
:
	sta <up_left
	rts

; light_frame: the light layer's next palette: a new one every LIGHT_EVERY ticks, or when the fire goes on or out.
; In: Y = look. Changes A, X.
light_frame:
	lda lamps_on
	cmp lamps_shown
	bne @lamps
	lda <step50
	beq @done
	dec light_left
	bne @done
@next:
	lda a:LOOK_LIGHT + 2,y		; behind the bank: bytes of a palette
	xba
	and #$00FF
	clc
	adc light_step
	cmp a:LOOK_ROUND,y
	bcc :+
	lda #0
:
	sta light_step
@send:
	lda #LIGHT_EVERY
	sta light_left
@colours:
	ldx <pkt_base
	lda light_step
	clc
	adc light_first
	sta f:BWRAM + PKT_FX + FX_PALETTE,x
	lda a:LOOK_LIGHT + 2,y
	sta f:BWRAM + PKT_FX + FX_PALETTE + 2,x
@done:
	rts
@lamps:	; the fire has gone on or out, the light has come or gone by a step, or this is a new look
	sta lamps_shown
	eor #1
	tax
	lda a:LOOK_LIGHT,y
	clc
:
	dex
	bmi :+
	adc a:LOOK_ROUND,y
	bra :-
:
	sta light_first
	lda light_left
	beq @send
	lda <step50			; the clock goes on, in this frame, too: a menu that was open costs it no tick
	beq @colours
	dec light_left
	bne @colours
	bra @next

; ---------------------------------------------------------------- window tables

; A table lies in BW-RAM and HDMA reads it there, 76 bytes in a picture. As long as nothing moves, the same table serves
; again. A new one goes to the other place, because the old one is still on the screen.

; WINDOW_SAME: is the table in use still right for work, work+2? Then it is used again, and the routine ends.
; Changes A, X.
.macro WINDOW_SAME
	.local new
	lda <work
	cmp window_key
	bne new
	lda <work + 2
	cmp window_key + 2
	bne new
	jmp window_on
new:
.endmacro

; window_begin: a new table for work, work+2. Out: row_out, row_start. Changes A.
window_begin:
	lda <work
	sta window_key
	lda <work + 2
	sta window_key + 2
	lda window_at
	eor #WINDOW_A ^ WINDOW_B
	sta <row_out
	sta <row_start
	rts

; window_end: close a new table and use it. Changes A, X.
window_end:
	ldx <row_out
	lda #0
	sta f:BWRAM,x			; (one byte more than needed: the next table's first, or a band's, comes later)
	lda <row_start
	sta window_at
	; fall through

; window_on: use the table in window_at. Changes A, X.
window_on:
	ldx <pkt_base
	lda window_at
	sta f:BWRAM + PKT_FX + FX_WINDOW,x
	rts

; window_lines: A lines (1-224) with the spans in span; one row holds 127 at most. Changes A, X.
window_lines:
	cmp #128
	bcc window_row
	pha
	lda #127
	jsr window_row
	pla
	sec
	sbc #127
; window_row: the same for A lines, 1-127: one row of the table. Changes A, X.
window_row:
	ldx <row_out
	sta f:BWRAM,x			; each word overlaps the one before
	lda <span
	sta f:BWRAM + 1,x
	lda <span + 2
	sta f:BWRAM + 2,x
	lda <span + 4
	sta f:BWRAM + 3,x
	lda <span + 6
	sta f:BWRAM + 4,x
	txa
	clc
	adc #5
	sta <row_out
	rts

; no_spans: empty both spans (left edge right of the right one). Changes A.
no_spans:
	lda #1
	sta <span
	sta <span + 4
	stz <span + 2
	stz <span + 6
	rts

; surface_window: nothing above the water level, the whole width below it. Changes A, X, Y.
surface_window:
	lda surface_y
	sec
	sbc cam_y
	bpl :+
	lda #0				; the surface is above the screen
:
	cmp #SCREEN_H
	bcc :+
	lda #SCREEN_H
:
	sta <work			; lines above the water
	stz <work + 2
	WINDOW_SAME
	jsr window_begin
	jsr no_spans
	lda <work
	beq :+
	jsr window_lines
:
	stz <span
	lda #255
	sta <span + 2
	lda #SCREEN_H
	sec
	sbc <work
	beq :+
	jsr window_lines
:
	jmp window_end

; water_window: the converter has cut the room into runs of map rows with the same water (tools/colour/convert.py, water_table): the end of
; the run, the next one, and its spans in room pixels, ordered, then $FFFF. A run is 112 lines long at most, so it is one entry
; of the table. No view holds more than two spans of a row (water_table makes sure). In: Y = look. Changes A, X, Y.
RUN_END		= 0
RUN_NEXT	= 2
RUN_SPANS	= 4
NO_SPAN		= $0001			; left edge 1, right edge 0: nothing is inside

; EDGES: the span at Y + n * 4 -> A = left edge, right edge << 8. Goes to outside when it lies right of the screen or is none, to
; passed when it lies left of it.
.macro EDGES n, outside, passed
	.local right, cut_left, store
	lda a:RUN_SPANS + n * 4,y
	bmi outside
	sec
	sbc <work
	bmi cut_left
	cmp #256
	bcs outside
	sta <span
	lda a:RUN_SPANS + n * 4 + 2,y
	sec
	sbc <work
right:
	cmp #256
	bcc store
	lda #255
	bra store
cut_left:
	stz <span
	lda a:RUN_SPANS + n * 4 + 2,y
	sec
	sbc <work
	bpl right
	bra passed
store:
	xba
	ora <span
.endmacro

; The table begins with the run that holds the first row in view and goes from run to run until the bottom of the screen
water_window:
	lda cam_x
	sta <work
	lda cam_y
	sta <work + 2
	WINDOW_SAME
	jsr window_begin
	lda cam_y
	sta <row_top
	clc
	adc #SCREEN_H
	sta <row_bottom
	lda cam_y
	lsr
	lsr
	lsr
	and #$FFFE
	clc
	adc a:LOOK_WATER,y
	tay
	lda a:$0000,y			; the run of the first row in view
	tay
	ldx <row_out
water_run:
	lda a:RUN_NEXT,y
	sta <row_next
	lda a:RUN_END,y
	cmp <row_bottom
	bcc :+
	lda <row_bottom
:
	sta <row_end
	sec
	sbc <row_top
	sta f:BWRAM,x			; lines; each word overlaps the one before
water_first:
	EDGES 0, water_none, water_passed
	sta f:BWRAM + 1,x
	EDGES 1, water_one, water_one		; (a second one is never left of the screen when the first is not)
	bra water_write
water_passed:
	iny
	iny
	iny
	iny
	bra water_first
water_none:
	lda #NO_SPAN
	sta f:BWRAM + 1,x
water_one:
	lda #NO_SPAN
water_write:
	sta f:BWRAM + 3,x
	txa
	clc
	adc #5
	tax
	ldy <row_next
	lda <row_end
	sta <row_top
	cmp <row_bottom
	bcs :+
	jmp water_run
:
	stx <row_out
	jmp window_end

; ---------------------------------------------------------------- flash

FLASH_STEPS	= 18			; white, white, off, off, five times (screeneffect.cpp); the last pair is off
FLASH_OVER	= $8000			; the white that is shown is its last one
; The soft version: one brightening that fades. Another one can begin when it and a rest are over: two in a second at most,
; whatever a script asks for
SOFT_STEPS	= 25
SOFT_REST	= 5

; flash_start: the white flash of the script command FLA and of some bosses. Changes A, X.
screen_flash:				; ... under its name in the game (src/names.inc)
flash_start:
	lda #FLASH_STEPS
	ldx colour_soft
	beq :+
	lda flash_left
	ora star_state			; the option was changed while the white star runs: a soft flash would show the room in the middle of it
	bne @runs
	lda #SOFT_STEPS
:
	sta flash_left
@runs:
	rtl

; flash_frame: one frame of it. Changes A, X, Y.
flash_frame:
	ldx <pkt_base
	lda flash_left
	bpl :+
	stz flash_left
	rts
:
	dec
	ldy colour_soft
	bne @soft
	bit #2				; 18, 17 white, 16, 15 off, ...
	bne @next
	; Nothing of the room, and white added to colour 0. The original draws the interface behind the flash, in front of the white: its layer and its sprites
	; stay (0x40EE20), and the room's sprites are forgotten: src/main/frame.s
	lda f:BWRAM + PKT_HDMA,x
	and #$FF ^ (CH_BANDS | CH_LINES | CH_WINDOW)
	sta f:BWRAM + PKT_HDMA,x
	lda #TEXT | OBJ
	sta f:BWRAM + PKT_LAYERS,x
	sta f:colour_white
	lda #0
	sta colour_screens
	sta f:BWRAM + PKT_FX + FX_TS,x
	FX2 FX_TSW, 0, 0		; and CGWSEL
	FX2 FX_CGADSUB, BACKDROP, RED | 31
	FX2 FX_COLDATA + 1, GREEN | 31, BLUE | 31
@next:
	lda game_flags
	lsr				; the world stands still: so does the flash
	bcc :+
	lda flash_left
	sec
	sbc <step50
	sta flash_left
	bne :+
	lda f:colour_white
	beq :+
	lda #FLASH_OVER			; its last picture is white, too: whoever asks whether a flash runs has to hear that it does
	sta flash_left
:
	rts
@soft:	; the whole picture moves to the sub screen and a grey colour 0 is added to it, text included
	sec
	sbc #SOFT_REST - 1
	beq @next
	bmi @next
	lsr				; (SOFT_STEPS - SOFT_REST) / 2 = SOFT_START
	beq @next
	sta <work
	xba				; the grey as a colour word
	lsr
	lsr
	lsr
	ora <work
	asl
	asl
	asl
	asl
	asl
	ora <work
	sta f:BWRAM + PKT_FX + FX_ZERO,x
	lda #DARK_BLUE			; the grey goes over the whole picture: a fade beside a text box leaves it alone (src/ui/box_cuts.s)
	sta colour_zero
	lda f:BWRAM + PKT_LAYERS,x
	and #$00FF			; and TMW = 0,
	ldy level_layer
	beq :+
	bmi :+
	ora #PICTURE << 8		; but where a boss is under the room, so that he goes on cutting its decoration. On the sub screen TSW says so, the look's
:	sta f:BWRAM + PKT_FX + FX_TS,x
	sta colour_screens
	lda #0
	sta f:BWRAM + PKT_LAYERS,x
	FX2 FX_CGWSEL, ON_SUB, BACKDROP
	bra @next

; star_start: the white "+" of a beaten boss. In: star_x, star_y = its centre in the room, in pixels. With soft flashes it is one of
; those: the original's covers the whole screen in full white. Changes A, X.
star_start:
	lda colour_soft
	beq :+
	jmp flash_start
:
	lda #1
	sta star_state
	stz star_size
	stz star_size + 2
	stz star_speed
star_camera:	; what the next picture's star is drawn with
	lda cam_x
	sta star_cam_x
	lda cam_y
	sta star_cam_y
	rtl

; star_gone: the boss goes in this step. The original's star is white all over the screen then, so nobody sees it. The soft flash that has stood for
; the star ended 30 steps ago, and he would vanish from an unchanged picture: a second one begins in the same frame. Changes A, X.
star_gone:
	lda colour_soft
	beq :+
	jmp flash_start
:
	rtl

STAR_FULL	= 1280			; pixels at which it begins to shrink
STAR_BACK	= 240			; ... from this size on

; star_step: next step of the star, on the original's clock (screeneffect.cpp): it grows faster and faster, then shrinks, and star_state = 0 when it
; has gone. Changes A.
star_step:
	lda game_flags
	lsr
	bcc @done			; the world stands still
	lda <step50
	bne :+
	lda star_speed			; between two ticks only its very first step is taken: the original never shows a
	bne @done			; star without a size, so ours must not wait for the clock with one
:
	lda star_state
	cmp #2
	beq @shrink
	inc star_speed			; whole pixels: there is no fraction while it grows
	lda star_size + 2
	clc
	adc star_speed
	sta star_size + 2
	cmp #STAR_FULL + 1
	bcc @done
	lda #2
	sta star_state
	lda #STAR_BACK
	sta star_size + 2
	stz star_size
@done:
	rts
@shrink:	; size - size / 8, ends below 255/512 pixels
	lda star_size
	sta <work
	lda star_size + 2
	sta <work + 2
	.repeat 3
	lsr <work + 2
	ror <work
	.endrepeat
	lda <work
	and #$FF80			; 1/512 steps
	sta <work
	lda star_size
	sec
	sbc <work
	sta star_size
	lda star_size + 2
	sbc <work + 2
	sta star_size + 2
	bne @done
	lda star_size
	cmp #255 << 7
	bcs @done
	stz star_state
	rts

; star_frame: the star's window table and registers: a bar across the screen and, while the star grows, an upright one. In them the room is cut away,
; and white is added to colour 0. Changes A, X, Y.
star_frame:
	lda #NO_KEY			; it changes all the time
	sta <work
	jsr window_begin
	; Lines above the bar, in it, below it. The original fills from centre - size to centre + size, the last one left out
	lda star_y
	sec
	sbc star_cam_y
	sec
	sbc star_size + 2
	ldy star_size
	beq :+
	dec a				; there is a fraction: one line more above
:
	ora #0
	bpl :+
	lda #0
:
	cmp #SCREEN_H
	bcc :+
	lda #SCREEN_H
:
	sta <work			; first line of the bar
	lda star_y
	sec
	sbc star_cam_y
	clc
	adc star_size + 2
	bpl :+
	lda #0
:
	cmp #SCREEN_H
	bcc :+
	lda #SCREEN_H
:
	sta <work + 2			; first line below it
	jsr @upright
	lda <work
	beq :+
	jsr window_lines
:
	lda <work + 2
	sec
	sbc <work
	beq :+
	pha
	stz <span
	lda #255
	sta <span + 2
	pla
	jsr window_lines
:
	jsr @upright
	lda #SCREEN_H
	sec
	sbc <work + 2
	beq :+
	jsr window_lines
:
	lda level_layer
	beq :+
	bmi :+
	jsr no_spans			; a boss is under the room, and his windows are not in every picture: none is left behind for them
	lda #1
	jsr window_lines
:
	jsr window_end			; (leaves X = packet)
	lda f:BWRAM + PKT_HDMA,x
	ora #CH_WINDOW
	sta f:BWRAM + PKT_HDMA,x
	; The display, a text and the counter stand in front of the star. Their sprites do, too, when it is white all over: the room's are forgotten then
	; (src/main/frame.s). Before that all sprites are cut. The Core's water is on the layer of the text and must not lie on the white
	lda <work
	bne @part			; lines above the bar
	lda <work + 2
	cmp #SCREEN_H
	bcs @whole
@part:
	lda f:water_here
	bne :+
	lda #(LEVEL | PICTURE | OBJ) << 8
	bra @cut
:	lda #(LEVEL | PICTURE | TEXT | OBJ) << 8
	bra @cut
@whole:
	lda #1
	sta f:colour_white
	lda #(LEVEL | PICTURE) << 8
@cut:
	sta f:BWRAM + PKT_FX + FX_TS,x
	sta colour_screens
	FX2 FX_TSW, 0, IN_WINDOW	; and CGWSEL
	FX2 FX_CGADSUB, BACKDROP, RED | 31
	FX2 FX_COLDATA + 1, GREEN | 31, BLUE | 31
	jsl star_camera
	rts
@upright:	; span = the upright bar; it is there only while the star grows. Changes A
	jsr no_spans
	lda star_state
	cmp #1
	bne @none
	lda star_x
	sec
	sbc star_cam_x
	sec
	sbc star_size + 2
	bpl :+
	lda #0
:
	cmp #256
	bcs @none
	sta <span
	lda star_x
	sec
	sbc star_cam_x
	clc
	adc star_size + 2
	dec a				; a window's last point belongs to it
	bmi @outside
	cmp #256
	bcc :+
	lda #255
:
	sta <span + 2
	rts
@outside:
	jmp no_spans
@none:
	rts
