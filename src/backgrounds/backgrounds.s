; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; The picture behind the room: layer 2's place in every frame, the clouds, and the Core's water on the text layer.
.include "platform.inc"
.include "snes.inc"
.include "fx.inc"
.include "backgrounds.inc"
.import back_rise_from : abs, back_rise_end : abs, back_fly_first : abs, back_fly_again : abs, back_fly_end : abs	; back_data.s
.import back_rise_rows : far, back_rise_list : far

; The five parts of a sky: rows of the picture where each begins (original: 0x402605)
ROW_1		= 88
ROW_2		= 123
ROW_3		= 146
ROW_4		= 176
SKY_HEIGHT	= 240
SKY_REST	= (SKY_HEIGHT - SCREEN_H) / 2	; rows above the screen when the sky does not sink
SKY_LOW		= SKY_HEIGHT - SCREEN_H		; ... with the camera at the bottom of the room
ROOM_EDGE	= 8				; the camera's highest place: rows of the room that never show (EDGE in src/player/view.s)
CROP_X		= 32
SECOND_HALF	= 256			; the map's lower half has the picture 256 pixels further on

.segment "GAMEDP"			; scratch: nothing here survives a call
b_line:		.res 2
b_left:		.res 2
b_deep:		.res 2
b_place:	.res 2
b_count:	.res 2
b_table:	.res 3

.segment "GAMEIRAM"
back_at:	.res 2			; the room's record
back_deep:	.res 2
back_water:	.res 2
; The original counts each layer of clouds by itself. But each moves twice as far as the one behind it, so the fastest one's way
; is enough: half of it, a quarter and an eighth are the others', rounded down as there
sky_px:		.res 2			; how far the nearest clouds of the sky have moved, 0-2559: 8 times the picture's width
sky_stars:				; the place of the still part, in the high byte
cloud_flies:	.res 2			; Fall, which has no such sky: 0, or the camera has gone down to where the clouds fly
cloud_px:	.res 2			; the ending's fastest clouds
cloud_part:	.res 2			; thirds of a pixel, for both
cloud_hidden:	.res 2			; Fall: so many lines at the top of the screen have no clouds on the layers (back_layers)
back_kind:	.res 2			; KIND_... * 2: the record's

; The ending's clouds, a word for each of the three sizes that are layers. They lie where a boss has his own words (BOSS_OWN in src/bosses/bosses.inc) and the largest rooms their blocks: Fall
; and e_Sky have no boss and are small, and only there are these used.
CLOUD_WORDS	= $413B80
cloud_row	= CLOUD_WORDS		; those that rise: the next row of the map that has to be written, 0-63
cloud_line	= CLOUD_WORDS + 6	; ... and its place in back_rise_list; $FFFF = no more clouds: empty rows for ever
cloud_next	= CLOUD_WORDS + 12	; those that fly in Fall: the next screen of their play, an address between back_fly_first and back_fly_end
cloud_upto	= CLOUD_WORDS + 18	; ... and how far they may go before it is there

.segment "GAMECODE"
.a16
.i16

; back_boot: power on. The clouds go on through all rooms, as in the original, which never sets them back.
back_boot:
	lda #1
	sta back_deep
	stz sky_px
	stz cloud_px
	stz cloud_part
	ldx #.loword(no_room)
	stx back_at
	lda a:BACK_KIND,x
	sta back_kind
	rtl

; back_room: a new room. Queues the picture with this packet, which has to be dark. The screen's registers go with the same one (src/colour, colour_room).
back_room:
	stx back_at
	lda a:BACK_KIND,x
	sta back_kind
	lda a:BACK_X,x
	sta bg2_x
	lda a:BACK_Y,x
	sta bg2_y
	lda #SCREEN_H * 16		; far below: no water until its object says otherwise
	sta back_water
	lda #0				; ... and no boss has layer 2
	sta f:behind_colours
	ldx back_at
	lda a:BACK_SCREEN,x		; BGMODE
	and #LARGE_TILES_2		; the room's blocks are on layer 2: the platform gives that layer the camera
	eor level_layer			; bit 15, a room of clouds, stays until the registers of the new room are in a packet: colour_room
	and #$7FFF
	eor level_layer
	sta level_layer
	stz level_shift
	stz cloud_flies
	stz cloud_hidden
	lda back_kind
	cmp #KIND_CLOUDS_UP * 2
	bcc :+
	stz cloud_px			; the last flight begins under an empty sky, and so do the clouds that fly in Fall
	stz cloud_part
	jsr clouds_begin
	ldx back_at
	bra @same
:
	cmp #KIND_SKY * 2
	beq :+
	cmp #KIND_SKY_STILL * 2
	bne @same
:
	jsr sky_tables
	ldx back_at
