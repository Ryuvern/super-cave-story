; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Room loading, camera and level map updates.
; BG1 is a 32x32 map of 16x16 pixel tiles, used as a ring: map cell (x, y) of the room is always drawn at
; entry (x mod 32, y mod 32). Only the SCREEN_COLS x SCREEN_ROWS cells the screen can show, and two columns more at the right, are kept right,
; so a camera step of up to 16 pixels costs at most one column and one row.
; In the game src/room/load.s calls room_load, and the main program camera_show once in each picture.
; All routines: SA-1, A16, X16, D = $3000, DB = 0; near. Those that other parts call have a far one, too, with f in front of the name: at the end.
.include "platform.inc"
.include "snes.inc"

.segment "PLATDP"
run_cell:	.res 2			; map_run: next map cell,
run_step:	.res 2			;   cells between two of them,
run_left:	.res 2			;   how many
strip_dest:	.res 2			; queue_strip: VRAM address of position 0,
strip_pos:	.res 2			;   first position in the ring, 0-31,
strip_step:	.res 2			;   VRAM words between two positions,
strip_count:	.res 2			;   entries,
strip_kind:	.res 2			;   upload kind
last_go:	.res 1			; sa1.s: sh_frame_go of the last release (its low byte)

.segment "PLATRAM"
room_w:		.res 2			; room size in blocks
room_h:		.res 2
cam_x:		.res 2			; screen's top left corner in the room, pixels
cam_y:		.res 2
cam_max_x:	.res 2			; highest camera position that stays inside the room
cam_max_y:	.res 2
cam_bx:		.res 2			; cam_x / 16, cam_y / 16
cam_by:		.res 2
map_valid:	.res 2			; 0 = draw the whole screen next time
room_attrs:	.res 3			; long pointer to the kind of each block number (.pxa)
		.res 1

