; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The screen at power-on and after RESET: whose port this is, and whose game. It comes before anything of the game runs, by the main CPU alone while the SA-1 is held in
; reset, as the messages of ramcheck.s do. So the game behind it begins exactly as it would without it: with its first packet, its clock of 50 and its random numbers.
; Every letter comes by itself, along a slanting line from the top left to the bottom right: it falls into its place, slower and slower, white, then light blue, cooling down to its own
; colour. In the same order they fall out of their places again, darker and darker, when all of them have stood for three seconds, or when A, B, X, Y or START is pressed. A button counts
; from START_READY on, the first picture in which all letters stand still; one that was held before does not count until it is let go and comes again.
; src/ui/convert/start.py makes all of it, with the porter's name from src/PORTER, and says what each picture looks like.
; Letters that stand are in layer 1. It has 8 bits for a point (mode 3), and a number of its own for all letters that look alike in every picture. So all of it lies in video memory from the
; beginning, black on black, and letters come and go there with a few colours. A letter that moves is a sprite or a few: in the picture in which it stands the sprites are gone and layer 1 has it,
; and the other way round when it leaves.
; All of it bends meanwhile, each line for itself: a wave runs down the screen, which dies away when the letters come and grows when they go. Layer 1 gets the place of each line by HDMA; its
; tables for all these pictures are made in the dark, in work RAM (waves_make). A sprite cannot be bent. So start.py has cut the bent letters into sprites, anew for each picture: the lists of
; them go from the ROM into the sprites' table as they are. A shape has one colour, so it is one bit plane of a tile. All shapes for the way in lie in video memory from the beginning, and most of
; those for the way out; the rest takes the place of some that are not needed any more, 20 in a picture, before a button counts (shapes_later).
; So a picture costs a transfer of 512 bytes, an HDMA table and about 20 colours, whatever else happens in it (the sound).
.include "platform.inc"
.include "snes.inc"
.include "start_gen.inc"
.export start_screen : far

START_BLACK	= 9			; pictures before the first letter. About ten more pass while everything is prepared
LET_GO_FRAMES	= 60			; the most that it waits for a button to come up
BRIGHT		= 15
TABLES		= $7F0000		; the HDMA tables of the wave, one for each picture in which something bends: first where each of them is, a word each, then the tables
WAVES		= START_WAVES_IN + START_WAVES_OUT
TABLES_BYTES	= WAVES * 2 + 3 * (START_WAVES_BYTES - 2 * WAVES) + WAVES	; start_waves has two bytes more than runs for each of them; here a run has three, and one more ends a table
.assert .loword(TABLES) = 0 && TABLES_BYTES <= $A800, error, "the tables of the wave"	; from there on the sound has it, with START_SOUND (src/sound/own/unpack.s)
WAVE_CHANNEL	= $40			; HDMA channel 6: $4360 on
SPRITE_NONE	= $F0			; a sprite's line that is not to be seen
SPRITES_BYTES	= 512			; of the sprites' table. All of them are 8 by 8 and left of column 256, so the 32 bytes behind it stay 0
SPRITES_VRAM	= $8000			; bytes of video memory with their tiles: four pages of 256
SHAPE_BYTES	= 8
RUN_BYTES	= 8			; a row of start_runs
CLEAR_BYTES	= $1000			; so much of the pages that get the later shapes becomes empty in one picture
.assert START_PICTURES_IN + START_CLEARS + START_RUNS_LATER <= START_READY, error, "the shapes that come later"
.ifndef START_SOUND
START_SOUND	= 1			; a sound of our own goes with it; 0: none. The routines are in src/sound/own/start.s, and nothing else in here has to be changed
.endif
START_BUTTONS	= PAD_A | PAD_B | PAD_X | PAD_Y | PAD_START
BUTTONS		= 16			; they come out of the controller one after the other, B first: bit 15 of a word
FIELD		= $80			; STAT78: which of two pictures this is. One of them has a shorter line

; work RAM, free at that moment (boot.s)
at_line		= $10			; where the picture unit was when this began: line, field
at_field	= $12
left		= $14			; frames
loud		= $16			; how loud a sound may be, 0 to 15,
softer		= $17			; ... and how much of the next step down is over
pads		= $18			; buttons that are down, and those of the frame before
pads_last	= $1A
number		= $1C			; the picture of the sweep, that in or that out: 0 is the first letter's
way		= $20			; WAY_IN or WAY_OUT: the row of start_ways
place		= $22			; waves_make: the scroll value of a run; layer_send: a tile's word address
from		= $24			; waves_make, layer_send: where it reads
rest		= $26			; sweep: bytes of the sprites' table, colours of a run; waves_make: which table; shapes_run: shapes
over		= $28			; the pictures in which a sound becomes softer from full to nothing
changes		= $2A			; where the next picture's changes of colours are

