; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; A room out of the cartridge: cells of the pictures, colours, blocks and the maps for the walls (tools/data/pack.py).
; The platform's side: SA-1, A16, X16, D = $3000, DB = 0.
.include "platform.inc"
.include "snes.inc"
.include "names.inc"
.include "room.inc"
.include "room_data.inc"
.exportzp cells_from
.export load_pictures, load_walls, rom_bank

TABLES		= ROOM_TABLES & $FF0000
CELLS		= OBJECTS		; here the cells lie until the main CPU has sent them, at the end of all the objects' records: record 0 and those in front of
				; the cells are free meanwhile (cells_from)
DESCRIPTOR	= OBJECTS		; before that, for froom_load
.assert PIECES_CELLS = CELLS && PIECES_KINDS = BLOCK_KINDS && PIECES_PICTURES = BLOCK_PICTURES, error, "tools/data/pack.py puts them elsewhere"
.assert PIECES_BLOCKS = MAP_BLOCKS, lderror, "tools/data/pack.py puts them elsewhere"
.assert PIECES_WALLS = WALL_MAP && PIECES_NEAR = NEAR_MAP, error, "tools/data/pack.py puts them elsewhere"

.segment "ROOMDP" : zeropage
r_record:	.res 2			; in TABLES
cells_from:	.res 2			; the handle of the first record under the cells

.segment "ENGINE"
.a16
.i16

; rom_bank: THE place that knows where a bank of the cartridge is seen. In: A = number of the ROM bank (64 KB each), in its low byte.
; Out: A = the bank in which the SA-1 and the main CPU see it. Changes nothing else.
; Bank $C0 shows megabyte 0 of the file, $D0-$FF megabytes 4 to 6; 1 to 3 are always there too, from $8000 of $20-$3F and $80-$BF.
; The rooms are in whole banks, so this is a plain sum. Lists of run_pieces have whole addresses in them: pack.py's `address` makes them.
rom_bank:
	and #$00FF
	ora #$00C0
	rts

; run_pieces: a list of pieces (tools/data/pieces.py): the SA-1's DMA copies each from the cartridge to its RAM. In: A = distance of the list's
; address in the room's record. 64 cycles for a piece and 2 for each of its bytes. Changes everything.
; A piece: bytes (0 = end), address, destination, 24 bits each. The last two bytes of the destination go into the chip together, which starts it.
CHIP_PAGE	= $2200			; the SA-1's registers through D. CFR alone is too far
run_pieces:
	clc
	adc <r_record
	tax
	lda f:TABLES,x
	tay
	lda f:TABLES + 2,x
	jsr rom_bank
	phb
	phd
	sep #$20
	.a8
	pha
	plb
	lda #$84			; on, cartridge to its RAM
	sta f:DCNT
	rep #$20
	.a16
	lda #CHIP_PAGE
	tcd
	lda a:0,y
	beq @end
@piece:
	sta <(DTC - CHIP_PAGE)
	lda a:2,y
	sta <(SDA - CHIP_PAGE)
	.assert SDA + 3 = DDA, error, "One store fills both"
	lda a:4,y
	sta <(SDA + 2 - CHIP_PAGE)
	lda a:6,y
	sta <(DDA + 1 - CHIP_PAGE)
	sep #$20
	.a8
@wait:
	lda f:CFR
	and #$20
	beq @wait
	sta <(CIC - CHIP_PAGE)
	stz <(DCNT - CHIP_PAGE)		; off and on again for each piece, as the chip's manual has it
	lda #$84
	sta <(DCNT - CHIP_PAGE)
	rep #$21			; clears carry
	.a16
	tya
	adc #8
	tay
	lda a:0,y
	bne @piece
@end:
	pld
	plb
	stz DCNT
	rts

; record_of: the room's record in TABLES. D = $3000. Out: A = r_record.
record_of:
	lda f:room_number
	.assert ROOM_RECORD_BYTES = 32, error
	asl
	asl
	asl
	asl
	asl
	adc #.loword(ROOM_TABLES)
	sta <r_record
	rts

; load_pictures: the packet gets layer 1's tiles, the sprites and all colours; block numbers, attributes and the map entries of the blocks
; go to their places. The room is room_number. Out: carry set = the packet has room for the picture behind the room too. Changes everything.
load_pictures:
	jsr record_of
	tax

	; The platform wants a descriptor. It gets the background's colours as its upload
	lda f:TABLES + ROOM_WIDTH,x
	sta f:DESCRIPTOR
	lda f:TABLES + ROOM_HEIGHT,x
	sta f:DESCRIPTOR + 2
	lda f:TABLES + ROOM_FIRST,x
	sta f:room_first_cell
	lda f:TABLES + ROOM_BLOCKS,x
	sta f:DESCRIPTOR + 4
	lda f:TABLES + ROOM_BLOCKS + 2,x
	jsr rom_bank
	sta f:DESCRIPTOR + 6
	; Things that are drawn into the blocks, and are there only until a flag is set (tools/art/rooms.py, UNTIL): then the room's other map
	lda f:room_number
	cmp #ROOM_UNTIL
	bne @one_map
	lda #ROOM_UNTIL_FLAG
	jsl flag_test
	beq :+
	lda #.loword(ROOM_UNTIL_BLOCKS)
	sta f:DESCRIPTOR + 4
	lda #^ROOM_UNTIL_BLOCKS
	sta f:DESCRIPTOR + 6
