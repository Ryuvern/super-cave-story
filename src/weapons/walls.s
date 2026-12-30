; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Shots against walls (0x403740). The original tests four tiles for every shot in every step. Here a test also finds out for how many
; steps nothing can come near, from NEAR_MAP and the shot's top speed; until then the shot only counts down (s_wait).
;
; SA-1, A and X 16 bits, DB = 0, the window shows SHOT_BLOCK, D = WL inside. Y is the shot, all the way from `test` on; A and X are lost unless a
; line says otherwise. Places in the room are kept in 1/512 pixel, free distances in half pixels: what stands in a place from its second byte on.
.include "shot.inc"
.segment "ENGINE"

.macro LVAR name, size
	name = LVAR_AT
	LVAR_AT .set LVAR_AT + (size)
.endmacro
LVAR_AT .set 0
LVAR need, 2			; the shots of a word that are left
LVAR base, 2			; address of the word's first shot
LVAR index, 2			; tile in WALL_MAP
LVAR xr, 2			; the shot from the middle of its first tile
LVAR yr, 2
LVAR x_was, 2			; xr, yr before the walls push it
LVAR y_was, 2
LVAR xt, 2			; ... of the tile that is tested
LVAR yt, 2
LVAR tiles, 4			; attributes
LVAR classes, 4			; CLASS_*
LVAR touch, 2			; WALL_* and the bits of slope_touch, for sh_touch
LVAR dead, 2			; not 0: it ends here
LVAR bits, 2			; its sh_bits
LVAR bx, 2			; half its box for blocks
LVAR by, 2
LVAR row, 2			; 2 * the row of its first tile
LVAR reach, 2			; so far around the tile there is nothing; in `blocks`: the sides that it touches
LVAR free, 2			; steps
LVAR up, 2			; free distance to each side; in `blocks`: its edges
LVAR down, 2
LVAR left, 2
LVAR right, 2
LVAR column, 2			; the column of its first tile
LVAR line, 2			; 2 * number of the tile that is tested, then the row of the one that breaks
LVAR half, 2			; its class; then what the test needs
LVAR solid, 2			; a bit for each of the four that is a wall
LVAR through, 2			; CLASS_BREAKS: what breaks is no wall for this shot
LVAR clouds, 2			; still to be made
.assert WL + LVAR_AT <= near_list, error

; shot_class: what a tile is for a shot
CLASS_SOLID	= $80
CLASS_BREAKS	= $20		; with CLASS_BLOCK: breaks (attribute 67)
CLASS_BLOCK	= $40
CLASS_SLOPE	= $10		; + 0 to 7

WINDOW_ROWS	= WINDOW_OF(ROW_START) + 4
CELL		= TILE			; 16 pixels
EDGE		= 8 * PIXEL

.macro NEGATE
	eor #$FFFF
	inc a
.endmacro
; to (4 bytes) = tile A * 16 pixels
.macro TILE_PLACE to
	stz to
	lsr a
	ror to
	lsr a
	ror to
	lsr a
	ror to
	sta to + 2
.endmacro
; The shot's place (4 bytes) gets A, with its sign
.macro EXTEND_ADD where
	.local @down, @done
	bmi @down
	clc
	adc a:where,y
	sta a:where,y
	bcc @done
	lda a:where + 2,y
	inc a
	sta a:where + 2,y
	bra @done
@down:	clc
	adc a:where,y
	sta a:where,y
	bcs @done
	lda a:where + 2,y
	dec a
	sta a:where + 2,y
@done:
.endmacro
; Does the shot touch the side `side`? value < edge, or > edge - 1; when only one of the two tiles is there, the shot has to stand
; 3 pixels into its half, `before` for the first one and `behind` for the second. The table's bits are `shift` places up
.macro SIDE value, edge, test, before, behind, wall, shift
	.local @no, @both, @yes, @second
	lda <half
	and #3 << shift
	beq @no
	cmp #3 << shift
	beq @both
	cmp #1 << shift
	bne @second
	lda <before
	cmp #EDGE - 3 * PIXEL
	bpl @no
	bra @both
