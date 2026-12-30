; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; A door: from the script's wish to the new room. Two frames, both dark:
;   1	load.s sends the pictures of layer 1 and of the sprites, colours and blocks; Quote and the camera go to their places
;   2	the picture behind the room and the maps for the walls; the objects, as soon as the first frame's pictures have left the memory in
;	which their records are
; The engine's side: D = 0 in here, which the platform's routines do not want. Its own rooms' data, load.s has.
.include "engine.inc"
.include "names.inc"
.include "room.inc"
.include "data.inc"
.import load_pictures, load_walls		; load.s. Near, D = $3000
.importzp cells_from
.import back_records				; the backgrounds' record of each room, in bank 0
.import ROOM_BLOCKS : far, SPRITE_TABLES : far	; the sprites': for each room the address of its block of pictures, and the long address of its
						; table with the first picture of each sprite
.import pool_room : far				; which small pictures are the room's own (src/pools/draw.s)
.import sprites_room : far			; a room begins, for what comes and goes in sprite memory
	.ifdef ENDS_LATER		; as src/weapons/drops.s
.import ends_due : far
	.endif
.export room_draws

.segment "BWREST" : far
room_state:	.res 2
room_number:	.res 2
room_boss:	.res 2
room_first_cell: .res 2
to_column:	.res 2
to_row:		.res 2

.segment "GAMEIRAM"
room_draws:	.res 2			; the room's block of pictures: what the main program hands to draw_begin

PLATFORM_PAGE	= $3000
STAGES		= DATA_STAGES & $FF0000
BRIGHT		= $000F
DARK		= $0080
SHOWN		= $310C			; the platform's: packets shown, and in the low byte of FRAMES_TAKEN those that were taken
FRAMES_TAKEN	= $3101
REFUSED		= $3132			; ... and the jobs that it has refused
.export room_says_shown : far = SHOWN, room_says_taken : far = FRAMES_TAKEN, room_says_refused : far = REFUSED	; src/join/agree_platform.s holds them against platform.inc
DRY		= $1E0000		; the original's level of water in a room without one: 240 blocks down
OBJECT_RIGHT	= $1000			; OBJECT_FLAGS: it looks to the right
; Three rooms of the ending have a boss in the original's table that nobody ever wakes or sees, far outside the picture: 74 Monster X, 92 and 93
; Ballos. Here he stays away: his tiles would lie on those of the room's background.
ENDING_LAB	= 74
ENDING_SEAL	= 92			; and all behind it

.segment "ENGINE"
.a16
.i16

; room_enter: far. A door is asked for; room_step does the work. In: A = room, X, Y = column and row of Quote. Any D. Out: carry clear.
; Changes room_number, room_state, to_column, to_row, and which sounds the new room needs
room_enter:
	sta f:room_number
	phx
	jsl fsound_room
	plx
	txa
	sta f:to_column
	tya
	sta f:to_row
	lda #ROOM_ASKED
	sta f:room_state
	clc
	rtl

; room_step: far. A frame of the loader: the first one when room_state is ROOM_ASKED, else the second. In: D = $3000. Out: carry set = the room is there, and
; its script goes on. Changes everything
room_step:
	lda f:room_state
	cmp #ROOM_ASKED
	bne :+
	jsl load_light_first
	jsl fscreen_set
:
	lda f:room_state
	cmp #ROOM_ASKED
	beq @first
	jmp @second
@first:

	; ---- The first frame
	stz script_wanted		; what somebody in the old room has asked for is over
	; The cells come over the old room's records, and at the end of this frame ends_due would follow through them the lists of those that shake, are gone
	; or were shot in this very step: a word or two of another picture, from some places also one outside the records, or a list without an end
	stz shake_first
	.ifdef ENDS_LATER
	sec				; as late: no smoke any more
	jsl ends_due			; so it comes now, while the records are what they were. What a beaten one leaves waits behind it for the next step, and
	.endif				;	list_open forgets that
	jsl load_look			; before the pictures: what they leave on the scratch page is for load_walls
	jsr load_pictures
	lda #ROOM_HALF
	sta f:room_state
	bcc :+
	lda REFUSED
	pha
	jsr behind
	pla				; the picture's map goes last, and nobody asks for it again: when the packet had no room for all, because the whole text layer went along,
	cmp REFUSED			; the second frame sends it, as in the rooms without room for it here
	bne :+
	lda #ROOM_BEHIND
	sta f:room_state
:
	pea 0
	pld
	jsr room_sizes
	pea PLATFORM_PAGE
	pld
	jsl player_start
	lda f:to_row
	tax
	lda f:to_column
	jsl player_place
	jsl camera_place
	lda f:room_number
	jsl camera_scene
	ldx view_x			; the whole map goes into this packet, because the next one's space belongs to the step
	ldy view_y
	jsl fcamera_show
	clc
	rtl

