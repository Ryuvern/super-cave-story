; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; A part of a boss that is a picture of sprites. The drawing's own loop makes the sprites (src/sprites/loop.inc), told to draw this one part:
; it gets the place that draw_boss has worked out. Afterwards the sprites get the priority that the order of drawing asks for, since layer 2 may be in
; front of them or behind them.
; Priorities, front to back: sprites 3, the level's solid blocks, layer 2 high, sprites 2, decoration, layer 2 low, sprites 1. Where the room is layer
; 2 and the boss layer 1 ("under" in looks.txt): sprites 3, solid blocks, sprites 2, the boss (low), decoration, sprites 1. Then nothing of the
; boss is high; only what stands on the edge of the floor in Ballos' room is, and lifts sprites (room_strips of body.s). All: SA-1, A16, X16,
; D = $3000, DB = $41, where the parts are, unless a head says otherwise. "A place as S has it" is an entry of the table of sprites as the drawing's stack
; pointer counts it: one byte below the entry, in the window (IN_WINDOW).
.p816
.smart -
.include "platform.inc"
.include "drawing.inc"
.import boss_pictures, layer_free, free_strips, send, cut_wanted
.import up_left, up_next
.import view_x : abs, view_y : abs
.import d_sx : far, d_gy : far, d_at : far, d_bits : far, d_usual : far, d_half : far, d_left : far, d_group : far	; the drawing's page (src/join/draw_names.s)
.import one_known : far, sprites_part : far, sprites_spare : far
.export boss_picture, boss_colours, boss_front : far

T		= ^boss_pictures << 16
DRAWING_PAGE	= $3600			; DRAW_D of draw.inc
.export picture_says_page : far = DRAWING_PAGE		; src/join/agree.s holds it against draw.inc
IN_WINDOW	= $6000 - PACKET_A	; from a packet's place in bank $40 to the one in the window
HIDDEN_Y	= $F0
BITS		= $600000		; bank $40 as two bits for each byte
PRIORITY	= $3000			; of a tile word
IN_FRONT_OF_ALL	= $3000
IN_THE_MIDDLE	= $2000
BEHIND_LOW	= $1000
PART_HANDLE	= $F000			; + the part's offset: as the drawing sees it, from bank $40 on

.segment "BOSSDRAW"
.a16
.i16

; First where all of its sprites lie, as columns and lines of the screen: a part that is not on it needs nothing more, and one that lies wholly
; in what is on layer 2, or wholly beside it, needs no question for each sprite.
p_left		= bt_4			; the first column, the one behind the last, the same for the lines
p_right		= bt_5
p_top		= bt_6
p_bottom	= bt_7
; What has to be done to the sprites afterwards
BEHIND_ALL	= 1			; priority 1
BEHIND_EACH	= 2			; ... those that meet the body's box
LIFT_ALL	= 4			; priority 3
LIFT_EACH	= 8			; ... those that meet what is high on layer 2
SPARE_NEAR	= 16			; pixels from the edge of the screen: Monster X and the camera need four frames for them
FREE_WIDE	= 72			; the widest picture that layer 2 shows beside a body
; boss_gone: nothing of part Y is on the screen
boss_gone:
	lda #0				; the loader may take its slot, and when it comes back it has to ask
	sta a:PART_AT + part_shows,y
	sta a:PART_AT + part_row,y
	rts
; boss_picture: the picture bd_look of the part bd_part, with the corner of its view box at bd_x, bd_y: its sprites, behind those that the table has
; already, or the lines of it that layer 2 shows instead, and the priority that the order of the parts asks for.
; In: X = bd_part. Changes A, X, Y, the scratch words bt_0 to bt_7, bd_look (as bd_free). 145 cycles and the drawing's own while nothing is on layer 2.
boss_picture:
	txy
	lda <bd_look
	and #LOOK_PICTURE
	.repeat PICTURE_SHIFT
	asl a
	.endrepeat
	adc a:bl_pictures
	tax
	lda f:T + PICTURE_X0,x
	clc
	adc <bd_x
	sta <p_left
	sec
	sbc #SCREEN_W
	bpl boss_gone
	lda f:T + PICTURE_X1,x
	clc
	adc <bd_x
	bmi boss_gone
	beq boss_gone
	sta <p_right
	lda f:T + PICTURE_Y0,x
	clc
	adc <bd_y
	sta <p_top
	sec
	sbc #SCREEN_H
	bpl boss_gone
	lda f:T + PICTURE_Y1,x
	clc
	adc <bd_y
	bmi boss_gone
	beq boss_gone
	sta <p_bottom
	lda a:bl_behind
	ora a:bl_high
	beq :+
	jsr what_after			; keeps X, Y