@same:
	ldy a:BACK_JOBS,x
	beq @none
	lda a:$0000,y
	sta <b_count
	iny
	iny
	jsr send_jobs
@none:
	rtl

send_jobs:	; b_count jobs from Y on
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
	dec <b_count
	bne @job
	rts


.macro SKY_TABLE packet
	lda #0
	sta f:BWRAM + packet + FX_SKY + 1
	sta f:BWRAM + packet + FX_SKY + SKY_BYTES - 1	; end of the table, and the free byte behind it
	lda #ROW_2 - ROW_1		; numbers of lines. Each is written as a word, whose second byte the x overwrites
	sta f:BWRAM + packet + FX_SKY + 5
	lda #ROW_3 - ROW_2
	sta f:BWRAM + packet + FX_SKY + 10
	lda #ROW_4 - ROW_3
	sta f:BWRAM + packet + FX_SKY + 15
	lda #packet + FX_SKY
	sta f:BWRAM + packet + PKT_FX + FX_BANDS
.endmacro

; sky_tables: what stays the same in both packets' tables for HDMA channel 5, so that frame_sky does not write it. A table that
; is on the screen can only be another sky's, with the same numbers.
sky_tables:
	lda a:BACK_X,x
	.assert SKY_WIDTH <= 512, error
	xba				; below 256
	sta sky_stars
	SKY_TABLE PACKET_A
	SKY_TABLE PACKET_B
	rts
.assert FX_SKY + SKY_BYTES + 1 <= PKT_FX + PKT_FX_SIZE, error, "the word behind the table"

; back_boss: a boss has layer 2 from this packet on: the room's registers go with it once more, with A as the place of layer 2's map (BG2SC).
; back_boss_gone: the picture behind the room is there again. It has gone on moving meanwhile: a boss shows himself by HDMA, which bg2_x and bg2_y
; don't touch. Only for a room whose picture he leaves whole in video memory: BOSS_ROOMS in convert.py. Changes A, X, Y.
back_boss:
	jml colour_screen
back_boss_gone:
	lda #0
	jml colour_screen

; back_water_again: the Core's water once more into video memory: tiles, map, colours, the last three of the room's uploads. For the interface, whose
; screens have the same places. Out: C = 1: this packet has no room for it, try again. Changes A, X, Y.
.import up_left
WATER_JOBS	= 3
WATER_BYTES	= 24 * 16 + WATER_ROWS * 64 + 6 + WATER_JOBS * JOB_COST		; tiles, map, colours: no more than this
back_water_again:
	lda #WATER_BYTES
	cmp <up_left
	bcs @full			; (one byte more than needed)
	ldx back_at
	ldy a:BACK_JOBS,x
	lda a:$0000,y
	sec
	sbc #WATER_JOBS
	asl
	asl
	asl
	sty <b_left
	adc <b_left			; (carry is clear)
	inc
	inc
	tay				; behind the count, and the jobs before them
	lda #WATER_JOBS
	sta <b_count
	jsr send_jobs
	clc
@full:
	rtl
.assert JOB_BYTES = 8, error

; ---------------------------------------------------------------- one step

; back_step: pictures that move by themselves.
	.align 2
back_step:
	ldx back_kind
	jmp (steps,x)

; ADVANCE: the fastest clouds of a kind move by so many pixels for each of the original's steps. Leaves the new place in A.
.macro ADVANCE place, pixels
	THIRDS .set pixels * 3 * 50 / STEPS
	.assert THIRDS * STEPS = pixels * 3 * 50, error, "clouds need another unit"
.if THIRDS .mod 3 <> 0
	lda cloud_part
	clc
	adc #THIRDS .mod 3
	cmp #3
	bcc :+
	sbc #3
:
	sta cloud_part			; C = one pixel more
	lda place
	adc #THIRDS / 3
.else
	lda place
	clc
	adc #THIRDS / 3
.endif
.endmacro

step_sky:				; original: 4, 2, 1 and 1/2 pixels a step
	ADVANCE sky_px, 4
	cmp #SKY_WIDTH * 8
	bcc :+
	sbc #SKY_WIDTH * 8
:
	sta sky_px
step_none:
	rtl