@second:	; ---- The second
	cmp #ROOM_BEHIND
	beq :+
	jsr behind
:	lda f:room_number
	jsl colour_room
	jsr pool_clear
	lda f:room_number
	jsl pool_room
	jsr load_walls			; while the main CPU still reads the first packet
	pea 0
	pld
	jsr weapons_start
	jsr room_draws_are
	pea PLATFORM_PAGE
	pld
	jsr room_objects
	lda #BRIGHT			; from the first packet on that a vertical blank can send
	jsl fscreen_set
	lda #0
	sta f:room_state
	jsl script_go_on
	sec
	rtl

; behind: the picture behind the room. D = $3000. Changes everything.
behind:
	lda f:room_number
	asl a
	tax
	lda f:back_records,x
	tax
	jsl back_room
	rts

; room_draws_are: the pictures of this room's sprites, for the main program (room_draws) and for the engine (room_pictures), which gives each
; new object its first one, and for the sprites that come and go. Before the first object is made. Any D. Changes A, X, Y.
room_draws_are:
	lda f:room_number
	jsl sprites_room
	lda f:room_number
	asl a
	tax
	lda f:ROOM_BLOCKS,x
	sta room_draws
	txa
	clc
	adc f:room_number
	tax
	lda f:SPRITE_TABLES,x
	sta room_pictures
	lda f:SPRITE_TABLES + 2,x
	and #$00FF
	sta room_pictures + 2
	rts

; room_wait: until the last packet has left the memory. Its cells lie where the records of the objects will be. Any D. Changes A.
room_wait:
	sep #$20
	.a8
@wait:
	lda SHOWN
	cmp FRAMES_TAKEN
	bne @wait
	rep #$20
	.a16
	rts

; room_sizes: what the engine keeps of the room's size, and where the rows of WALL_MAP begin: the first part of its make_maps.
; D = 0. The platform has the size already. Changes everything.
.macro TIMES_MID
	.repeat UNIT_SHIFT + 4 - 8
	asl a
	.endrepeat
.endmacro
room_sizes:
	lda room_h
	sta map_height
	lda room_w
	sta map_width
	inc a
	inc a
	sta map_pitch
	lda map_width
	TIMES_MID
	sta map_right
	lda map_height
	TIMES_MID
	sta map_bottom
	; The 9 tiles in the original's order: 0,0  1,0  0,1  1,1  2,0  2,1  2,2  0,2  1,2
	stz cell_at
	ldx #1
	stx cell_at + 2
	inx
	stx cell_at + 8
	lda map_pitch
	sta cell_at + 4
	inc a
	sta cell_at + 6
	inc a
	sta cell_at + 10
	dec a
	dec a
	asl a
	sta cell_at + 14
	inc a
	sta cell_at + 16
	inc a
	sta cell_at + 12
	; Where the rows begin, from row -2 on
	lda map_height
	clc
	adc #4
	tay
	ldx #0
	lda #2
@rows:
	sta f:ROW_START,x
	clc
	adc map_pitch
	inx
	inx
	dey
	bne @rows
	lda #BOXES_ALL
	sta boxes_void
	stz water_moves
	lda #.loword(DRY * (UNIT / 512))
	sta water_y
	lda #.hiword(DRY * (UNIT / 512))
	sta water_y + 2
	rts

; room_objects: the original's list. Everybody gets the place that he has there, also behind one whose flag forbids him: the order of the
; places is the order in which they act. D = $3000. Changes everything. About 850 cycles for an object, 530 for a place of nobody.
o_list		= t_3			; the original's list of objects: where we are. The engine's list_open ... leave t_3 to t_5 to us
o_empty		= t_5
o_condition	= t_5
o_free		= new_parent		; the first record under the cells (load.s); $FFFF: they are gone
.assert t_4 = t_3 + 2, error, "An address of 3 bytes"

; pixels: A pixels -> 4 bytes in the engine's unit. Changes A, Y. 29 cycles
.macro PIXELS_TO to
	.repeat UNIT_SHIFT - 8
	asl a
	.endrepeat
	xba
	tay
	and #$FF00
	sta <to
	tya
	and #$00FF
	sta <(to + 2)
.endmacro
; The next record is still under the pictures of the first packet: only then wait for it
.macro UNTIL_FREE
	lda <free_first
	cmp <o_free
	bcc :+
	jsr packet_gone
:
.endmacro
room_objects:
	lda f:room_number
	jsl stage_record
	lda f:STAGES + STAGE_BOSS,x
	and #$00FF
	pha
	lda f:room_number
	cmp #ENDING_LAB
	beq @unseen
	cmp #ENDING_SEAL
	bcc :+