:	pha
	; Its middle, in pixels from the drawing's zone
	lda a:PART_AT + part_dir,y
	cmp #1				; DIR_LEFT
	bne @right
	lda f:T + PICTURE_LEFT,x
	beq @none
	sta a:PART_AT + part_pic,y
	lda f:T + PICTURE_X + 1,x
	bra :+
@right:	lda f:T + PICTURE_RIGHT,x
	beq @none
	sta a:PART_AT + part_pic,y
	lda f:T + PICTURE_X,x
:	and #$00FF
	clc
	adc <bd_x
	sec
	sbc #16
	sta f:d_sx
	lda f:T + PICTURE_Y,x		; and PICTURE_FREE, most often 0
	cmp #$0100
	bcs @special
	stz <bd_free
@y:	clc
	adc <bd_y
	clc
	adc #16
	sta f:d_gy
	lda <bd_free
	bne @free
@sprites:
	lda f:d_at
	pha
	jsr one_object
	pla
	sta <bt_7			; behind its sprites
	lda <bd_free
	bne @hide
@after:	pla
	bne @more
	rts
@none:	pla
	rts
@special:
	xba
	and #$00FF
	sta <bd_free
	bit #PICTURE_COMES
	bne @comes
@special_2:
	cmp #PICTURE_FLASH
	bcc :+
	and #PICTURE_FLASH - 1
	sta <bd_free
	lda #1
	sta a:bl_flash
:	lda f:T + PICTURE_Y,x
	and #$00FF
	bra @y
@comes:	and #.loword(~PICTURE_COMES)
	sta <bd_free
	and #PICTURE_FLASH - 1
	sta a:bl_number
	beq @asks
	phx				; layer 2 comes before the loader: all copies of a kind share one slot, and one that needs no sprites must not
	jsr layer_free			; keep it from another one that has another picture
	plx
	ldy <bd_part
	bcc :+
	jmp @layers
:	lda a:bl_to
	bne @asks
	lda <bd_free			; none of its lines is
	and #PICTURE_FLASH
	sta <bd_free
@asks:	jmp @slot
@free:	sta a:bl_number
	jsr layer_free			; A = its number
	bcs @none			; all of it is on layer 2
	lda a:bl_to
	bne :+
	stz <bd_free			; nothing is
:	lda 1,s
	bit #BEHIND_ALL | BEHIND_EACH
	beq :+
	jsr cut_wanted
:	ldy <bd_part
	jmp @sprites
@hide:	jsr hide_lines			; what layer 2 shows already
	pla
	beq :+
	bcs :+				; none of its own is left
	jsr @more
:	jmp free_strips			; the next ones meet what layer 2 shows of this one, but not its own sprites

	; What the order of drawing asks for: first what is behind a low body, then what is in front of something high that came before it
@more:	lsr a
	bcs @behind_all			; behind the body, so in front of nothing
	lsr a
	bcs @behind_each
@lifts:	lsr a
	bcs @lift_all
@lift_each:
	lda f:d_at
	tax
	lda <bt_7
	jmp lift
@behind_each:
	pha
	jsr behind
	pla
	bne @lift_each			; not lift_all: those that are behind stay there
	rts
@lift_all:
	lda f:d_at
	tax
	clc
:	lda f:$400000 - IN_WINDOW + 1 + 2,x
	ora #IN_FRONT_OF_ALL
	sta f:$400000 - IN_WINDOW + 1 + 2,x
	txa
	adc #4
	tax
	cpx <bt_7
	bcc :-
	rts
@behind_all:
	lda f:d_at
	tax
	bra @behind_test
@behind_one:
	jsr goes_behind
	inx
	inx
	inx
	inx
@behind_test:
	cpx <bt_7
	bcc @behind_one
	rts

; Its tiles come and go in this room (PICTURE_COMES). They are there for this part already, or a part that was drawn before has them in the slot that
; both share; else the loader is asked. X = its row in the pictures, Y = the part
@slot:	phx
	lda a:PART_AT + part_pic,y
	cmp a:PART_AT + part_row,y
	bne @other
	sty a:bl_lender
	tax
	lda f:T + COMES_PICTURE,x
	sta a:PART_AT + part_pic,y
@have:	plx
	lda <bd_free
	cmp #PICTURE_FLASH
	bcc :+
	and #PICTURE_FLASH - 1
	sta <bd_free
	lda #1
	sta a:bl_flash