; sound ROUTINE: one of its four calls; nothing without START_SOUND. A8, X16, D = 0, DB = 0; each may change A, X and Y, none may touch the picture or the work RAM above
.macro sound routine
	.if START_SOUND
		.import routine : far
		jsl routine
	.endif
.endmacro

.segment "CODE0"
; start_screen: far; A8, X16, D = 0, DB = 0; the picture is off, its memories are empty. It leaves them so, and a word on the stack. Changes A, X, Y.
.a8
.i16
start_screen:
	jsr where_is_beam
	stx at_line
	sta at_field
	jsr waves_make
	jsr layer_send
	ldx #VRAM_BG1_MAP
	stx VMADDL
	ldx #.loword(start_map)
	ldy #START_MAP_BYTES
	jsr send
	ldx #0				; the shapes of the sprites
:	jsr shapes_run
	cpx #START_RUNS_BYTES - START_RUNS_LATER * RUN_BYTES
	bne :-
	lda #$03			; 256 colours; tiles of 8 by 8
	sta BGMODE
	lda #$01			; only layer 1. The sprites come with their first table
	sta TM
	ldx #0
	stx pads_last
	ldx #WAY_IN
	stx way
	ldx #.loword(-START_BLACK - 1)
	stx number
	lda #BRIGHT
	sta loud
	stz softer
	sound start_sound_boot		; once, still in the dark

@frame:
	jsr next_picture
	jsr buttons
	beq @still
	lda number + 1
	bmi @still			; before the first letter
	ldx number
	cpx #START_READY
	bcs @button
@still:
	ldx number
	cpx #START_STANDS - 1
	bne @frame
	; The three seconds are over: the letters go, and a sound rings on by itself meanwhile. It becomes softer behind them, while the screen stays black
	jsr letters_go
	ldx #START_GOES
	stx left
@ring:
	jsr next_picture
	ldx left
	dex
	stx left
	bne @ring
	lda #START_RINGS
	bra @softer
@button:	; A button: a sound becomes softer while the letters go, and both are over together
	jsr letters_go
	lda #START_GOES
@softer:
	sta over
@leave:	; so many pictures, and in them BRIGHT steps from full to nothing
	jsr next_picture
	lda softer
	clc
	adc #BRIGHT
	cmp over
	bcc :+
	sbc over
	dec loud
:	sta softer
	lda loud
	bne @leave
	; ... and black until the button is up: it is for this screen, and the opening would see it held and end, too. But not for ever: a controller may be broken
	ldx #LET_GO_FRAMES
	stx left
@held:
	jsr next_picture
	jsr buttons
	lda pads			; `buttons` tells only what is new
	and #<START_BUTTONS
	bne :+
	lda pads + 1
	and #>START_BUTTONS
	beq @dark
:	ldx left
	dex
	stx left
	bne @held
@dark:
	sound start_sound_end		; once: the sound chip is again as at power-on
	; Everything as it was: the picture off, its memories empty
	lda #$80
	sta INIDISP
	lda #$19
	sta BGMODE
	lda #LAYERS_ALL
	sta TM
	ldx #VRAM_BG1_CHR
	stx VMADDL
	ldy #(START_TILES + 1) * 64
	jsr empty
	ldx #VRAM_BG1_MAP
	stx VMADDL
	ldy #START_MAP_BYTES
	jsr empty
	ldx #VRAM_OBJ_CHR
	stx VMADDL
	ldy #SPRITES_VRAM
	jsr empty
	lda #VRAM_OBJ_CHR >> 13
	sta OBSEL
	ldx #10				; the channel of the wave as at power-on (HDMA itself has been off since the last letter)
	lda #$FF
:	sta $4360,x
	dex
	bpl :-
	stz CGADD
	ldx #$2208
	ldy #512
	jsr zeros
	ldx #0
	stx OAMADDL
	ldx #$0408
	ldy #512 + 32
	jsr zeros
	jsr to_tables
	ldy #TABLES_BYTES
	jsr zeros
	ldx #0				; ... and the places at which the next bytes would go in
	stx WMADDL
	stx VMADDL
	; ... and the picture unit is where it was, to less than a line: the main loop and the SA-1 meet the vertical blank as they do without this screen