@second:	lda <behind
	cmp #EDGE + 3 * PIXEL + 1
	bmi @no
@both:	lda <value
	cmp #edge
	test @yes
	bra @no
@yes:	lda #wall
	tsb <reach
@no:
.endmacro

; Tile T of the four: its class, and whether it is a wall
.macro CLASS_OF T
	.local @no, @weak
	lda <tiles + T
	and #$00FF
	beq @no
	tax
	lda f:shot_class,x
	and #$00FF
	beq @no
	bit #CLASS_SOLID
	beq @weak
	bit <through
	bne @weak
	pha
	lda #1 << T
	tsb <solid
	pla
@weak:	sep #$20
	.a8
	sta <classes + T
	rep #$20
	.a16
@no:
.endmacro

; shots_vs_map: the shots in shots_need meet the walls, or all of them when a tile has changed. Each one gets s_wait, so many steps until its next test
; In:      D = 0. Out: D = 0, shots_need = 0 but for those whose clock stands still.
; Changes: the place of a shot that a wall pushes, its marks, s_touch; a shot may end and a block may break.
shots_vs_map:
	lda a:tiles_changed		; a tile that appeared: nobody knows any more what is free
	beq @masks
	stz a:tiles_changed
	.repeat 4, W
	lda a:shots_used + 2 * W
	sta a:shots_need + 2 * W
	.endrepeat
@masks:
	lda #WL
	tcd
	.repeat 4, W
	lda a:shots_need + 2 * W
	beq :+
	stz a:shots_need + 2 * W
	ldx #SHOT_AT + W * 16 * SHOT_SIZE
	jsr some
:
	.endrepeat
	lda #0
	tcd
	rts

some:	; the shots of mask A, from the lowest on; X = address of its first one
	stx <base
@one:	sta <need
	and #$00FF
	beq @upper
	tay
	lda a:low_near - 1,y		; its number * 256
	and #$FF00
@shot:	lsr a
	lsr a
	adc <base
	tay
	jsr test
	lda <need
	dec a
	and <need			; without its lowest bit
	bne @one
	rts
@upper:	lda <need + 1
	and #$00FF
	tay
	lda a:low_near - 1,y
	and #$FF00
	ora #$0800
	bra @shot

.if STEPS <> 50
; Its clock stands still in this frame: it is tested in the next one
later:	ldx a:sh_word,y
	lda a:shots_need,x
	ora a:sh_bit,y
	sta a:shots_need,x
	rts
.endif
; No walls for this one: only the end of its life is waited for
only_life:
	lda #$7FFF
	jmp wait_for
nowhere:				; outside of the room there is nothing
	jmp outside
; test: shot Y against the walls: first what NEAR_MAP says about its tile, and only when something is near `full`. D = WL
test:
	lda a:sh_bits,y
	sta <bits
	.if STEPS <> 50
	and a:shots_still
	bne later			; its clock stands still: in the next frame
	lda <bits
	.endif
	bit #SHOT_NO_WALLS
	bne only_life
	lda a:sh_x + 1,y
	cmp map_right
	bcs nowhere
	lsr a
	lsr a
	lsr a
	lsr a
	lsr a
	sta <column
	lda a:sh_y + 1,y
	cmp map_bottom
	bcs nowhere
	lsr a
	lsr a
	lsr a
	lsr a
	and #$FFFE
	sta <row
	tax
	lda a:WINDOW_ROWS,x
	clc
	adc <column
	sta <index
	tax
	lda f:NEAR_MAP,x
	and #$00FF
	beq near			; NEAR_MIXED
	cmp #NEAR_FLOOR
	bcc open
	cmp #NEAR_WATER
	bcc floor
	cmp #NEAR_BLOCKS
	bcc water
	cmp #NEAR_CURRENT
	bcs current
near:	jmp full