:	lda f:T + PICTURE_Y,x
	and #$00FF
	clc
	adc <bd_y
	clc
	adc #16
	sta f:d_gy
	lda 1,s				; as at @free: is decoration there? Only now, because without its tiles nothing of it is drawn
	bit #BEHIND_ALL | BEHIND_EACH
	beq :+
	lda a:bl_number
	beq :+
	jsr cut_wanted
	ldy <bd_part
:	jmp @sprites
@other:	ldx a:bl_lender			; all copies show what is in one slot: once its owner has said in this drawing what that is, the others need no answer of the loader
	beq @ask
	cmp a:PART_AT + part_row,x
	bne @ask
	lda a:PART_AT + part_row,y
	cmp #ROW_LENT			; it has no slot of its own, and got none when it asked last
	bne @ask
	lda a:PART_AT + part_pic,x
	sta a:PART_AT + part_pic,y
	lda a:PART_AT + part_tile,x
	sta a:PART_AT + part_tile,y
@back:	jmp @have
@ask:	phy
	tya
	clc
	adc #PART_HANDLE
	tay
	jsl sprites_part		; it has scratch words of its own from bt_0 on
	ply
	bcc @back
	plx
	pla
	lda <bd_free			; the loader has nothing yet. Does layer 2 show some of its lines?
	and #PICTURE_FLASH - 1
	bne :+
	rts
:	lda f:d_at
	sta <bt_7
	jmp free_strips

@layers:	; All of it is on layer 2: no sprites. When it comes to the edge of the screen it may leave the layer, and then its tiles have to be there: so near
	; the edge it has them sent, for as long as nobody else needs their place
	pla
	lda <bd_x
	sec
	sbc #SPARE_NEAR
	cmp #SCREEN_W - FREE_WIDE - 2 * SPARE_NEAR
	bcc @far
	lda a:PART_AT + part_pic,y
	ora #SPARE
	cmp a:PART_AT + part_row,y
	beq @far
	ldx a:bl_lender			; a part drawn before this one has them in sprite memory already: nothing to ask for
	beq :+
	dec a
	.assert SPARE = 1, error, "dec a"
	cmp a:PART_AT + part_row,x
	beq @far
:	tya
	clc
	adc #PART_HANDLE
	tay
	jsl sprites_spare
	rts
@far:	lda a:PART_AT + part_row,y	; has it the slot? Then only for as long as nobody else needs it
	cmp #ROW_LENT + 1
	bcc @not_its
	ora #SPARE
	sta a:PART_AT + part_row,y
	rts
@not_its:
	lda #0
	sta a:PART_AT + part_row,y
	sta a:PART_AT + part_shows,y
	rts

; goes_behind: the sprite at the place X, as S has it, is behind the body. Any DB. Keeps X, Y. Changes A
goes_behind:
	lda f:$400000 - IN_WINDOW + 1 + 2,x
	and #.loword(~PRIORITY)		; it may be there already
	ora #BEHIND_LOW
	sta f:$400000 - IN_WINDOW + 1 + 2,x
	lda f:$400000 - IN_WINDOW + 1 + PKT_LINES,x	; hardly anything of it is seen, so it gives way right behind the effects when a line has too many
	and #.loword(~(WHO_CLASS | WHO_HALF))
	ora f:$410000 + bl_hides
	sta f:$400000 - IN_WINDOW + 1 + PKT_LINES,x
	rts

; what_after: what has to be done to the sprites of a part that covers p_left to p_bottom. Out: A = BEHIND_... + LIFT_..., 0 = nothing.
; Keeps X, Y. Changes bt_0 to bt_3
what_after:
	stz <bt_3
	; A low body: before its turn all parts are behind it, where they meet its box
	lda a:bl_behind
	beq @lift
	lda <p_left			; beside it?
	sec
	sbc a:bl_box + 2
	bpl @lift
	lda a:bl_box
	sec
	sbc <p_right
	bpl @lift
	lda <p_top
	sec
	sbc a:bl_box + 6
	bpl @lift
	lda a:bl_box + 4
	sec
	sbc <p_bottom
	bpl @lift
	lda #BEHIND_EACH		; wholly in it?
	sta <bt_3
	lda <p_left
	sec
	sbc a:bl_box
	bmi @lift
	lda a:bl_box + 2
	sec
	sbc <p_right
	bmi @lift
	lda <p_top
	sec
	sbc a:bl_box + 4
	bmi @lift
	lda a:bl_box + 6
	sec
	sbc <p_bottom
	bmi @lift
	lda #BEHIND_ALL
	rts
	; Something high: the strips of its lines say from where to where it reaches
