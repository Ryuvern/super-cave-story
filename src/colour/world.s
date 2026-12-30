; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What the game says to the colour effects in each frame: whether the fire of the room burns or the teleporter works, where Quote's light is, where the
; water stands. SA-1, A16, X16, D = $3000, DB = 0; ends in RTL.
.include "platform.inc"
.include "colour.inc"
.include "record.inc"
.include "time.inc"
RECORDS		= OBJECTS
.import scene : abs
.import draw_x : abs, draw_y : abs	; room pixel of Quote's picture, 16 x 16
.import water_y : abs
.import back_water : abs		; the backgrounds': the same level for the picture of the water, on layer 3

HALF_BLOCK	= 8			; our room begins half a block left of the original's place 0
FIREPLACE	= 38			; type
FIRE_OUT	= 10			; state of a fireplace that a script has put out: 10, then 11
TELEPORTER	= 22
FIELD_ON	= 1			; its state while somebody is on the way
POWER_WAVE	= 102

.segment "GAMECODE"
.a16
.i16

; colour_world: once per frame, after camera_show and before back_frame and colour_frame. In most rooms 40 cycles. Changes A, X, Y.
colour_world:
	lda scene
	clc
	adc #SCENE_WORLD
	sta <world_at
	lda #COLOUR_BANK
	sta <world_at + 2
	lda [<world_at]
	bne :+
	rtl
:	tax
	jmp (worlds - 2,x)
.segment "COLOURDP"
world_at:	.res 4
wanted:		.res 2
.segment "GAMECODE"
	.align 2
; One routine for each WORLD_... of colour.inc; the room's scene names it. They change A, X
worlds:	.addr world_dark, world_water, world_fire, world_field, world_wave
.assert WORLD_DARK = 2 && WORLD_WATER = 4 && WORLD_FIRE = 6 && WORLD_FIELD = 8 && WORLD_WAVE = 10, error

; Quote's light: light_x, light_y = the middle of his picture on the screen
world_dark:
	lda draw_x
	clc
	adc #HALF_BLOCK
	sec
	sbc cam_x
	sta light_x
	lda draw_y
	clc
	adc #HALF_BLOCK
	sec
	sbc cam_y
	sta light_y
	rtl

; The level of the water, in pixels of the room: surface_y for the tint, back_water for the picture on layer 3
world_water:
	lda water_y + 1			; 1/512 pixel: bits 9 and up
	.repeat UNIT_SHIFT - 8
	cmp #$8000			; it rises above the room, too
	ror
	.endrepeat
	clc
	adc #HALF_BLOCK
	sta surface_y
	sta back_water
	rtl

; lamps_on = 1 while the room has a fireplace that burns
world_fire:
	lda #FIREPLACE
	jsr lamp_there
	lda #0
	bcc :+
	lda f:RECORDS + r_state,x
	cmp #FIRE_OUT
	lda #1
	bcc :+
	dec
:
	sta lamps_on
	rtl

; A light that comes and goes, by one of FADE steps every FADE_PICTURES pictures: it rises while somebody is on the way through the teleporter, or
; while the wave of the Power Room is there, and sinks else. lamps_on = its step
world_field:
	lda #TELEPORTER
	jsr lamp_there
	bcc sinks
	lda f:RECORDS + r_state,x
	cmp #FIELD_ON
	bne sinks
	bra rises
world_wave:
	lda #POWER_WAVE
	jsr lamp_there
	bcc sinks
rises:
	lda light_rises
	cmp #FADE * FADE_PICTURES
	bcs risen
	inc
	bra risen
sinks:
	lda light_rises
	beq risen
	dec
risen:
	sta light_rises
	tax
	lda f:levels,x
	and #$00FF
	sta lamps_on
	rtl

; lamp_there: the record of the thing that shines: it is looked for once, and again when it is gone. Nobody makes a fireplace or a teleporter later,
; and they keep their records as long as the room is there; a script makes the wave. In: A = its type. Out: carry set = X is its record. Changes A, X.
lamp_there:
	sta <wanted
	ldx lamp_at
	beq @look
	lda f:RECORDS + r_type,x
	cmp <wanted
	beq @there
@look:
	ldx #0
@next:
	lda f:RECORDS + r_next,x
	sta lamp_at
	beq @none
	tax
	lda f:RECORDS + r_type,x
	cmp <wanted
	bne @next
@there:
	sec
	rts
@none:
	clc
	rts

.segment "RODATA"
levels:					; for each value of light_rises
	.repeat FADE * FADE_PICTURES + 1, at
	.byte (at + FADE_PICTURES - 1) / FADE_PICTURES
	.endrepeat