step_clouds_left:			; 2, 1, 1/2 and 1/4
	ADVANCE cloud_px, 2
	sta cloud_px			; (the ending's patterns repeat after 512 pixels)
	rtl

; Fall: 8 to 1. Its first spawner (type 296) writes KIND_CLOUDS_UP into back_kind in every step. When the script has taken it away (<DNP0220) no cloud comes
; any more: the kind goes on to KIND_CLOUDS_ASK, and one step later to KIND_CLOUDS_END
step_clouds_up:
	lda #KIND_CLOUDS_ASK * 2
	bra :+
step_clouds_ask:
	lda #KIND_CLOUDS_END * 2
:	sta back_kind
step_clouds_end:
	ADVANCE cloud_px, 8
	sta cloud_px
	rtl

LEFT_SPEED	= 6 * 50 / STEPS			; Ironhead's room: 6 pixels a step, so 5 at 60 steps
.assert LEFT_SPEED * STEPS = 6 * 50, error, "the running picture needs parts of a pixel"
step_left:
	lda bg2_x
	clc
	adc #LEFT_SPEED
	sta bg2_x
	rtl

; ---------------------------------------------------------------- every frame

; back_frame: layer 2's place for this picture.
	.align 2
back_frame:
	ldx back_kind
	jmp (frames,x)

; Half as far as the room. Our screen is the middle of the original's, which begins 32 and 8 pixels before it, and the camera
; counts from 8 pixels further: 32 + (camera - 40) / 2 and 8 + (camera - 16) / 2.
frame_half:
	lda cam_x
	lsr
	clc
	adc #CROP_X - (CROP_X + 8) / 2
	sta bg2_x
	lda cam_y
	lsr
	sta bg2_y
	rtl

frame_full:				; as far as the room: the map is moved by the 8 pixels (convert.py)
	lda cam_x
	sta bg2_x
	lda cam_y
	sta bg2_y
	rtl

; Ironhead's room: the rock below the stream is the only row of blocks on layer 1 (tools/art/rooms.py, ROWS). In the original it is 11 objects 32 pixels wide
; (type 196) that run as fast as the picture, from the same step on.
ROCK_WIDTH	= 32
ROCK_BEGINS	= 8			; so far apart are the two in the original
frame_left:
	lda bg2_x
	clc
	adc #ROCK_BEGINS
	and #ROCK_WIDTH - 1
	sta level_shift
	rtl

frame_none:				; back_room has set both for the kinds that stand still or run by themselves
	rtl


; SKY_CLOUDS: one part of the sky in HDMA's table: its x and y. In: Y = its way * 2, X = packet, b_deep = rows above the screen - 1.
; The picture is 320 pixels wide and the map 512: from 256 on the map's lower half serves, where it lies 256 pixels further on.
; sky_wrap has the remainder of the way and says which half, in bit 15 (the picture unit takes only the lowest 10 bits).
.macro SKY_CLOUDS number
	.local lower, both
	lda [<b_table],y
	bmi lower
	sta f:BWRAM + FX_SKY + number * 5 + 1,x
	lda <b_deep
	bra both
lower:
	sta f:BWRAM + FX_SKY + number * 5 + 1,x
	lda <b_place
both:
	sta f:BWRAM + FX_SKY + number * 5 + 3,x
.endmacro
.macro HALF_WAY				; the next part's way is half as far
	tya
	lsr
	and #$FFFE
	tay
.endmacro

frame_sky:
	; How many rows of the picture are above the screen, and how far the camera moves the nearest clouds
	lda colour_on			; our own addition belongs to the switch Shaded Skies: with all switches off the sky stands as in the original (colour.inc comes with fx.inc)
	and #COLOUR_GRADIENTS
	beq @still
	lda cam_x
	lsr
	lsr
	lsr
	clc
	adc sky_px			; 1/8 of the camera's way; the parts behind it 1/16, 1/32 and 1/64
	asl
	tay
	ldx back_at
	lda a:BACK_SINK,x
	beq @rest
	sta MATH_1
	lda cam_max_y
	sec
	sbc cam_y			; how far the camera is above its lowest place
	bpl :+
	lda #0				; a quake has shaken it out of the room: neither the picture nor the lines of its gradient have one more
:	sta MATH_2
	lda #SKY_LOW - 1
	nop				; the product needs five cycles
	sec
	sbc MATH_RESULT + 2
	bra @have
@still:
	lda sky_px
	asl
	tay
@rest:	; It stands on the screen, as the original's. But at a room's top and bottom our camera goes 8 rows further than the original's, whose screen is
	; higher: there our screen shows the first or the last rows of the original's, of the ground and of the sky, so both go together
	lda #SKY_LOW
	sec
	sbc cam_max_y
	clc
	adc cam_y			; near the bottom: 16 less the rows below the screen
	bmi @upper
	cmp #SKY_REST
	bcc @upper
	cmp #SKY_LOW
	bcc @row
	lda #SKY_LOW			; (a quake can shake the camera out of the room)
	bra @row
@upper:	lda cam_y
	sec
	sbc #ROOM_EDGE			; near the top: the rows above the screen
	bpl :+
	lda #0
:	cmp #SKY_REST
	bcc @row
	lda #SKY_REST
@row:	dec
@have:	; the first line shown is line 1, so one row less
	ldx <pkt_base
	sta <b_deep
	sta f:BWRAM + FX_SKY + 3,x	; (colour.s, tie_sky, reads it there: a sky's shades go with its rows)
	clc
	adc #SCREEN_H - ROW_4 + 1	; lines of the last part
	sta f:BWRAM + FX_SKY + 20,x
	lda #ROW_1 - 1			; ... of the first one: stars and moon, which stand still
	sec
	sbc <b_deep
	ora sky_stars
	sta f:BWRAM + FX_SKY,x
	lda <b_deep
	clc
	adc #SECOND_HALF
	sta <b_place
	lda #.loword(sky_wrap)
	sta <b_table
	lda #^sky_wrap
	sta <b_table + 2
	SKY_CLOUDS 4
	HALF_WAY
	SKY_CLOUDS 3
	HALF_WAY
	SKY_CLOUDS 2
	HALF_WAY
	SKY_CLOUDS 1
	lda f:BWRAM + PKT_HDMA,x
	ora #CH_SKY
	sta f:BWRAM + PKT_HDMA,x
	rtl

; ---------------------------------------------------------------- the ending's clouds
; Fall and e_Sky show no level, and the console shows them in mode 0: the text's layer is number 1, and the layers 2, 3 and 4 have the three larger sizes of clouds, so that nothing but
; the people and the smallest clouds are sprites. The numbers here are those of clouds.py. X = 2 * the size, 0 = the largest.
; Layer 2 goes by bg2_x and bg2_y, layer 3 by the packet's third pair of places, and layer 4, for which the packet has none, by a table for HDMA channel 7: one line, and the places stay.
; In the packet, where other rooms have the tables of windows:
CLOUD_MAPS	= PKT_FX + FX_TABLES	; BG3SC, BG4SC: the registers of a packet with BGMODE 0 (colour_main.s)
CLOUD_TABLE	= CLOUD_MAPS + 2	; layer 4's places
CLOUD_LINES	= CLOUD_TABLE + 8	; channel 5's: no clouds on the lines above those that fly
CLOUD_SIZES	= 3
.assert CLOUD_LINES + 8 <= FX_SKY, error

FLY_TOP		= 288 + 8		; the highest line of the room with a cloud that flies, as the camera counts (clouds.py, FLY_Y)
FLY_ROW		= 4			; ... and its row in the maps. They have 14 rows with clouds
FLY_BYTES	= 14 * 64
FLY_ONCE	= ROOM_EDGE + FLY_ROW * 8 + 14 * 8	; with the camera so low the map's last row of clouds does not come round at the top of the screen
.assert (FLY_TOP - ROOM_EDGE - FLY_ROW * 8) .mod 256 = 0, error
RISE_FIRST	= 28			; the first row that is not in the picture when the room begins
RISE_AHEAD	= 3			; so many rows are written before they are seen
RISE_MAPS	= $0A | $12 << 8	; BG3SC, BG4SC: its maps 32 x 64
FLY_MAPS	= $21 | $35 << 8	; ... 64 x 32
FLY_SCREENS	= (VRAM_BG3_MAP >> 8 | 2) << 8 | $19	; BG1SC, which stays, and BG2SC
LEFT_MAPS	= $13 | $21 << 8

; clouds_begin: a room with them begins. Its uploads have the first two screens of the clouds that fly, and empty maps for those that rise.
clouds_begin:
	ldx #2 * (CLOUD_SIZES - 1)
:	lda #RISE_FIRST
	sta f:cloud_row,x
	lda a:back_rise_from,x
	sta f:cloud_line,x
	lda a:back_fly_first,x
	clc
	adc #4				; (the first one is there)
	sta f:cloud_next,x
	lda #256
	sta f:cloud_upto,x
	dex
	dex
	bpl :-
	ldx back_kind
	lda #RISE_MAPS
	cpx #KIND_CLOUDS_UP * 2
	beq :+
	lda #LEFT_MAPS
:	ldx <pkt_base
	sta f:BWRAM + CLOUD_MAPS,x	; for the registers of this packet
	rts

; fly_ring: the clouds of one size that fly in Fall. Their play is many screens of 256 pixels (clouds.py, FLIES), the map has two: whenever one has gone past, the next one of the play takes
; its place, 896 bytes. If this packet has no room for it the layer waits where it is: it never shows what is not there. In: A = how far they have gone. Out: b_ways: the layer's place.
; Keeps X. Changes A, Y.
b_ways		= b_line			; three words
.assert b_left = b_line + 2 .and b_deep = b_line + 4, lderror, "b_ways"
fly_ring:
	sta <b_ways,x
	sec
	sbc f:cloud_upto,x
	and a:fly_mask,x
	cmp #$0800			; it has not come so far: a large number
	bcs @there
	lda f:cloud_next,x
	tay
	lda a:$0000,y
	sta <up_src
	lda a:$0002,y
	sta <up_bank
	lda f:cloud_upto,x		; at an odd multiple of 256 the first half has gone past
	and #$0100
	eor #$0100
	asl
	asl
	adc a:fly_at,x			; (carry is clear)
	sta <up_dest
	lda #FLY_BYTES
	sta <up_size
	phx
	lda #UP_VRAM
	jsl fupload
	plx
	bcs @waits
	tya
	adc #4
	cmp a:back_fly_end,x
	bne :+
	lda a:back_fly_again,x
:	sta f:cloud_next,x
	lda f:cloud_upto,x
	clc
	adc #256
	and a:fly_mask,x
	sta f:cloud_upto,x
@there:	rts
@waits:	lda f:cloud_upto,x
	sta <b_ways,x
	rts

; rise_rows: the clouds that rise. Their maps go round, and each row is written before it comes into the picture from below, as one play of the original had it (clouds.py, RISES).
; When the script has taken their spawner away, only what has begun goes on: from the next row on where no cloud is cut all are empty.
rise_rows:
	lda cloud_px
	sta <b_place
	ldx #0
@size:
	lda <b_place
	clc
	adc cam_y
	clc
	adc #SCREEN_H - 1 - ROOM_EDGE + 8 * (RISE_AHEAD + 1)
	lsr
	lsr
	lsr
	sta <b_count			; the first row that has time
@row:
	lda <b_count
	sec
	sbc f:cloud_row,x
	and #63
	beq @next
	cmp #32				; the camera has gone up: they are there already
	bcs @next
	lda f:cloud_row,x
	.repeat 5
	asl
	.endrepeat
	adc a:rise_at,x			; (carry is clear)
	sta <up_dest
	lda f:cloud_line,x
	bmi @empty
	phx
	tax
	lda f:back_rise_list,x
	plx
	lsr				; carry: no cloud goes on from the row above
	bcc @clouds
	ldy back_kind
	cpy #KIND_CLOUDS_END * 2
	bne @clouds
	lda #.loword(-1)
	sta f:cloud_line,x
@empty:	lda #0
@clouds:
	asl
	adc #.loword(back_rise_rows)	; (carry is clear: the numbers are small)
	sta <up_src
	lda #^back_rise_rows
	sta <up_bank
	lda #64
	sta <up_size
	phx
	lda #UP_VRAM
	jsl fupload
	plx
	bcs @next			; no place in this packet: in the next one
	lda f:cloud_row,x
	inc
	and #63
	sta f:cloud_row,x
	lda f:cloud_line,x
	bmi @row
	clc
	adc #2
	cmp a:back_rise_end,x
	bne :+
	lda a:back_rise_from,x
:	sta f:cloud_line,x
	bra @row
@next:
	lsr <b_place
	inx
	inx
	cpx #2 * CLOUD_SIZES
	beq :+
	jmp @size
:	rts

; frame_clouds_up: Fall, also when no new ones come from below any more. When the camera goes down to where the clouds fly (scripts 0100 and 0120), all three layers get other maps.
frame_clouds_up:
	lda cloud_flies
	bne :+
	lda cam_y
	cmp #FLY_TOP - SCREEN_H + 1	; can they be seen?
	bmi :+
	sta cloud_flies
	lda #FLY_SCREENS
	jsl colour_screen
:
	lda cloud_px			; the fastest that rise go 8 pixels, the largest that fly 2, the next size 1, then 1/2
	lsr
	lsr
	ldx #0
	jsr fly_ring			; also while the others rise: they are on their way
	lda cloud_px
	lsr
	lsr
	lsr
	clc
	adc #FLY_AHEAD
	and #$1FFF
	ldx #2
	jsr fly_ring
	lda cloud_px
	lsr
	lsr
	lsr
	lsr
	clc
	adc #FLY_AHEAD
	and #$0FFF
	ldx #4
	jsr fly_ring
	lda cloud_flies
	bne @flies
	jsr rise_rows
	lda #RISE_MAPS
	sta <b_count
	ldx <pkt_base
	lda cam_y
	sec
	sbc #ROOM_EDGE
	sta <b_place
	clc
	adc cloud_px
	sta bg2_y
	lda cloud_px
	lsr
	pha
	clc
	adc <b_place
	dec				; the first line shown is line 1
	sta f:BWRAM + PKT_SCROLL + 10,x
	pla
	lsr
	clc
	adc <b_place
	dec
	sta f:BWRAM + CLOUD_TABLE + 3,x
	lda #0
	sta bg2_x
	sta f:BWRAM + PKT_SCROLL + 8,x
	sta f:BWRAM + CLOUD_TABLE + 1,x
	bra clouds_shown
@flies:
	lda #FLY_MAPS
	sta <b_count
	ldx <pkt_base
	lda <b_ways
	sta bg2_x
	lda <b_ways + 2
	sta f:BWRAM + PKT_SCROLL + 8,x
	lda <b_ways + 4
	sta f:BWRAM + CLOUD_TABLE + 1,x
	lda #0				; the maps have the empty sky above the clouds only as far as they go round
	ldy cam_y
	cpy #FLY_ONCE
	bpl :+
	lda #FLY_TOP
	sec
	sbc cam_y
:	sta cloud_hidden
	lda cam_y
	sec
	sbc #FLY_TOP - FLY_ROW * 8
	sta bg2_y
	dec
	sta f:BWRAM + PKT_SCROLL + 10,x
	sta f:BWRAM + CLOUD_TABLE + 3,x
	; runs on
; clouds_shown: the packet's part for layer 4, and the maps' places. In: X = packet, b_count = BG3SC, BG4SC
clouds_shown:
	lda <b_count
	sta f:BWRAM + CLOUD_MAPS,x
	lda #0
	sta f:BWRAM + CLOUD_TABLE + 5,x	; the end of the table
	sep #$20
	.a8
	lda #1
	sta f:BWRAM + CLOUD_TABLE,x
	rep #$21
	.a16
	txa
	adc #CLOUD_TABLE
	sta f:BWRAM + PKT_FX + FX_WINDOW,x
	lda f:BWRAM + PKT_HDMA,x
	ora #CH_FRONT
	sta f:BWRAM + PKT_HDMA,x
	rtl

; frame_clouds_left: e_Sky, the last flight, each cloud where one play of the original had it (clouds.py, left_field). A layer's map has the empty sky first and then two screens with
; clouds, or one for the third size: its upper half has the screens 0 and 1, its lower half 2 and 1. It waits until its first cloud comes, and stands at the end of the map, which the
; flight does not reach.
.macro CLOUD_LAYER wait, most		; A = the way of these clouds. Out: A = across, Y = down
	.if wait
	sec
	sbc #wait
	bpl :+
	lda #0
:
	.endif
	cmp #most
	bcc :+
	lda #most - 1
:
	ldy #0
	cmp #256
	bcc :+
	ldy #256
:
.endmacro
frame_clouds_left:
	lda cloud_px
	CLOUD_LAYER 408, 512
	sta bg2_x
	sty bg2_y
	ldx <pkt_base
	lda cloud_px
	lsr
	CLOUD_LAYER 78, 512
	sta f:BWRAM + PKT_SCROLL + 8,x
	tya
	dec
	sta f:BWRAM + PKT_SCROLL + 10,x
	lda cloud_px
	lsr
	lsr
	CLOUD_LAYER 0, 256
	sta f:BWRAM + CLOUD_TABLE + 1,x
	lda #.loword(-1)
	sta f:BWRAM + CLOUD_TABLE + 3,x
	lda #LEFT_MAPS
	sta <b_count
	jmp clouds_shown

; back_layers: the platform calls it at the end of a packet instead of its own part for the places of the layers, when bit 15 of level_layer says that the screen is in mode 0. Everybody
; else (the interface, the pause, the colours) goes on saying "layer 3" for the text and "layers 1 and 2" for the room: here is the only place where these get their other numbers.
; In: X = packet. Keeps X. Changes A, Y.
.export back_layers : far
back_layers:
	lda bg3_x
	sta f:BWRAM + PKT_SCROLL,x
	lda bg3_y
	sta f:BWRAM + PKT_SCROLL + 2,x
	lda bg2_x
	sta f:BWRAM + PKT_SCROLL + 4,x
	lda bg2_y
	dec
	sta f:BWRAM + PKT_SCROLL + 6,x
	lda f:BWRAM + PKT_LAYERS,x
	and #$00FF
	jsr @others
	sta f:BWRAM + PKT_LAYERS,x
	lda f:BWRAM + PKT_FX + FX_STATE,x
	bit #$0080			; the registers are in this packet, too
	beq :+
	lda f:BWRAM + PKT_FX + FX_TS,x	; TS and TMW
	jsr @others
	sta f:BWRAM + PKT_FX + FX_TS,x
:
	lda f:BWRAM + PKT_HDMA,x	; other layers on some lines: a box or the credits' list, while the screen fades. The table is this packet's own (farena_take)
	and #HDMA_LAYERS_BIT
	beq @no_table
	phx
	lda f:BWRAM + PKT_HDMA_TABLES + (HDMA_LAYERS - HDMA_FIRST) * 2,x
	sec
	sbc #PKT_WINDOW
	tax
@entry:	lda f:BWRAM,x
	and #$00FF
	beq @table_end
	lda f:BWRAM + 1,x		; TM and TS
	jsr @others
	sta f:BWRAM + 1,x
	lda f:BWRAM + 3,x		; TMW and TSW
	jsr @others
	sta f:BWRAM + 3,x
	txa
	clc
	adc #5
	tax
	bra @entry
@table_end:
	plx
@no_table:
	; Elsewhere the text's layer lies on all sprites; in mode 0 those of priority 3 lie on it: a face that slides into its box, a figure of the credits with the edge of a letter over it. So
	; the interface's sprites have the people's priority here. They are the first of the table's upper end, before the people, and stay in front of them; or, when all together are few, they
	; have its lower end (src/join/sprites.s).
	phx
	cpx <oam_next
	bcc @sprite
	txa
	clc
	adc #PKT_OAM_HIGH
	sta <b_count			; the table's end
	sec
	sbc f:BWRAM + PKT_OAM_USED,x
	bra @upper
@sprite:
	lda f:BWRAM + PKT_OAM + 2,x
	and #$3000
	cmp #$3000
	bne :+				; what a pause keeps of the room
	lda f:BWRAM + PKT_OAM + 2,x
	eor #$1000			; $3000 -> $2000
	sta f:BWRAM + PKT_OAM + 2,x
:
	txa
	clc
	adc #4
	tax
	cpx <oam_next
	bcc @sprite
	bra @sprites_done
@first:
	eor #$1000
	sta f:BWRAM + PKT_OAM + 2,x
	txa
	clc
	adc #4
@upper:
	tax
	cpx <b_count
	bcs @sprites_done
	lda f:BWRAM + PKT_OAM + 2,x
	and #$3000
	cmp #$3000
	bne @sprites_done
	lda f:BWRAM + PKT_OAM + 2,x
	bra @first
@sprites_done:
	plx
	lda cloud_hidden		; Fall, while the camera goes down: the clouds' maps would come round at the top of the screen
	beq @done
	lda f:BWRAM + PKT_LAYERS,x
	and #$000E
	beq @done			; no clouds in this picture
	txa
	clc
	adc #CLOUD_LINES
	sta f:BWRAM + PKT_FX + FX_BANDS,x
	lda f:BWRAM + PKT_HDMA,x
	ora #CH_BANDS
	sta f:BWRAM + PKT_HDMA,x
	lda f:BWRAM + PKT_LAYERS,x
	and #$00FF
	xba				; for the byte behind a number of lines
	sta <b_place
	and #.loword(~$0E00)
	sta <b_left
	phx
	lda cloud_hidden
	cmp #128			; one entry has 127 lines at most
	bcc :+
	lda <b_left
	ora #127
	sta f:BWRAM + CLOUD_LINES,x
	inx
	inx
	lda cloud_hidden
	sbc #127			; (carry is set)
:	ora <b_left
	sta f:BWRAM + CLOUD_LINES,x
	lda <b_place
	ora #1
	sta f:BWRAM + CLOUD_LINES + 2,x
	lda #0
	sta f:BWRAM + CLOUD_LINES + 4,x
	plx
@done:	rtl
@others:	; Two bytes of layers, as everybody counts them: bit 4 the sprites, bit 2 the text, bits 1 and 0 the room. Out: as mode 0 has them. Keeps X. Changes Y
	sta <b_count
	and #$001F
	tay
	lda a:mode_0_layers,y
	and #$00FF
	sta <b_left
	lda <b_count + 1
	and #$001F
	tay
	lda a:mode_0_layers - 1,y
	and #$FF00
	ora <b_left
	rts
FLY_AHEAD	= 213			; clouds.py: with it two sizes never need their next screens in the same picture

.segment "RODATA"
mode_0_layers:				; clouds are the layers 2, 3 and 4: all or none
	.repeat 32, n
	.byte (n & $10) | (n & 4) >> 2 | ((n & 3) <> 0) * $0E
	.endrepeat
fly_mask:	.word $3FFF, $1FFF, $0FFF	; cloud_px / 4, / 8, / 16
fly_at:		.word $1800 + FLY_ROW * 32, $2000 + FLY_ROW * 32, $3400 + FLY_ROW * 32
rise_at:	.word $0000, $0800, $1000
.segment "GAMECODE"

; ---------------------------------------------------------------- the Core's water

; behind_lines: lines A to A + Y - 1 of the text layer show the room's picture where layer 2 would show it: 64 lines, which the map has once (src/bosses/behind.py).
; Its colours come line by line through HDMA channel 3 (behind.s, behind_light). In and out as water_lines, 5 entries at most.
behind_lines:
	sta <b_line
	sty <b_left
@part:
	lda <b_line
	clc
	adc bg2_y
	and #BEHIND_ROWS * 8 - 1
	sta <b_deep
	eor #$FFFF
	sec
	adc #BEHIND_ROWS * 8
	cmp <b_left
	bcc :+
	lda <b_left
:
	sta f:BWRAM,x
	tay
	lda bg2_x
	sta f:BWRAM + 1,x
	lda <b_deep
	clc
	adc #WATER_ROW * 8
	clc				; line - 1 - line of the screen
	sbc <b_line
	sta f:BWRAM + 3,x
	txa
	clc
	adc #5
	tax
	tya
	clc
	adc <b_line
	sta <b_line
	tya
	eor #$FFFF
	sec
	adc <b_left
	sta <b_left
	bne @part
	rtl

; water_lines: the text layer's lines A to A + Y - 1 show the room. Adds them to the table of HDMA channel 4: above the
; surface the map's rows in their usual place, below it the water. The interface calls it for the lines without a box, so
; text and status lie in front of the water as in the original. In a room without water it adds one entry.
; In: A = first line, Y = lines, X = place of the next entry in bank $40. Out: X behind the last one: 8 entries at most.
	.align 2
water_lines:
	sta <b_line
	sty <b_left
	sec
	sbc back_water
	clc
	adc cam_y
	sta <b_deep			; lines below the surface, negative = above it
	bpl @water
	eor #$FFFF
	inc
	cmp <b_left
	bcc :+
	lda <b_left
:
@air:	; A = lines of air
	pha
	jsr @cut
	sta f:BWRAM,x
	tay
	lda #0
	sta f:BWRAM + 1,x
	dec
	sta f:BWRAM + 3,x
	jsr @next
	pla
	sec
	sbc <b_count
	bne @air
	lda <b_left
	beq @done
@water:
	lda <b_deep
	cmp #32
	bcs @body
	adc #WATER_ROW * 8		; the first 32 lines, with the surface
	tay
	eor #$FFFF
	sec
	adc #(WATER_ROW + WATER_ROWS) * 8
	bra @lines
@body:
	and #31				; then a pattern of 32 lines that the map has nearly twice
	adc #(WATER_ROW + 4) * 8 - 1	; carry is set
	tay
	eor #$FFFF
	sec
	adc #(WATER_ROW + WATER_ROWS) * 8
@lines:	; A = lines up to the end of the map's rows, Y = its first line
	cmp <b_left
	bcc :+
	lda <b_left
:
	jsr @cut
	sta f:BWRAM,x
	lda cam_x
	sta f:BWRAM + 1,x
	tya
	clc				; line - 1 - line of the screen
	sbc <b_line
	sta f:BWRAM + 3,x
	jsr @next
	lda <b_left
	bne @water
@done:
	rtl
@cut:	; one entry holds 127 lines at most. Out: A and b_count
	cmp #127
	bcc :+
	lda #127
:
	sta <b_count
	rts
@next:
	txa
	clc
	adc #5
	tax
	lda <b_line
	clc
	adc <b_count
	sta <b_line
	lda <b_deep
	clc
	adc <b_count
	sta <b_deep
	lda <b_left
	sec
	sbc <b_count
	sta <b_left
	rts

.segment "GAMECODE"
	.align 2
steps:	.addr step_none, step_none, step_none, step_none, step_none, step_left, step_sky, step_sky, step_clouds_up, step_clouds_left, step_clouds_ask, step_clouds_end
frames:	.addr frame_none, frame_half, frame_full, frame_none, frame_none, frame_left, frame_sky, frame_sky
	.addr frame_clouds_up, frame_clouds_left, frame_clouds_up, frame_clouds_up

.segment "RODATA"
no_room:
	.word KIND_NONE * 2
	.byte $19, VRAM_BG1_MAP >> 8, VRAM_BG2_MAP >> 8, VRAM_BG2_CHR >> 12 << 4
	.word $1000, 0, 0, 0, 0, 0
	.assert * - no_room = BACK_BYTES, error, "the record"

; The remainder of a way by the picture's width, 32 pixels further on: our screen is the middle of the original's. Bit 15 = 256
; less, on the map's lower half. A way is at most sky_px + 1/8 of the camera's way in the widest rooms with a sky (Blcny1 and
; Blcny2, 1,920 pixels: 2,559 + 207 of the table's 2,816 entries)
.segment "DATA"
sky_wrap:
	.repeat SKY_WIDTH * 8 + 256, i
	.if (i + CROP_X) .mod SKY_WIDTH >= SECOND_HALF
	.word $8000 | ((i + CROP_X) .mod SKY_WIDTH - SECOND_HALF)
	.else
	.word (i + CROP_X) .mod SKY_WIDTH
	.endif
	.endrepeat
.assert ^sky_wrap = ^(* - 1), lderror, "sky_wrap must not go over the end of a bank"