@lift:	lda a:bl_high
	beq @out
	phy
	lda <p_left			; both edges and the lines, on the screen
	bpl :+
	lda #0
:	sta <bt_0
	lda <p_right
	dec a
	cmp #SCREEN_W
	bcc :+
	lda #SCREEN_W - 1
:	sta <bt_1
	lda <p_bottom
	dec a
	cmp #SCREEN_H
	bcc :+
	lda #SCREEN_H - 1
:	lsr a
	lsr a
	and #$FFFE
	sta <bt_2			; 2 * the last strip
	lda <p_top
	bpl :+
	lda #0
:	lsr a
	lsr a
	and #$FFFE
	tay
	sep #$20
	.a8
	lda <bt_1			; the first one
	cmp a:bl_strips,y
	bcc @beside
	lda a:bl_strips + 1,y
	cmp <bt_0
	bcc @beside
	bra @wholly
@all:	iny
	iny
@wholly:				; so far each of them reaches from edge to edge
	lda <bt_0
	cmp a:bl_strips,y
	bcc @each
	lda a:bl_strips + 1,y
	cmp <bt_1
	bcc @each
	cpy <bt_2
	bcc @all
	lda #LIFT_ALL
	bra @say
@next:	iny
	iny
	lda <bt_1
	cmp a:bl_strips,y
	bcc @beside
	lda a:bl_strips + 1,y
	cmp <bt_0
	bcs @each
@beside:				; so far none of them meets it
	cpy <bt_2
	bcc @next
	rep #$20
	.a16
	ply
@out:	lda <bt_3
	rts
	.a8
@each:	lda #LIFT_EACH
@say:	tsb <bt_3
	rep #$20
	.a16
	ply
	lda <bt_3
	rts

; one_object: the part Y, as an offset, through the loop that draws the room's objects, at d_sx, d_gy: its sprites go into the table from d_at on.
; Changes A, X, Y, the drawing's page
one_object:
	tya
	clc
	adc #PART_HANDLE
	tay
	pea DRAWING_PAGE
	pld
	jsl one_known
	pea $3000
	pld
nobody_behind:
	rts

; behind: the part's sprites that meet the body's box go behind it. The others stay in front of the decoration. 30 cycles for a sprite that is above or
; below the box, about 55 for one beside it, 125 for one that goes behind. The size of a sprite is asked only where it decides. Changes A, X, bl_over,
; bt_0 to bt_2, bt_5, bt_6
behind:
	lda a:bl_box + 4		; lines as in bl_top and bl_end
	inc a
	xba
	sta <bt_0
	lda a:bl_box + 6
	clc
	adc #16
	xba
	sta <bt_1
	lda a:bl_box + 2		; 0 = all of his low tiles are left of the screen (low_columns): a sprite that hangs over that edge does not meet them
	beq nobody_behind
	sta <bt_6
	lda a:bl_box			; the first place on the screen that is right of its left edge
	bpl :+
	lda #0
:	inc a
	sta <bt_2
	lda f:d_at
	tax
	clc
	bra @test
@one:	lda f:$400000 - IN_WINDOW + 1,x
	adc #16 << 8			; carry is clear. As in lift
	cmp <bt_0
	bcc @next
	cmp <bt_1
	bcs @clear
	and #$00FF
	cmp #$0100 - 15
	bcs @edge			; it may begin left of the screen
@x:	cmp <bt_6
	bcs @clear			; right of it
	adc #8
	cmp <bt_2
	bcc @far			; left of it, if it is a small one
@meets:	lda f:$400000 - IN_WINDOW + 1 + 2,x	; as goes_behind
	and #.loword(~PRIORITY)
	ora #BEHIND_LOW
	sta f:$400000 - IN_WINDOW + 1 + 2,x
	lda f:$400000 - IN_WINDOW + 1 + PKT_LINES,x
	and #.loword(~(WHO_CLASS | WHO_HALF))
	ora f:$410000 + bl_hides
	sta f:$400000 - IN_WINDOW + 1 + PKT_LINES,x
	lda f:$400000 - IN_WINDOW + 1,x	; from where to where they reach: the room's picture must not cover them there (body.s, shared_tables)
	clc
	adc #16 << 8
	cmp a:bl_over
	bcs :+
	sta a:bl_over
:	cmp a:bl_over + 2
	bcc @clear
	sta a:bl_over + 2
@clear:	clc
@next:	inx
	inx
	inx
	inx
@test:	cpx <bt_7
	bcc @one
	rts
@far:	adc #8				; carry is clear
	cmp <bt_2
	bcc @next			; also if it is a large one
	jsr size_of
	cmp #16
	beq @meets
	bra @clear