; X = the row of shot Y's type in shot_data. Changes A
.macro TYPE_ROW
	lda a:sh_type,y
	xba
	lsr a
	lsr a
	lsr a
	tax
.endmacro
; A = distance in tiles from NEAR_MAP -> reach = so many half pixels are free around the tile. Changes A
.macro REACH_OF_A
	dec a
	xba
	lsr a
	lsr a
	lsr a
	sta <reach
.endmacro

floor:	; Blocks below, nothing above. The shot has to stay above them: that is all that is asked of y
	and #63
	REACH_OF_A
	lda a:sh_block_y + 1,y		; its lower edge from the row's beginning, rounded up
	and #$00FF
	sta <down
	lda a:sh_y + 1,y
	and #31
	sta <up
	eor #15				; 15 - up, for up to 15
	bit #16
	bne near
	sec
	sbc <down
	bcc near
	sta <down
	TYPE_ROW
	lda f:shot_data + SD_CROSS,x
	bne sideways
	lda a:sh_dir,y
	lsr a
	bne sideways
	bra level
current:				; a shot does not feel it
	and #NEAR_MOST - 1
	inc a
	bra open
water:	and #63
open:	; Nothing in all directions, up to A tiles
	REACH_OF_A
	TYPE_ROW
	lda f:shot_data + SD_CROSS,x
	bne all_ways			; most fly straight on, and never across that line
	lda a:sh_dir,y
	lsr a
	beq level
	lda a:sh_y + 1,y
	and #31
	bcc :+				; up
	eor #31
	clc
:	bra ahead
level:	lda a:sh_x + 1,y
	and #31
	bcs :+				; to the left
	eor #31
:	clc
ahead:	adc <reach
	sta FACTOR_1
	lda f:shot_data + SD_MAIN,x
	beq still
	sta FACTOR_2
	nop				; 5 cycles until it is there
	lda PRODUCT + 2
	inc a
	jmp wait_for
still:	lda #$7FFF
	jmp wait_for
all_ways:
	lda a:sh_y + 1,y
	and #31
	sta <up
	eor #31
	clc
	adc <reach
	sta <down
	lda <up
	clc
	adc <reach
	sta <up
sideways:
	lda a:sh_x + 1,y
	and #31
	sta <left
	eor #31
	clc
	adc <reach
	sta <right
	lda <left
	clc
	adc <reach
	sta <left

; How many steps are free? left, right, up, down = free distances in 1/2 pixel, rounded down
	lda #$7FFE
	sta <free
	lda f:shot_data + SD_EXTRA,x
	bpl @not_free
	jmp anywhere
@not_free:
	bit #SD_BOTH
	beq @along
	lda <left			; it can turn round
	cmp <right
	bcc @near_x
	lda <right
@near_x:
	sta <left
	sta <right
	lda <up
	cmp <down
	bcc @near_y
	lda <down
@near_y:
	sta <up
	sta <down
@along:	lda a:sh_dir,y			; along: only the side it flies to; across: the nearer one
	lsr a
	bne upright
	lda <right
	bcc :+
	lda <left
:	sta FACTOR_1
	lda f:shot_data + SD_MAIN,x
	beq across_x
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 2
	sta <free
across_x:
	lda f:shot_data + SD_CROSS,x
	beq count
	sta FACTOR_1
	lda <up
	cmp <down
	bcc :+
	lda <down
:	sta FACTOR_2
	bra second
upright:
	lda <down
	bcs :+
	lda <up
:	sta FACTOR_1
	lda f:shot_data + SD_MAIN,x
	beq across_y
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 2
	sta <free
across_y:
	lda f:shot_data + SD_CROSS,x
	beq count
	sta FACTOR_1
	lda <left
	cmp <right
	bcc :+
	lda <right
:	sta FACTOR_2
	bra second
; SD_FREE: it can fly in any direction: the nearer side in x and in y
anywhere:
	lda f:shot_data + SD_MAIN,x
	sta FACTOR_1
	lda <left
	cmp <right
	bcc :+
	lda <right