:	jsr where_is_beam
	cmp at_field
	bne :-
	cpx at_line
	bne :-
	; The first scene comes up out of the dark behind this screen, and only there: a word under the way back says that it was here, and which buttons are still held (start_fade.inc)
	plx
	pla
	pei (pads)
	pha
	phx
	rtl

; letters_go: from the next picture on they go, in the order in which they came. Changes X, way, number
letters_go:
	ldx #WAY_OUT
	stx way
	ldx #.loword(-1)
	stx number
	rts

; next_picture: waits for the vertical blank and goes on with the letters. In: loud. Changes A, X, Y, number
next_picture:
:	lda HVBJOY
	bmi :-
:	lda HVBJOY
	bpl :-
	lda #BRIGHT
	sta INIDISP
	jsr sweep
	.if START_SOUND
		ldx number
		bne :+
		ldx way
		bne :+
		sound start_sound_play		; once, with the first letter
	:
	.endif
	lda loud
	sound start_sound_frame		; with every picture, A = how loud: it becomes softer at the end
	rts

; sweep: this picture's wave, its sprites, and the colours that change in it. In: way, number of the picture before. Changes A, X, Y, number, changes, rest
sweep:
	ldx way
	rep #$20
	.a16
	lda number
	inc
	sta number
	; Where each line of layer 1 stands
	cmp f:start_ways + WAY_WAVES,x
	bcs @straight			; (or it is below 0)
	adc f:start_ways + WAY_WAVE,x
	asl
	tax
	lda f:TABLES,x
	sta $4362
	lda #(<BG1HOFS << 8) | $02	; a run: how many lines, and two bytes for the register
	sta $4360
	sep #$20
	.a8
	lda #^TABLES
	sta $4364
	lda #WAVE_CHANNEL
	bra :+
@straight:
	sep #$20
	stz BG1HOFS
	stz BG1HOFS
	lda #0
:	sta HDMAEN
	; The sprites, when something moves
	ldx way
	rep #$20
	.a16
	lda number
	sec
	sbc f:start_ways + WAY_LATER,x
	cmp f:start_ways + WAY_PICTURES,x
	bcs @none			; (or it is below 0)
	adc f:start_ways + WAY_PICTURE,x
	asl
	asl
	tax
	lda f:start_pictures,x
	adc #.loword(start_lists)	; (C is 0)
	sta $4372
	lda #$0400			; bytes to OAMDATA
	sta $4370
	stz OAMADDL
	lda f:start_pictures + 2,x	; how many sprites, and OBSEL: its pages of tiles
	tay
	and #$00FF
	asl
	asl
	sta $4375
	eor #$FFFF
	sec
	adc #SPRITES_BYTES
	sta rest
	tya
	xba
	sep #$20
	.a8
	sta OBSEL
	lda #^start_lists
	sta $4374
	lda #$80
	sta MDMAEN
	ldx rest
	beq @full
	stx $4375
	lda #$08			; no sprite in the rest of the table: the same byte again and again
	sta $4370
	ldx #.loword(start_nowhere)
	stx $4372
	lda #$80
	sta MDMAEN
@full:	lda #$11			; layer 1 and sprites
	bra :+
@none:	; no sprite is on the screen
	jsr shapes_later
	lda #$01
:	sta TM
	; The colours: those of the letters that layer 1 gets or that become darker there, and those that the sprites need from now on
	ldx way
	rep #$20
	.a16
	lda number
	cmp f:start_ways + WAY_CHANGED,x
	bcs @done			; (or it is below 0)
	tay				; (cmp has changed Z)
	bne :+
	lda f:start_ways + WAY_CHANGES,x
	sta changes
:	sep #$20
	.a8
	ldx changes
@run:	lda f:start_changes,x		; so many one after the other
	beq @end
	sta rest
	inx
	lda f:start_changes,x
	sta CGADD
@colour:
	inx
	phx
	lda f:start_changes,x
	rep #$20
	.a16
	and #$00FF
	tax
	lda f:start_colours,x
	sep #$20
	.a8
	sta CGDATA
	xba
	sta CGDATA
	plx
	dec rest
	bne @colour
	inx
	bra @run
@end:	inx
	stx changes
@done:	sep #$20
	rts