@edge:	sta <bt_5
	jsr size_of
	bcs @left
	lda <bt_5			; it is at the right edge
	clc
	bra @x
@left:	adc <bt_5			; carry is set: size + place + 256 + 1
	sec
	sbc #$0101
	bmi @clear			; it ends before the screen
	cmp <bt_2
	bcs @meets
	bra @next

; boss_colours: the colours of the boss's sprites. A room has more sprites than its palettes have colours for: those of the boss come with his
; first picture, instead of others that are not there with him, and the room's come back when he is dead or has not been seen for a while. A
; flash is a third set. In: X = bl_sets, DB = $41. Changes A, X, Y. While they stay 45 cycles.
boss_colours:
	lda f:d_at
	cmp a:bl_first
	bne @seen
	lda a:bl_bands
	bne @seen
	lda a:PART_AT + part_type	; part 0: is he alive?
	beq @wanted
	lda a:bl_wait
	beq @wanted
	dec a:bl_wait
	lda a:bl_colours		; the colours of a hit go at once: his shots, which are the room's, would have them
	cmp #COLOURS_FLASH
	beq :+
	rts
:	lda #COLOURS_BOSS
	bra @wanted
@seen:	lda #COLOURS_STAY
	sta a:bl_wait
	lda a:bl_flash
	inc a
	stz a:bl_flash
	.assert COLOURS_ROOM = 0 .and COLOURS_BOSS = 1 .and COLOURS_FLASH = 2, error, "boss_colours"
@wanted:
	cmp a:bl_colours
	bne :+
	rts
:	sta <bt_0
	lda f:T + SETS_COST,x
	cmp <up_left
	bcs @late
	lda <up_next
	sec
	sbc <pkt_base
	cmp f:T + SETS_LAST,x
	bcs @late
	lda f:T + SETS_COUNT,x
	sta <bt_1
	lda #T >> 16
	sta <up_bank
@job:	lda f:T + SETS_JOBS + 4,x
	sta <up_size
	lda f:T + SETS_JOBS + 2,x
	sta <up_dest
	lda f:T + SETS_JOBS,x
	ldy <bt_0
	beq @have
:	clc
	adc <up_size
	dey
	bne :-
@have:	sta <up_src
	phx
	lda #UP_CGRAM
	jsr send
	pla
	clc
	adc #6
	tax
	dec <bt_1
	bne @job
	lda <bt_0
	sta a:bl_colours
	rts
@late:	inc a:bl_late			; the old ones stay for this frame
	rts

; hide_lines: the part's sprites that lie wholly between the lines bl_from and bl_to: layer 2 shows them. Their places in the table are given back, and
; those of the ones that the edge of the screen hides, and the others move together. In: d_at up to bt_7 are the part's; the table grows downwards.
; Out: d_at is behind those that stay; carry set = none is left. Changes A, X, bt_0 to bt_6
ENTRY_FAR	= $400000 - IN_WINDOW + 1
hide_lines:
	lda a:bl_from			; from here on y is 16 more, so that one above the screen comes before all others
	clc
	adc #16
	bpl :+
	lda #0
:	xba
	sta <bt_0			; the first line that layer 2 shows
	lda a:bl_to
	cmp #SCREEN_H + 1
	lda #$FFFF			; beyond the screen: all that begin below bt_0
	bcs :+
	lda a:bl_to
	inc a
	xba
:	sta <bt_1			; behind the last line at which a large one can begin
	bcs :+
	adc #8 << 8			; carry is clear
:	sta <bt_2			; ... a small one
	lda f:d_at
	sta <bt_6
	ldx <bt_7
	stx <bt_5			; from here on they stay
	bra @test
@one:	dex
	dex
	dex
	dex
	lda f:ENTRY_FAR,x
	clc
	adc #16 << 8
	beq @test			; hidden by the screen's edge already: HIDDEN_Y is 240, and x is 0
	cmp <bt_0
	bcc @keep
	cmp <bt_1
	bcc @test
	cmp <bt_2
	bcs @keep
	jsr size_of
	cmp #8
	beq @test
@keep:	lda <bt_5
	sec
	sbc #4
	sta <bt_5
	cpx <bt_5
	bne @move
@test:	cpx <bt_6
	bne @one
	cpx <bt_5
	beq @done			; nothing comes back
	lda #HIDDEN_Y << 8		; free again: hidden, and of the usual size, as the next picture expects them