:	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 2
	sta <free
	lda f:shot_data + SD_CROSS,x
	sta FACTOR_1
	lda <up
	cmp <down
	bcc :+
	lda <down
:	sta FACTOR_2
second:
	nop
	nop
	lda PRODUCT + 2
	cmp <free
	bcs count
	sta <free
count:
	lda <free
	inc a
; wait_for: A = so many steps from now on until the walls have to be tested again, or the end of its life when that comes first: s_wait. Keeps X, Y
wait_for:
	sta <free
	lda a:sh_end,y
	sec
	sbc a:shot_clock
	inc a
	cmp <free
	bcc :+
	lda <free
:	sta a:sh_wait,y
	rts

outside:	; Left of the room or above it by less than a tile: the original divides towards 0, so it is in the first one
	lda a:sh_x + 1,y
	cmp #.loword(-32)
	bcs @first
	cmp map_right
	bcs @nothing
	lsr a
	lsr a
	lsr a
	lsr a
	lsr a
	bra @column
@first:	bne :+
	lda a:sh_x,y
	and #$00FF
	beq @nothing			; just -16 pixels
:	lda #0
@column:
	sta <column
	lda a:sh_y + 1,y
	cmp #.loword(-32)
	bcs @top
	cmp map_bottom
	bcs @nothing
	lsr a
	lsr a
	lsr a
	lsr a
	and #$FFFE
	bra @row
@top:	bne :+
	lda a:sh_y,y
	and #$00FF
	beq @nothing
:	lda #0
@row:	sta <row
	tax
	lda a:WINDOW_ROWS,x
	clc
	adc <column
	sta <index
	jmp full
@nothing:
	lda #1
	jmp wait_for

; ---- The whole test: four tiles in the original's order, then the blocks together
full:
	lda a:sh_x + 2,y		; from the middle of the first tile, which is where its number * 16 pixels is
	bmi @before_x
	lda a:sh_x,y
	and #CELL - 1
	bra @x_known
@before_x:
	lda a:sh_x,y
@x_known:
	sta <xr
	sta <x_was
	lda a:sh_y + 2,y
	bmi @before_y
	lda a:sh_y,y
	and #CELL - 1
	bra @y_known
@before_y:
	lda a:sh_y,y
@y_known:
	sta <yr
	sta <y_was
	ldx <index
	lda f:WALL_MAP,x
	sta <tiles
	txa
	clc
	adc map_pitch
	tax
	lda f:WALL_MAP,x
	sta <tiles + 2
	ora <tiles
	bne @some
@nothing:				; only things that shots don't meet
	lda #1
	jmp wait_for
@some:
	stz <solid
	stz <classes
	stz <classes + 2
	lda <bits			; a shot that goes on through blocks that it breaks: those are no walls for it
	and #SHOT_THROUGH
	beq :+
	lda #CLASS_BREAKS
:	sta <through
	.repeat 4, T
	CLASS_OF T
	.endrepeat
	lda <classes
	ora <classes + 2
	bne @meets
	jmp @nothing
@meets:
	lda a:sh_block_x,y
	sta <bx
	lda a:sh_block_y,y
	sta <by
	stz <touch
	stz <dead
	.repeat 4, T
	lda <classes + T
	and #$00FF & ~CLASS_SOLID
	beq :+
	ldx #2 * T
	jsr one_tile
	lda <dead
	bne tiles_done
:
	.endrepeat
tiles_done:
	lda <solid			; as they were before one of them broke
	beq all_done
	jsr blocks
all_done:
	lda <dead
	beq @lives
	jmp shot_unlink
@lives:
	lda <touch
	bne @touches
	jmp @wait
@touches:
	sta a:sh_touch,y
	lda <xr
	sec
	sbc <x_was
	beq @y
	tax
	EXTEND_ADD sh_x
	lda a:sh_x + 1,y
	eor a:sh_cell_x,y
	and #$FFC0
	beq @column
	txa
	jsr still_noted
	jsr unmark
	jsr marks_again
	bra @y