; shapes_later: some pictures behind the last sprite of the way in. START_CLEARS of them make one or two pages of the tiles empty, and the next ones send the shapes of START_RUNS_LATER runs there.
; A = number of the picture, X = the way, A16; it comes back with A8
.a16
shapes_later:
	cpx #WAY_IN
	bne @no
	sec
	sbc #START_PICTURES_IN
	cmp #START_CLEARS + START_RUNS_LATER
	bcs @no				; (or it is below 0)
	cmp #START_CLEARS
	bcs @send
	xba				; CLEAR_BYTES / 2 words for each
	asl
	asl
	asl
	adc #VRAM_OBJ_CHR + $1000	; (C is 0)
	sta VMADDL
	ldy #CLEAR_BYTES
	sep #$20
	jmp empty
	.a16
@send:	asl				; (C is 1)
	asl
	asl
	clc
	adc #START_RUNS_BYTES - (START_CLEARS + START_RUNS_LATER) * RUN_BYTES
	tax
	sep #$20
	jmp shapes_run
@no:	sep #$20
	rts
	.a8

; waves_make: once, in the dark; changes A, X, Y. The HDMA tables of the wave, out of start_waves: the first line's scroll value, then a byte for each run of
; equal lines, and 0. Its lower six bits say how many lines, its highest one that the value is one less than before, and the next one that it is one more
waves_make:
	phb
	lda #^TABLES
	pha
	plb
	rep #$20
	.a16
	stz from
	stz rest
	ldy #.loword(TABLES) + WAVES * 2
@table:
	ldx rest
	tya
	sta a:.loword(TABLES),x
	inx
	inx
	stx rest
	ldx from
	lda f:start_waves,x
	and #$00FF
	cmp #$0080
	bcc :+
	ora #$FF00
:	sta place
@run:	inx
	lda f:start_waves,x
	and #$00FF
	beq @end
	bit #$0080
	beq :+
	dec place
:	bit #$0040
	beq :+
	inc place
:	and #$003F
	sta a:0,y
	iny
	lda place
	sta a:0,y
	iny
	iny
	bra @run
@end:	sta a:0,y
	iny
	inx
	stx from
	ldx rest
	cpx #WAVES * 2
	bne @table
	sep #$20
	.a8
	plb
	rts

; shapes_run: a row of start_runs: some shapes of sprites to video memory, each into one bit plane of a tile. X = the row; it comes back as the next one. Changes A, Y
shapes_run:
	lda f:start_runs + 2,x
	sta VMAIN
	stz $4370
	lda f:start_runs + 3,x
	sta $4371
	lda #^start_shapes
	sta $4374
	rep #$20
	.a16
	lda f:start_runs + 4,x
	sta rest
	lda f:start_runs + 6,x
	clc
	adc #.loword(start_shapes)
	sta $4372
	lda f:start_runs,x
	clc
	adc #VRAM_OBJ_CHR
	ldy #SHAPE_BYTES
@tile:	sta VMADDL			; (the place in the ROM goes on by itself)
	sty $4375
	pha
	sep #$20
	.a8
	lda #$80
	sta MDMAEN
	rep #$20
	.a16
	pla
	adc #16				; (C is 0)
	dec rest
	bne @tile
	txa
	adc #RUN_BYTES
	tax
	sep #$20
	.a8
	lda #$80
	sta VMAIN
	rts

; layer_send: once, in the dark; changes A, X, Y. The tiles of layer 1, from the second one on, to video memory. For each: which bit planes, a bit for each,
; and eight bytes for these; then others; then 0
layer_send:
	lda #^start_tiles
	sta $4374
	stz $4370
	ldx #VRAM_BG1_CHR + 32
	stx place
	ldx #.loword(start_tiles)
@tile:
	lda f:start_tiles & $FF0000,x
	beq @next
	inx
	stx from
	ldy place
@pair:	lsr
	bcc :+
	ldx #$1800
	jsr @plane
:	lsr
	bcc :+
	ldx #$1980
	jsr @plane
:	rep #$20
	.a16
	pha
	tya				; the next pair of planes
	clc
	adc #8
	tay
	pla
	sep #$20
	.a8
	ora #0				; is one left?
	bne @pair
	rep #$20
	.a16
	lda from
	adc #SHAPE_BYTES		; (C is 0)
	tax
	sep #$20
	.a8
	bra @tile
@next:	inx
	rep #$20
	.a16
	lda place
	clc
	adc #32
	sta place
	cmp #VRAM_BG1_CHR + (START_TILES + 1) * 32
	sep #$20
	.a8
	bne @tile
	lda #$80
	sta VMAIN
	rts