:	sta f:ENTRY_FAR,x
	inx
	inx
	inx
	inx
	cpx <bt_5
	bne :-
	txa
	sta f:d_at
	lsr a
	lsr a
	adc f:d_bits			; carry is set
	sta <bt_1
	lda <bt_6
	lsr a
	lsr a
	adc f:d_bits
	tax
	sep #$20
	.a8
	lda f:d_usual
:	sta f:BITS,x
	inx
	cpx <bt_1
	bne :-
	rep #$20
	.a16
	lda f:d_half			; the places are shared out: this half of its class has them again
	lsr a
	bcc @done
	lda f:d_group
	tax
	lda <bt_5
	sec
	sbc <bt_6
	clc
	adc f:d_left,x
	sta f:d_left,x
@done:	lda f:d_at
	cmp <bt_7			; carry
	rts
; The entry X stays: it moves to the place bt_5, with its word for the line manager and its two bits in the upper table
@move:	stx <bt_4
	lda f:ENTRY_FAR + PKT_LINES,x
	pha
	lda f:ENTRY_FAR + 2,x
	pha
	lda f:ENTRY_FAR,x
	ldx <bt_5
	sta f:ENTRY_FAR,x
	pla
	sta f:ENTRY_FAR + 2,x
	pla
	sta f:ENTRY_FAR + PKT_LINES,x
	lda <bt_4			; and the two bits
	lsr a
	lsr a
	adc f:d_bits			; carry is set
	tax
	sep #$20			; the FXPak has no words in the bit map view (src/join/fxpak_places.py)
	.a8
	lda f:BITS,x
	sta <bt_3
	rep #$20
	.a16
	lda <bt_5
	lsr a
	lsr a
	adc f:d_bits			; carry is set
	tax
	sep #$20
	.a8
	lda <bt_3
	sta f:BITS,x
	rep #$20
	.a16
	ldx <bt_4
	jmp @test

; size_of: A = 8 or 16, the size of the sprite whose place in the table is X (as S has it); carry = its ninth bit of x. Keeps X. 41 cycles
size_of:
	phx
	txa
	lsr a
	lsr a				; carry is set: S is at the byte below an entry
	.assert (IN_WINDOW - 1) & 3 = 3 .and PACKET_A & 3 = 0 .and PACKET_B & 3 = 0, error, "size_of"
	adc f:d_bits
	tax
	lda f:BITS,x
	and #3				; the upper byte is the next entry; on the FXPak Pro it is rubbish
	plx
	lsr a				; carry = ninth bit
	bne :+
	lda #8
	rts
:	lda #16
	rts

; lift: the sprites from X up to A (places as S has them) get priority 3 where they meet what is high on layer 2 (bl_strips), if they have 2.
; Priority 3 is in front of the level's solid blocks, too, so one that a block hides for the most part keeps 2: its middle is on a block that is
; drawn in front of things. Quote and what he carries are in front in any case.
; One that lies wholly in the box where no such block is (bl_clear) gets 3 without a question: nothing else is between 2 and 3.
; DB = $41, D = the drawing's. 26 cycles for one that is far from there in y, 73 for one in the box, about 230 for one beside it. Changes A, X, Y, bt_0
; to bt_7, bd_look, bd_y.
LIFTED	= $400000 - IN_WINDOW + 1		; its entry in the table, with a place as S has it. DB is the bank below the table's: the index leads into it
.assert ^LIFTED = $3F .and ^(LIFTED + PKT_LINES + 2) = $3F, error, "lift: DB and an index lead to the table"
.macro LIFT_ONE size			; the sprite Y, `size` pixels large. A16, carry = the ninth bit of x. Goes on at @clear or @over
	.local @far, @across, @down, @high, @test, @strip, @no, @meets, @there, @lifts
	lda a:.loword(LIFTED),y
	and #$00FF
	bcs @far
	sta <bt_4			; left edge on the screen
	adc #size - 1
	cmp #SCREEN_W
	bcc @across
	lda #SCREEN_W - 1
@across:	sta <bt_5			; right edge
	lda a:.loword(LIFTED) + 1,y
	and #$00FF
	cmp #HIDDEN_Y + 1
	bcs @high
	tax
	adc #size - 1
	lsr a
	lsr a
	and #$FFFE
	cmp #2 * 28
	bcc @down
	lda #2 * 27
@down:	sta <bt_3			; 2 * the last strip
	txa
	lsr a
	lsr a
	and #$FFFE
	tax				; 2 * the first one
@test:	sep #$20
	.a8
@strip:	lda <bt_5			; its left end is not right of the sprite, and its right end not left of it
	cmp f:$410000 + bl_strips,x
	bcc @no
	lda f:$410000 + bl_strips + 1,x
	cmp <bt_4
	bcs @meets