@column:				; the same one: its marks are right where it is now, too. But the walk noted only objects within SHOT_REACH in x of where it was
	txa
	bpl @way
	eor #$FFFF
	inc a
@way:	clc
	adc a:sh_enemy_x,y
	ldx wide_objects
	bne @broad
	cmp #NARROW_HOLDS * PIXEL + 1
	bra @asked
@broad:	cmp #BROAD_HOLDS * PIXEL + 1
@asked:	bcc @y
	stz a:shots_few
@y:	lda <yr
	sec
	sbc <y_was
	beq @wait
	EXTEND_ADD sh_y
	lda a:sh_y + 1,y
	eor a:sh_cell_y,y
	and #$FFC0
	beq @wait			; the same row: nobody is noted by his distance in y
	lda <yr
	sec
	sbc <y_was
	jsr still_noted
	jsr unmark
	jsr marks_again
@wait:	lda #1
	jmp wait_for

; A shot that a wall pushes, still in its column of the marks: with half of its box it may go so far
WIDEST		= 24			; half of the widest object that is not vast, in pixels
BROAD_HOLDS	= SHOT_REACH / MID - WIDEST
NARROW_HOLDS	= SHOT_REACH / MID - NARROW_X

; still_noted: a shot goes A further, into another column or row. The engine's walk has noted the objects near to where it was (near_list): are those still all that it can touch? Yes
; in a room without broad objects, when it is not far. Keeps X, Y. Changes A.
PUSH_HOLDS	= 8			; pixels
.assert (NARROW_X + 16 + PUSH_HOLDS) * MID <= SHOT_REACH && NARROW_Y + 8 + PUSH_HOLDS <= 32, error	; 16: half of the widest shot, 8: of those that mark only the cells beside their own
still_noted:
	clc
	adc #PUSH_HOLDS * PIXEL
	cmp #2 * PUSH_HOLDS * PIXEL + 1
	bcs @unknown
	lda wide_objects
	beq @kept
@unknown:
	stz a:shots_few
@kept:	rts

; one_tile: tile X / 2 of the four, A = its class without CLASS_SOLID: a slope, a block or something that breaks. Out: touch, dead; yr when a slope
; pushes the shot. Keeps Y
one_tile:
	sta <half			; the class
	stx <line
	lda <xr
	sec
	sbc a:tile_x,x
	sta <xt
	lda <yr
	sec
	sbc a:tile_y,x
	sta <yt
	lda <half
	and #CLASS_SLOPE
	bne slope
	jmp block

; A slope: a line of half steepness. The shot counts as 2 pixels high and as a point in x
slope:
	lda <half
	and #7
	asl a
	tax				; 2 * its number
	lda <xt
	bpl :+
	NEGATE
:	cmp #EDGE
	bcs @no
	lda <xt
	cpx #2 * 4			; $54 begins a pixel later
	bne :+
	cmp #.loword(-EDGE + 1 * PIXEL + 1)
	bmi @no
:	; half the way, rounded towards 0
	cmp #$8000
	bcc :+
	inc a
	cmp #$8000
:	ror a
	cpx #2 * 2
	bcc @minus			; $50, $51, $56, $57 fall to the left
	cpx #2 * 6
	bcs @minus
	bra :+
@minus:	NEGATE
:	clc
	adc a:slope_y,x			; where it ends or stops the shot
	sta <half
	cpx #2 * 4
	bcs @floor
	; A ceiling: not further than 10 pixels above the middle, and above the line
	lda <yt
	cmp #.loword(-EDGE - 2 * PIXEL + 1)
	bmi @no
	sec
	sbc <half
	bpl @no
	bra @yes
@floor:	lda <half
	sec
	sbc <yt
	bpl @no
	lda <yt
	cmp #EDGE + 2 * PIXEL
	bpl @no