.segment "GAMEIRAM"			; PLATRAM is full
level_shift:	.res 2			; the room's layer stands so many pixels further to the left than the camera has it, 0-31. Only a room whose blocks are all
				;   one row from end to end (Ironhead's rushing rock, src/backgrounds)

.segment "BWREST" : far
map_fronts:	.res 2			; MAP_IN_FRONT: a block that stands in front of things came to some place (map_set_block). Who wants to know where looks and
				;   writes another number, or 0 (src/bosses/body.s, clear_box)

KEPT_COLS	= SCREEN_COLS + 2	; what is kept right of a row: level_shift may move the layer by up to 31 pixels

.segment "CODE"
.a16
.i16

; Offsets in a room descriptor
ROOM_W		= 0
ROOM_H		= 2
ROOM_BLOCKS	= 4
ROOM_ENTRY	= 7
ROOM_ATTRS	= 10
ROOM_JOBS	= 13			; number of uploads, then the uploads

CAMERA_MARGIN	= 8			; pixels of the room's edge that are never shown, as in the game

; room_load: unpack a room into BW-RAM and queue its graphics and colours.
; The screen must be dark (screen_set $80) for this packet: it carries about 20 KB.
; In: X = address of the room descriptor, A = its bank. Changes A, X, Y, pl_ptr, pl_tmp, up_...
; Takes about one frame; call camera_show afterwards.
room_load:
	stx <pl_ptr
	sta <pl_ptr + 2
	lda [<pl_ptr]
	sta room_w
	asl
	asl
	asl
	asl
	sec
	sbc #SCREEN_W + CAMERA_MARGIN
	sta cam_max_x
	ldy #ROOM_H
	lda [<pl_ptr],y
	sta room_h
	asl
	asl
	asl
	asl
	sec
	sbc #SCREEN_H + CAMERA_MARGIN
	sta cam_max_y
	stz map_valid

	; First cell of each row
	ldx #0
	txa
	sta f:map_fronts
@rows:
	sta f:MAP_ROW,x
	clc
	adc room_w
	inx
	inx
	cpx #MAP_ROWS_MAX * 2
	bne @rows

	; Tilemap word per block number
	ldy #ROOM_ENTRY
	jsr room_pointer
	ldy #0
	tyx
@entry:
	lda [<up_src],y
	sta f:BLOCK_PICTURES,x
	inx
	inx
	iny
	iny
	cpy #256			; First Cave has 128 kinds of block
	bne @entry

	; Block numbers: cells = width * height, copied by the SA-1's DMA
	ldx room_h
	lda #0
@cells:
	clc
	adc room_w
	dex
	bne @cells
	sta <pl_tmp
	ldy #ROOM_BLOCKS
	jsr room_pointer
	ldx #.loword(MAP_BLOCKS)
	jsr copy_rom_to_map

	; Where the kind of each block is: whoever needs it for a cell asks by the block's number
	ldy #ROOM_ATTRS
	jsr room_pointer
	lda <up_src
	sta room_attrs
	lda <up_bank
	sta room_attrs + 2

	; Uploads
	ldy #ROOM_JOBS
	lda [<pl_ptr],y
	sta <run_left
	iny
	iny
@jobs:
	ldx #0
@field:
	lda [<pl_ptr],y			; a stored job has the layout of the arguments of upload
	sta <up_src,x
	iny
	iny
	inx
	inx
	cpx #JOB_BYTES
	bne @field
	lda <up_bank + 1
	and #$00FF
	jsr upload
	dec <run_left
	bne @jobs
	rts

; room_pointer: read a 24-bit pointer from the descriptor into up_src / up_bank. In: Y = offset, pl_ptr. Changes A, Y.
room_pointer:
	lda [<pl_ptr],y
	sta <up_src
	iny
	iny
	lda [<pl_ptr],y
	and #$00FF
	sta <up_bank
	rts

; copy_rom_to_map: SA-1 DMA from ROM (up_src, up_bank) to the bank of MAP_BLOCKS. In: X = offset there, pl_tmp = bytes.
; Out: the copy is finished. Changes A, X, Y, up_src, pl_tmp.
copy_rom_to_map:
	lda <up_src			; The DMA out of the ROM has to begin at an even address: an odd one's first byte by hand
	lsr a
	bcc @even
	sep #$20
	.a8
	lda [<up_src]
	sta f:MAP_BLOCKS & $FF0000,x
	rep #$20
	.a16
	inx
	inc <up_src
	dec <pl_tmp
@even:
	sep #$20
	.a8
	lda #$84			; on, ROM to BW-RAM
	sta DCNT
	ldy <up_src
	sty SDA
	lda <up_bank
	sta SDA + 2
	ldy <pl_tmp
	sty DTC
	stx DDA
	lda #^MAP_BLOCKS
	sta DDA + 2			; starts the copy
@wait:
	lda CFR
	and #$20
	beq @wait
	sta CIC				; clear the "finished" flag
	stz DCNT
	rep #$20
	.a16
	rts

; camera_show: put the camera somewhere and queue the map entries that come into view.
; Steps of up to 16 pixels per frame queue one row and one column at most; a longer jump queues the whole
; map (2 KB). Call it once per frame, before adding sprites that use cam_x and cam_y.
; In: X, Y = top left corner in the room, 0..cam_max_x, 0..cam_max_y. Out: cam_x, cam_y, cam_bx, cam_by.
; Changes A, X, Y, pl_tmp, map_valid, up_..., run_..., strip_...
camera_show:
	stx cam_x
	sty cam_y
	tya
	lsr
	lsr
	lsr
	lsr
	tay
	sec
	sbc cam_by
	sta <pl_tmp + 2			; rows moved
	sty cam_by
	txa
	lsr
	lsr
	lsr
	lsr
	tay
	sec
	sbc cam_bx
	sta <pl_tmp			; columns moved
	sty cam_bx
	lda map_valid
	beq map_redraw
	lda <pl_tmp
	inc
	cmp #3				; -1, 0, 1
	bcs map_redraw
	lda <pl_tmp + 2
	inc
	cmp #3
	bcs map_redraw
	pha
	lda <pl_tmp
	beq @rows
	bmi :+
	lda #KEPT_COLS - 1		; moved right: the last column is new
	bra @column
:
	lda #0				; moved left: the first one
@column:
	clc
	adc cam_bx
	jsr map_column
@rows:
	pla
	dec
	beq @done
	bmi :+
	lda #SCREEN_ROWS - 1
	bra @row
:
	lda #0
@row:
	clc
	adc cam_by
	jmp map_line
@done:
	rts

; map_redraw: queue the whole map, KEPT_COLS wide. If the packet has no room for it, the next camera_show tries again. In: cam_bx, cam_by.
; Changes A, X, Y, up_..., run_..., strip_dest, strip_pos, strip_count, and map_valid, which is 1 when the map is on its way.
map_redraw:
	stz map_valid
	lda #32 * 32 * 2
	jsr arena_take
	bcc :+
	rts
:
	stx <up_src
	lda #SCREEN_ROWS
	sta <strip_count
	lda cam_by
	sta <strip_pos
@line:
	; First part: from cam_bx to the ring's end, or the whole row
	lda <strip_pos
	asl
	tax
	lda f:MAP_ROW,x
	clc
	adc cam_bx
	sta <run_cell
	lda <strip_pos
	and #31
	asl
	asl
	asl
	asl
	asl
	asl
	adc <up_src
	sta <strip_dest			; the row's place in the picture of the map
	lda cam_bx
	and #31
	tax
	asl
	adc <strip_dest
	tay
	txa
	eor #$FFFF
	sec
	adc #32
	cmp #KEPT_COLS
	bcc :+
	lda #KEPT_COLS
:
	sta <run_left
	eor #$FFFF
	sec
	adc #KEPT_COLS
	pha
	jsr map_row
	pla
	beq @next
	sta <run_left			; second part: from the ring's start
	ldy <strip_dest
	jsr map_row
@next:
	inc <strip_pos
	dec <strip_count
	bne @line
	lda #VRAM_BG1_MAP
	sta <up_dest
	lda #32 * 32 * 2
	sta <up_size
	lda #^BWRAM
	sta <up_bank
	lda #UP_VRAM
	jsr upload
	bcs :+
	inc map_valid
:
	rts

; map_line: queue the visible part of one row. In: A = map row. Changes A, X, Y, run_..., strip_..., and what queue_strip changes.
map_line:
	tay
	asl
	tax
	lda f:MAP_ROW,x
	clc
	adc cam_bx
	sta <run_cell
	tya
	and #31
	asl
	asl
	asl
	asl
	asl
	adc #VRAM_BG1_MAP
	sta <strip_dest
	lda cam_bx
	and #31
	sta <strip_pos
	lda #1
	sta <run_step
	sta <strip_step
	lda #KEPT_COLS
	ldx #UP_VRAM
	bra queue_strip

; map_column: queue the visible part of one column. In: A = map column. Changes as map_line.
map_column:
	tay
	lda cam_by
	asl
	tax
	tya
	clc
	adc f:MAP_ROW,x
	sta <run_cell
	tya
	and #31
	clc
	adc #VRAM_BG1_MAP
	sta <strip_dest
	lda cam_by
	and #31
	sta <strip_pos
	lda room_w
	sta <run_step
	lda #32
	sta <strip_step
	lda #SCREEN_ROWS
	ldx #UP_VRAM_DOWN

; queue_strip: read a row or column of cells and queue it, in two jobs when it passes the ring's end.
; In: A = entries, X = upload kind, run_cell, run_step, strip_dest, strip_pos, strip_step.
; When the packet is full the whole map is drawn next time (map_valid is 0). Changes A, X, Y, up_..., strip_count, strip_kind, run_cell, run_left.
queue_strip:
	sta <strip_count
	sta <run_left
	stx <strip_kind
	asl
	jsr arena_take
	bcs @fail
	stx <up_src
	txy
	jsr map_run
	lda #^BWRAM
	sta <up_bank
	; VRAM address of the first entry
	lda <strip_pos
	ldx <strip_step
	cpx #1
	beq :+
	asl
	asl
	asl
	asl
	asl
:
	clc
	adc <strip_dest
	sta <up_dest
	; Entries up to the ring's end
	lda #32
	sec
	sbc <strip_pos
	cmp <strip_count
	bcc :+
	lda <strip_count
:
	asl
	sta <up_size
	lda <strip_kind
	jsr upload
	bcs @fail
	lda <strip_count
	asl
	sec
	sbc <up_size
	beq @done
	tax
	lda <up_src
	clc
	adc <up_size
	sta <up_src
	stx <up_size
	lda <strip_dest
	sta <up_dest
	lda <strip_kind
	jsr upload
	bcs @fail
@done:
	rts
@fail:
	stz map_valid
	rts

; map_run: turn map cells into tilemap words. In: Y = destination offset in bank $40, run_cell, run_step,
; run_left (not 0). Out: Y behind the last word. Changes A, X, run_cell, run_left.
	.align 2
map_run:
	phb
	pea ^BWRAM * $0101
	plb
	plb
@cell:	; at an even address: an odd one costs the SA-1 a cycle more
	ldx <run_cell
	lda f:MAP_BLOCKS,x
	and #$00FF
	asl				; clears carry
	tax
	lda a:.loword(BLOCK_PICTURES),x
	sta a:0,y
	iny
	iny
	lda <run_cell
	adc <run_step
	sta <run_cell
	dec <run_left
	bne @cell
	plb
	rts

; map_row: the same for a run along a row (run_step is not asked for), two cells at a time. The whole map is drawn with it, in the first frame of the
; loader, too. That frame is fullest when a saved game begins in room 53 (Outer Wall): with map_run it is late, and this is 3,900 cycles shorter (measured).
; Changes A, X, run_cell, run_left, run_step.
run_pair	= run_step
	.align 2
map_row:
	phb
	pea ^BWRAM * $0101
	plb
	plb
	tya
	clc
	adc <run_left
	adc <run_left
	tax
	lsr <run_left			; C: an odd number of cells
	stx <run_left			; Y behind the last word
	ldx <run_cell
	bcc @pair
	lda f:MAP_BLOCKS,x
	and #$00FF
	asl
	tax
	lda a:.loword(BLOCK_PICTURES),x
	sta a:0,y
	iny
	iny
	inc <run_cell
	cpy <run_left
	beq @done
@next:
	ldx <run_cell
@pair:
	lda f:MAP_BLOCKS,x
	inx
	inx
	stx <run_cell
	sta <run_pair
	and #$00FF
	asl
	tax
	lda a:.loword(BLOCK_PICTURES),x
	sta a:0,y
	lda <run_pair
	xba
	and #$00FF
	asl
	tax
	lda a:.loword(BLOCK_PICTURES),x
	sta a:2,y
	iny
	iny
	iny
	iny
	cpy <run_left
	bne @next
@done:
	plb
	rts

; map_set_block: change one block of the room, and the picture when it is visible.
; In: X, Y = block position, A = block number. Changes A, X, Y, up_..., pl_tmp, run_cell, run_left, map_fronts. When the packet is full the whole
; map is drawn next time.
map_set_block:
	and #$00FF
	sta <pl_tmp
	stx <run_cell
	sty <run_left
	asl
	tax
	lda f:BLOCK_PICTURES,x
	and #MAP_IN_FRONT
	ora f:map_fronts
	sta f:map_fronts
	tya
	asl
	tax
	lda f:MAP_ROW,x
	clc
	adc <run_cell
	tax
	lda <pl_tmp
	sep #$20
	.a8
	sta f:MAP_BLOCKS,x
	rep #$20
	.a16
	lda <run_cell
	sec
	sbc cam_bx
	cmp #KEPT_COLS
	bcs @done
	lda <run_left
	sec
	sbc cam_by
	cmp #SCREEN_ROWS
	bcs @done
	lda <run_left
	and #31
	asl
	asl
	asl
	asl
	asl
	sta <up_dest
	lda <run_cell
	and #31
	ora <up_dest
	clc
	adc #VRAM_BG1_MAP
	sta <up_dest
	lda #2
	sta <up_size
	jsr arena_take
	bcs @fail
	stx <up_src
	lda <pl_tmp
	asl
	txy
	tax
	lda f:BLOCK_PICTURES,x
	tyx
	sta f:BWRAM,x
	lda #^BWRAM
	sta <up_bank
	lda #UP_VRAM
	jsr upload
	bcc @done
@fail:
	stz map_valid
@done:
	rts

; map_in_front: from now on all blocks of the room stand in front of things, and the picture is drawn anew (src/engine/objects/336_ikachan_spawner.inc).
; Changes A, X.
map_in_front:
	ldx #2 * 255
@each:
	lda f:BLOCK_PICTURES,x
	ora #MAP_IN_FRONT
	sta f:BLOCK_PICTURES,x
	dex
	dex
	bpl @each
	stz map_valid
	rts

froom_load:	jsr room_load
		rtl
fcamera_show:	jsr camera_show
		rtl
fmap_set_block:	jsr map_set_block
		rtl
fmap_in_front:	jsr map_in_front
		rtl