@no:	inx
	inx
	cpx <bt_3
	bcc @strip
	beq @strip
	rep #$20
	.a16
	jmp @clear
@far:	ora #$FF00			; it begins left of the screen
	clc
	adc #size - 1
	bcc @there			; and ends there
	stz <bt_4
	bra @across
@high:	ora #$FF00			; above it
	clc
	adc #size - 1
	bcc @there
	lsr a
	lsr a
	and #$FFFE
	sta <bt_3
	ldx #0
	bra @test
@there:	jmp @clear
@meets:	rep #$20
	.a16
	lda a:.loword(LIFTED) + PKT_LINES,y
	and #WHO_CLASS
	cmp #WHO_PLAYER
	beq @lifts
	lda a:.loword(LIFTED) + 1,y	; the block at its middle
	and #$00FF
	cmp #HIDDEN_Y + 1
	bcc :+
	ora #$FF00
	clc
:	adc #size / 2			; (a sprite is on the line behind its y)
	clc
	adc f:view_y
	bmi @lifts			; above the room
	lsr a
	lsr a
	lsr a
	and #$FFFE
	tax
	lda <bt_4			; the middle of what is on the screen of it
	clc
	adc <bt_5
	lsr a
	adc f:view_x
	bmi @lifts
	lsr a
	lsr a
	lsr a
	lsr a
	clc
	adc f:MAP_ROW,x
	tax
	lda f:MAP_BLOCKS,x
	and #$00FF
	asl a
	tax
	lda f:BLOCK_PICTURES,x
	and #MAP_IN_FRONT
	bne @there
@lifts:	jmp @over
.endmacro
; Strip N behind the first one: does a sprite from column A, which it keeps, to bt_5 meet what is high there? Its right end is not left of it, and its
; left end not right of it. A8
.macro NEAR_STRIP n, meets
	.local @next
	cmp f:$410000 + bl_strips + 2 * (n) + 1,x
	beq :+
	bcs @next
:	pha
	lda <bt_5
	cmp f:$410000 + bl_strips + 2 * (n),x
	pla
	bcs meets
@next:
.endmacro
.macro LIFT_NEAR size			; the same for one that is on the screen with all its columns, and with all its lines above the 224th: bt_5 = the last column that it had if it were large, bt_3 = its y, X = 2 * the first strip
	.local @meets, @no, @lifts
	sep #$20
	.a8
	.if size = 8
	lda <bt_5
	sbc #7				; carry is clear
	sta <bt_5
	.endif
	lda a:.loword(LIFTED),y
	NEAR_STRIP 0, @meets
	.if size = 16
	NEAR_STRIP 1, @meets
	.endif
	sta <bt_4			; one line more than that only if it does not begin with a strip
	lda <bt_3
	and #7
	beq @no
	lda <bt_4
	NEAR_STRIP size / 8, @meets
@no:	jmp @far
@meets:	rep #$20
	.a16
	lda a:.loword(LIFTED) + PKT_LINES,y
	and #WHO_CLASS
	cmp #WHO_PLAYER
	beq @lifts
	lda <bt_3			; the block at its middle
	and #$00FF
	clc
	adc #size / 2
	adc f:view_y
	bmi @lifts			; above the room
	lsr a
	lsr a
	lsr a
	and #$FFFE
	tax
	lda <bt_5
	and #$00FF
	sec
	sbc #size / 2 - 1
	clc
	adc f:view_x
	bmi @lifts
	lsr a
	lsr a
	lsr a
	lsr a
	clc
	adc f:MAP_ROW,x
	tax
	lda f:MAP_BLOCKS,x
	and #$00FF
	asl a
	tax
	lda f:BLOCK_PICTURES,x
	and #MAP_IN_FRONT
	beq @lifts
	jmp @clear
@lifts:	jmp @over
.endmacro
lift:
	sta <bt_6
	lda a:bl_top
	sta <bt_0
	lda a:bl_end
	sta <bt_1
	lda f:d_bits
	sta <bt_2
	lda a:bl_clear
	sta <bt_7
	lda a:bl_clear_w
	sta <bd_y
	lda a:bl_clear_h
	sta <bd_look
	phb
	pea ^LIFTED * $0101
	plb
	plb
	txy
	clc
	bra @test
	.align 2, $EA			; a jump to an odd address costs a cycle more: some 100 sprites come back here, and @next is even with it