@plane:	; X = VMAIN and the register, Y = the word address, from = the bytes. A stays
	pha
	rep #$20
	.a16
	txa
	sep #$20
	.a8
	sta VMAIN
	xba
	sta $4371
	sty VMADDL
	ldx from
	stx $4372
	ldx #SHAPE_BYTES
	stx $4375
	lda #$80
	sta MDMAEN
	pla
	rts

; to_tables: work RAM's address register at the tables. Out: X = DMA with the same byte again and again to there
to_tables:
	ldx #.loword(TABLES)
	stx WMADDL
	lda #^TABLES
	sta WMADDH
	ldx #$8008
	rts

; buttons: Out: Z clear = one of START_BUTTONS has gone down since the last frame. Changes A, X, Y, pads, pads_last
buttons:
	lda #1
	sta JOYWR
	stz JOYWR
	ldy #BUTTONS
:	lda JOYWR
	lsr
	rol pads
	rol pads + 1
	dey
	bne :-
	rep #$20
	.a16
	lda pads
	tax
	eor pads_last
	and pads
	stx pads_last
	and #START_BUTTONS
	sep #$20
	.a8
	rts				; (sep leaves Z alone: it changes the bit that it is given)

; where_is_beam: X = the line, A = FIELD or 0
where_is_beam:
	lda STAT78			; OPVCT begins with its lower byte again
	and #FIELD
	pha
	lda SLHV
	lda OPVCT
	xba
	lda OPVCT
	and #$01
	xba
	tax
	pla
	rts

; send: In: Y = bytes, X = address in this bank. They go to video memory, with DMA channel 7. Changes A, X
send:
	lda #^start_tiles
	sta $4374
	stx $4372
	ldx #$1801
run:
	stx $4370
	sty $4375
	lda #$80
	sta MDMAEN
	rts
; empty: Y zeros to video memory; zeros: to anywhere, X = kind of transfer and register ($4370)
empty:
	ldx #$1809
zeros:
	lda #^start_zero
	sta $4374
	phx
	ldx #.loword(start_zero)
	stx $4372
	plx
	bra run

; For each way: the picture in which its first sprites come, how many pictures have some, and the number of their first list; how many pictures bend, and the number of the first table for that;
; in how many pictures colours change, and where in start_changes the first one's are
start_ways:	.word 0, START_PICTURES_IN, 0, START_WAVES_IN, 0, START_CHANGED_IN, 0
		.word START_GOES_FROM, START_PICTURES_OUT, START_PICTURES_IN, START_WAVES_OUT, START_WAVES_IN, START_CHANGED_OUT, START_CHANGES_IN
WAY_LATER	= 0
WAY_PICTURES	= 2
WAY_PICTURE	= 4
WAY_WAVES	= 6
WAY_WAVE	= 8
WAY_CHANGED	= 10
WAY_CHANGES	= 12
WAY_IN		= 0
WAY_OUT		= 14
start_zero:	.word 0
start_nowhere:	.byte SPRITE_NONE
start_changes:	.incbin "start.changes"			; for each picture: how many colours, the first one's number, twice the place of each in start_colours; more of these; 0
start_colours:	.incbin "start.colours"
start_pictures:	.incbin "start_obj.pictures"		; for each picture with sprites: where its list is, how many there are, OBSEL
start_runs:	.incbin "start_obj.runs"		; for shapes_run: word address, VMAIN, register, how many shapes, where they are in start_shapes
START_RUNS_BYTES = * - start_runs
start_waves:	.incbin "start.waves"
START_WAVES_BYTES = * - start_waves
start_lists:	.incbin "start_obj.lists"		; column, line, tile and look of each sprite, the one in front first
start_shapes:	.incbin "start_obj.shapes"
start_tiles:	.incbin "start.tiles"			; for layer_send
start_map:	.incbin "start.map"
START_MAP_BYTES	= * - start_map
.assert ^start_tiles = ^*, error, "the screen's pictures go over the end of a bank"
.assert ^start_nowhere = ^start_lists && ^start_lists = ^start_tiles, error, "the screen's lists go over the end of a bank"
.assert (START_TILES + 1) * 64 <= (VRAM_BG1_MAP - VRAM_BG1_CHR) * 2 && START_MAP_BYTES <= $400 * 2 && VRAM_OBJ_CHR = $4000, error, "the screen's tiles"