@yes:
	phx
	lda <bits
	and #SHOT_STOPPED
	beq @hit
	ldx <line
	lda <half
	clc
	adc a:tile_y,x
	sta <yr
	bra @touch
@hit:	jsr wall_hit
@touch:	plx
	lda a:slope_touch,x
	tsb <touch
@no:	rts

; A block or what else breaks: does the shot's box reach into it?
block:
	lda <xt
	bpl :+
	NEGATE
:	sec
	sbc <bx
	bmi :+
	cmp #EDGE
	bcs @no
:	lda <yt
	bpl :+
	NEGATE
:	sec
	sbc <by
	bmi :+
	cmp #EDGE
	bcs @no
:	lda #WALL_BLOCK
	tsb <touch
	lda <half
	and #CLASS_BREAKS
	beq @no
	lda <bits
	and #SHOT_ENDS | SHOT_THROUGH
	bne break
@no:	rts

; The block breaks: smoke where the shot is, a sound, four clouds from the middle of the tile, and the next lower tile number in its place. A =
; SHOT_ENDS, SHOT_THROUGH of the shot
break:
	and #SHOT_THROUGH
	bne @shot_seen
	inc <dead
@shot_seen:
	jsr at_shot
	lda <yr				; a slope may have moved it just now
	sec
	sbc <y_was
	beq @smoke
	bmi @upwards
	clc
	adc new_y
	sta new_y
	bcc @smoke
	inc new_y + 2
	bra @smoke
@upwards:
	clc
	adc new_y
	sta new_y
	bcs @smoke
	dec new_y + 2
@smoke:	lda #EFFECT_STOP
	ldx #0
	jsr effect_new
	lda #SOUND_BREAK
	jsr sound_of_shot
	phy
	; Its column and row from the index: the row's beginning is known from the shot's own row
	lda <line
	and #2
	lsr a				; 0 or 1
	clc
	adc <column
	sta <half
	lda <line
	and #4
	lsr a
	lsr a
	asl a				; <row is 2 * the row
	adc <row
	lsr a
	sta <line
	lda <half
	TILE_PLACE new_x
	lda <line
	TILE_PLACE new_y
	lda #DIR_LEFT
	sta new_dir
	stz new_parent
	lda #4
	sta <clouds
@cloud:	ldx #.loword(-512)
	ldy #512
	jsr random_between
	sta new_yspeed
	ldx #.loword(-512)
	ldy #512
	jsr random_between
	sta new_xspeed
	ldy #FIRST_FREE_PLACE
	lda #TYPE_CLOUD
	jsr create_object
	dec <clouds
	bne @cloud
	; The next block number
	lda <line
	sta FACTOR_1
	lda map_width
	sta FACTOR_2
	nop
	lda <half
	clc
	adc PRODUCT
	tax
	lda f:BLOCK_MAP,x
	dec a
	and #$00FF
	ldx <half
	ldy <line
	jsr set_tile
	stz a:tiles_changed		; more room for all shots: nothing to void
	ply
	rts

; wall_hit: the original's shot_hits_wall (0x402F50): it ends, with the picture and the sound of a wall. The Spur's (37 to 39)
; have a second picture in place of the sound. Out: dead. Keeps Y
wall_hit:
	jsr at_shot
	lda a:sh_type,y
	cmp #37
	bcc @sound
	cmp #40
	bcs @sound
	lda #EFFECT_STOP
	ldx #1
	jsr effect_new
	bra :+
@sound:	lda #SOUND_WALL
	jsr sound_of_shot
:	inc <dead
	lda #EFFECT_STOP
	ldx #2
	jmp effect_new

; at_shot: new_x, new_y = where shot Y is. Keeps X, Y
at_shot:
	lda a:sh_x,y
	sta new_x
	lda a:sh_x + 2,y
	sta new_x + 2
	lda a:sh_y,y
	sta new_y
	lda a:sh_y + 2,y
	sta new_y + 2
	rts