@one:	lda a:.loword(LIFTED),y
	adc #16 << 8			; carry is clear. Those above the screen come to 1 and more, hidden ones to 0
	cmp <bt_0
	bcc @next
	cmp <bt_1
	bcs @clear
	sbc <bt_7			; carry is clear, bl_clear is less by 1. One that begins left of the box takes a line from the difference
	cmp <bd_look
	bcs @beside
	and #$00FF			; with the ninth bit it is not on the screen: the box's last column for it is 240
	cmp <bd_y
	bcs @beside
	lda a:.loword(LIFTED) + 2,y	; most go this way
	bit #IN_THE_MIDDLE		; 2 becomes 3, and 3 stays
	beq @clear
	ora #IN_FRONT_OF_ALL
	sta a:.loword(LIFTED) + 2,y
@clear:	clc
@next:	iny
	iny
	iny
	iny
@test:	cpy <bt_6
	bcc @one
	plb
	rts
@over:	lda a:.loword(LIFTED) + 2,y
	ora #IN_FRONT_OF_ALL
	sta a:.loword(LIFTED) + 2,y
	clc
	bra @next
@beside:
	lda a:.loword(LIFTED) + 2,y
	and #PRIORITY
	cmp #IN_THE_MIDDLE
	bne @clear
	lda a:.loword(LIFTED) + 1,y	; Many are far from everything high in x: as 16 x 16, are they right of the three strips that they reach, or left of
	and #$00FF			; them? Then neither their size nor their ninth bit matters: with that bit they are not on the screen, but for the last 15 columns
	cmp #8 * 26			; (the strips behind the third one end here)
	bcs @to_look
	sta <bt_3
	lsr a
	lsr a
	and #$FFFE
	tax
	sep #$20
	.a8
	lda a:.loword(LIFTED),y
	dec a
	cmp #SCREEN_W - 16		; carry clear: from the screen's second column to the 241st, so none of the sums below leaves the screen
	bcs @to_look_8
	cmp f:$410000 + bl_strips + 1,x
	bcc @left
	cmp f:$410000 + bl_strips + 3,x
	bcc @left
	cmp f:$410000 + bl_strips + 5,x
	bcs @far
@left:	adc #16				; carry is clear: the last column of a large one
	cmp f:$410000 + bl_strips,x
	bcs @near
	cmp f:$410000 + bl_strips + 2,x
	bcs @near
	cmp f:$410000 + bl_strips + 4,x
	bcs @near
@far:	rep #$21
	.a16
	jmp @next
@to_look_8:
	rep #$20
	.a16
@to_look:
	jmp @look
	.a8
@near:	sta <bt_5
	rep #$20
	.a16
	phx
	tya				; as size_of
	lsr a
	lsr a				; carry is set
	adc <bt_2			; d_bits
	tax
	lda f:BITS,x
	and #3				; the upper byte is the next entry; on the FXPak Pro it is rubbish
	plx
	lsr a				; carry = the ninth bit of x
	bcs @far			; not on the screen
	beq @near_small
	jmp @near_large
@near_small:
	LIFT_NEAR 8
@near_large:
	LIFT_NEAR 16
@look:	tya				; as size_of
	lsr a
	lsr a				; carry is set
	adc <bt_2			; d_bits
	tax
	lda f:BITS,x
	and #3
	lsr a				; carry = the ninth bit of x
	bne @large
	jmp @small
@large:	LIFT_ONE 16
@small:	LIFT_ONE 8

; boss_front: the frame's sprites are all in the table and something high is on layer 2: those that were drawn after the boss are in front of it.
; Nobody calls it: draw_boss puts it on the stack, and the frame returns to it. D = $3000, DB = 0, keeps both. FAR
boss_front:
	phb
	pea $4141
	plb
	plb
	ldx <pkt_base
	txa				; draw_begin has the same: 4 * (packet + PKT_OAM_HIGH) - (packet + the window) / 4. Its page is the stack again by now
	clc
	adc #IN_WINDOW
	lsr a
	lsr a
	sta f:d_bits
	txa
	clc
	adc #PKT_OAM_HIGH
	asl a
	asl a
	sec
	sbc f:d_bits
	sta f:d_bits
	lda f:BWRAM + PKT_OAM_USED,x
	eor #$FFFF
	sec
	adc <pkt_base
	clc
	adc #PKT_OAM_HIGH + IN_WINDOW - 1	; the drawing's first entry, as S has places
	tax
	lda a:bl_body_end
	beq @all
	lda a:bl_mark			; a row stands on the floor: shots and Quote are in front of it, objects are not
	jsr lift
	ldx a:bl_mark
	lda a:bl_body_end
	sta a:bl_end
	dec a
	beq @done			; and nothing else is high
@all:	lda a:bl_after
	jsr lift
@done:
	plb
	rtl