@unseen:
	pla
	lda #0
	pha
:	pla
	sta f:room_boss
	phx
	jsl boss_start			; in every room: the parts of the last boss go
	plx
	ENTER_LISTS
	lda f:STAGES + STAGE_OBJECTS,x
	sta <o_list
	lda f:STAGES + STAGE_OBJECTS + 2,x
	and #$00FF
	sta <(o_list + 2)
	lda #FIRST_MAP_OBJECT
	sta <listed_place
	stz <new_xspeed			; as the first of the others that are made expects them
	stz <new_yspeed
	stz <new_parent
	jsr list_open
	lda f:cells_from
	sta <o_free
	bra @next
@asks:	; it appears or goes with a flag
	sta <o_condition
	ldy #OBJECT_ID1
	lda [<o_list],y
	pea 0
	plb
	plb
	pea PLATFORM_PAGE
	pld
	jsl flag_test
	bne @is_set
	ldy #COND_DISAPPEAR
	bra @compare
@is_set:
	ldy #COND_APPEAR
@compare:
	pea .loword(^RECORDS * $0101)
	plb
	plb
	lda #LISTS
	tcd
	cpy <o_condition
	beq @there
@skip:
	inc <listed_place
	lda <o_list
	clc
	adc #OBJECT_SIZE
	sta <o_list
@next:
	lda [<o_list]
	bmi @empty
	ldy #OBJECT_TYPE
	lda [<o_list],y
	and #$C000
	bne @asks
@there:
	lda [<o_list]
	PIXELS_TO new_x
	ldy #OBJECT_Y
	lda [<o_list],y
	PIXELS_TO new_y
	ldy #OBJECT_FLAGS
	lda [<o_list],y
	ldx #DIR_LEFT
	and #OBJECT_RIGHT
	beq :+
	ldx #DIR_RIGHT
:	stx <new_dir
	ldy #OBJECT_TYPE
	lda [<o_list],y
	and #$3FFF
	sta <new_type
	UNTIL_FREE
	jsr object_listed
	bcs @far_skip			; full. The original's list is longer than the engine's 255, but no room comes near that
	ldy #OBJECT_FLAGS
	lda [<o_list],y
	ora a:REC + r_bits,x
	sta a:REC + r_bits,x
	ldy #OBJECT_ID1
	lda [<o_list],y
	sta a:REC + r_flag,x
	ldy #OBJECT_ID2
	lda [<o_list],y
	sta a:REC + r_event,x
@far_skip:
	jmp @skip

@empty:	; Places that belong to nobody. The original makes objects of type 0 for them, which stay for good and do nothing: here too, so
	; that nobody else gets these places, but they rest and cost no time
	cmp #$FFFF
	beq @end
	and #$7FFF
	sta <o_empty
	inc <o_list
	inc <o_list
@nobody:
	UNTIL_FREE
	jsr nobody_listed
	inc <listed_place
	dec <o_empty
	bne @nobody
	jmp @next
@end:
	jsr packet_gone			; all the others are chained
	stz <new_parent
	jsr list_linked
	LEAVE_LISTS
	rts
; near. The last packet has left the memory (room_wait), so from now on nobody has to ask: o_free = $FFFF. In: D = LISTS, any DB, which it keeps. Changes A
packet_gone:
	phb
	pea 0
	plb
	plb
	jsr room_wait
	plb
	lda #$FFFF
	sta <o_free
	rts

; ---------------------------------------------------------------- blocks that a script changes

; there: near. The block at column A, row X. Out: A = its number, X, Y = column, row. D = any. Changes t_1.
there:
	sta t_1
	txa
	asl a
	tay
	phy
	ldx map_width
	stx FACTOR_1
	lsr a
	sta FACTOR_2
	ply
	tya
	lsr a
	tay
	lda t_1
	clc
	adc PRODUCT
	tax
	lda f:BLOCK_MAP,x
	and #$00FF
	ldx t_1
	rts

; room_set_block: far. <CMP, 0x413A60: a block of the room is another one from now on, with three clouds of smoke; nothing when it is there already.
; In: A = column, X = row, Y = block. Any D, and keeps it. Changes the maps of the room, and notes an event for the picture
room_set_block:
	phd
	pea 0
	pld
	phy
	jsr there
	cmp 1,s
	beq @same
	lda 1,s
	jsr change_tile
@same:
	pla
	pld
	rtl

; room_dec_block: far. <SMP: the block before it in the original's row of blocks, without smoke. In: A = column, X = row. Any D, and keeps it.
room_dec_block:
	phd
	pea 0
	pld
	jsr there
	dec a
	and #$00FF
	jsr set_tile
	pld
	rtl