; sound_of_shot: sound A. Keeps Y
sound_of_shot:
	phy
	jsr sound_new
	ply
	rts

; blocks: the solid ones of the four together (0x402B30): in `solid`, not 0. They stop the shot (SHOT_STOPPED) at their edge, or they end it.
; A wall that is only half as high as the shot's place counts from 3 pixels on.
blocks:
	stz <reach			; the sides that it touches
	lda <xr
	sec
	sbc <bx
	sta <left
	lda <xr
	clc
	adc <bx
	sta <right
	lda <yr
	sec
	sbc <by
	sta <up
	lda <yr
	clc
	adc <by
	sta <down
	lda <solid
	asl a
	tax
	lda a:block_sides,x		; for each side 2 bits: 1 = the first of its two tiles, 2 = the second
	sta <half
	; left: tiles 1 and 3
	SIDE left, EDGE, bmi, up, down, WALL_LEFT, 0
	SIDE right, EDGE + 1, bpl, up, down, WALL_RIGHT, 2
	SIDE up, EDGE, bmi, left, right, WALL_UP, 4
	SIDE down, EDGE + 1, bpl, left, right, WALL_DOWN, 6
	lda <reach
	tsb <touch
	tax
	beq @out
	lda <bits
	and #SHOT_STOPPED
	bne @stop
	jmp wall_hit
@stop:	txa
	lsr a				; WALL_LEFT
	bcc @not_left
	lda #EDGE
	clc
	adc <bx
	sta <xr
	rts
@not_left:
	bit #WALL_RIGHT >> 1
	beq @not_right
	lda #EDGE
	sec
	sbc <bx
	sta <xr
	rts
@not_right:
	bit #WALL_UP >> 1
	beq @not_up
	lda #EDGE
	clc
	adc <by
	sta <yr
	rts
@not_up:
	lda #EDGE
	sec
	sbc <by
	sta <yr
@out:	rts

.segment "NEAR_DATA"
; Where each of the four stands, from the first one on
tile_x:	.word 0, CELL, 0, CELL
tile_y:	.word 0, 0, CELL, CELL
; $50 to $57: height of the line in the middle of the tile, less or more by the 2 pixels of the shot
slope_y:
	.word 4 * PIXEL + 2 * PIXEL, .loword(-4 * PIXEL + 2 * PIXEL), .loword(-4 * PIXEL + 2 * PIXEL), 4 * PIXEL + 2 * PIXEL
	.word .loword(-4 * PIXEL - 2 * PIXEL), 4 * PIXEL - 2 * PIXEL, 4 * PIXEL - 2 * PIXEL, .loword(-4 * PIXEL - 2 * PIXEL)
; What a shot that touches them gets in s_touch: the original's bits
slope_touch:
	.word $82, $82, $42, $42, $28, $28, $18, $18
; Tiles that are walls (1 upper left, 2 upper right, 4 lower left, 8 lower right) -> which of them stand on the left (bits 0, 1: the upper,
; the lower one), right (2, 3), above (4, 5: the left, the right one), below (6, 7)
block_sides:
.repeat 16, N
	.word (N & 1) | ((N & 4) >> 1) | ((N & 2) << 1) | (N & 8) | ((N & 1) << 4) | ((N & 2) << 4) | ((N & 4) << 4) | ((N & 8) << 4)
.endrepeat

.segment "ENGINE_DATA"
; What a tile's attribute is for a shot
shot_class:
.repeat 256, N
	.if N = 65 || N = 97
	.byte CLASS_SOLID | CLASS_BLOCK
	.elseif N = 67
	.byte CLASS_SOLID | CLASS_BLOCK | CLASS_BREAKS
	.elseif N = 68 || N = 100
	.byte CLASS_BLOCK
	.elseif (N >= $50 && N <= $57) || (N >= $70 && N <= $77)
	.byte CLASS_SLOPE | (N & 7)
	.else
	.byte 0
	.endif
.endrepeat
	.byte 0