:
	ldx <r_record
@one_map:
	lda #.loword(ROOM_EMPTY)
	sta f:DESCRIPTOR + 7
	lda #^ROOM_EMPTY
	sta f:DESCRIPTOR + 9
	lda #.loword(BLOCK_KINDS)	; not ROOM_KINDS: the map of the room asks there, and lit blocks have numbers that only these know
	sta f:DESCRIPTOR + 10
	lda #^BLOCK_KINDS
	sta f:DESCRIPTOR + 12
	lda #1
	sta f:DESCRIPTOR + 13
	lda f:TABLES + ROOM_COLOURS,x
	sta f:DESCRIPTOR + 15
	lda f:TABLES + ROOM_COLOURS + 2,x
	jsr rom_bank
	.assert UP_CGRAM = 0, error
	sta f:DESCRIPTOR + 17
	lda #BGPAL_ROOM * 16
	sta f:DESCRIPTOR + 19
	lda #6 * 32
	sta f:DESCRIPTOR + 21
	ldx #.loword(DESCRIPTOR)
	lda #^DESCRIPTOR
	jsl froom_load

	; The sprites' colours, from the cartridge
	ldx <r_record
	lda f:TABLES + ROOM_SPRITE_COLOURS,x
	sta <up_src
	lda f:TABLES + ROOM_SPRITE_COLOURS + 2,x
	jsr rom_bank
	sta <up_bank
	lda #128
	sta <up_dest
	lda #256
	sta <up_size
	lda #UP_CGRAM
	jsl fupload

	; Attributes of the block numbers, numbers of lit blocks over those of the map, the map entry of each, and the cells: layer 1's, then the sprites'
	lda #ROOM_FIRST_LIST
	jsr run_pieces
	lda menu_on
	bne figures			; the credits' list: its figures go with the room's sprites
no_figures:
	ldx <r_record
	lda #256
	sec
	sbc f:TABLES + ROOM_LEVEL,x
	sbc f:TABLES + ROOM_SPRITES,x	; C stays: pack.py leaves record 0 free
	xba
	lsr				; * 128
	sta <cells_from
	clc
	adc #.loword(CELLS)
	sta <up_src
	lda #VRAM_BG1_CHR
	sta <up_dest
	lda f:TABLES + ROOM_LEVEL,x
	jsr send_cells
	ldx <r_record
	lda f:TABLES + ROOM_FIRST,x	; a row of 8 cells = 512 words
	asl
	asl
	asl
	asl
	asl
	asl
	adc #VRAM_OBJ_CHR
	sta <up_dest
	lda f:TABLES + ROOM_SPRITES,x
	beq cells_done
	jsr send_cells
cells_done:
	ldx <r_record
	lda f:TABLES + ROOM_EARLY,x
	lsr
	rts

; In: A = menu_on. Any other screen but the credits' list has nothing here
figures:
	cmp #SCREEN_CREDITS
	bne no_figures
	ldx <r_record
	lda f:TABLES + ROOM_FIRST,x
	clc
	adc f:TABLES + ROOM_SPRITES,x
	xba
	lsr				; * 128
	tay				; the byte of sprite memory behind the last that goes from CELLS ...
	lda f:TABLES + ROOM_FIRST,x
	xba
	lsr
	pha				; ... and the first
	lda #256
	sec
	sbc f:TABLES + ROOM_FIRST,x
	sbc f:TABLES + ROOM_SPRITES,x	; C stays
	xba
	lsr
	clc
	adc #.loword(CELLS)		; where its byte 0 would lie
	plx
	jsl menu_credits_cells
	jsr record_of			; the scratch page is the interface's, too
	bra no_figures

; send_cells: near. A job of the packet: cells of 128 bytes, four tiles each, go from cartridge RAM to video memory.
; In: A = how many, up_src = address in bank ^CELLS, up_dest = word address. Out: up_src stands behind them. Changes up_size, up_bank, A, X.
send_cells:
	xba
	lsr
	sta <up_size
	pha
	lda #^CELLS
	sta <up_bank
	lda #UP_VRAM
	jsl fupload
	pla
	clc
	adc <up_src
	sta <up_src
	rts

; load_walls: near. WALL_MAP and NEAR_MAP, what the walls of the room are for whoever moves. In: room_number. D = $3000. Changes everything.
load_walls:
	jsr record_of			; colour_room has used the place of r_record
	lda #ROOM_WALLS_LIST
	jsr run_pieces
	rts
