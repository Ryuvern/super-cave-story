; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; BOSS 8 heavy_press top 3 segment ENGINE look body
; The Heavy Press (Hell3; the same routine lies dead in the Passageway). The original's routine 0x47C820.
; Parts: 0 the body, hard and solid, which the shots cannot hurt; 1 and 2 two shields at its foot that stop shots; 3 the eye
; between them, the only place that can be shot, whose hits take the life of part 0.
; States: 0 begins; 5 lies still, no shields; 10 hangs in its place; 20 lies at the bottom and smokes; 30 falls down the shaft;
; 100 the fight begins; 500 it is beaten, 510 it falls through the floor, 520 gone. The scripts set 20, 30, 100 and 500, and none sets 5.
;
; At 60 steps: the falls move in every frame (5/6 of the speed, 25/36 of the gravity, the jump back by LAUNCH), everything that counts
; waits for the clock of 50. The way of state 30 ends at the original's place.
;
; What it keeps beside the original's fields, to be quick in the fight (state 101), which is nearly all of its life:
;	press_limit	count4 * 70, or 0 when no row is left: the life below which the next row of blocks goes
;	press_next	the next count of the timer at which something happens: 1, 81, 161, 241 or 300
;	press_stale	not 0: e_look has to be made again (the picture changed, or it flickered in the last step)
; In state 101 the three other parts are not put to their places again: the body hangs still there, and no state leads to 101
; without having put them. A step of the fight in which nothing happens: 70 cycles here, 77 at 60 steps,
; and 208 for all of step_boss with it at 50.
;
; The rule for all routines here: a state's routine is jumped to, does one step and ends in `hang` (the parts go with the body), which
; goes on in `look` (the picture's number); the fight goes to `look` at once. D = PARTS, DB = 0, and A, X, Y, new_* are nobody's between them.
.segment "ENGINE"

OWN_VARS
BOSS_VAR "press_limit", 2
BOSS_VAR "press_next", 2
BOSS_VAR "press_stale", 2
BOSS_VAR "press_i", 2

PRESS_X		= POS($14000)		; where it hangs: 160, 74
PRESS_Y		= POS($9400)
PRESS_BOTTOM	= POS($33A00)		; where it lies after the fall: y 413
PRESS_SHAFT	= POS($8000)		; where the fall of state 30 begins
PRESS_FOOT	= POS($7800)		; from its middle to its lower edge
PRESS_FALLS	= SPEED($800)		; state 31
PRESS_GRAVITY	= ACCEL($40)		; state 510
PRESS_FLOOR	= POS($14000)		; below this y it breaks the floor and jumps back once
PRESS_GONE	= POS($3C000)
PRESS_LIFE	= 70			; a row of blocks for each
PRESS_ROUND	= TIME(300)

BOSS 8, heavy_press
	lda e_state
	cmp #101
	bne to_other
; ---- The fight. It hangs still; everything here counts
fight:
	unless_tick quiet
	lda e_hp
	cmp a:press_limit
	bmi row
timer:	lda e_timer
	inc a
	sta e_timer
	cmp a:press_next
	bpl to_event
; The end of every step: e_look is made again only when something about the picture changed
look:	lda e_shaking
	ora a:press_stale
	bne flicker
quiet:	rts
to_other:
	jmp other
to_event:
	jmp event

; ---- The picture: plain, or white in two steps of four while it shakes
flicker:
	lda e_shaking
	beq plain
	.if STEPS <> 50
	lda step50			; the flicker counts
	beq @done
	.endif
	lda a:boss_blink		; one byte in the original
	inc a
	and #$00FF
	sta a:boss_blink
	and #2
	bne plain_once
	lda e_frame
	inc a
	ora #LOOK_BODY | LOOK_FLASH
	sta e_look
	sta a:press_stale
@done:	rts
plain_once:				; it still shakes: look again in the next step
	lda e_frame
	inc a
	ora #LOOK_BODY
	sta e_look
	rts
plain:	stz a:press_stale
	bra plain_once

; ---- A row of blocks under it goes, when its life is below 70 for each row that is left
row:	lda e_count4
	bmi timer			; no row left: press_limit is 0 then, and no life is below that
	cmp #2
	bcc timer
	dec a
	sta e_count4
	stz a:press_i
@block:	lda a:press_i
	clc
	adc #8
	tax
	ldy e_count4
	jsr opens
	lda a:press_i			; smoke at the block: x = (8 + i) * 16 pixels, y = row * 16 pixels
	clc
	adc #8
	jsr tiles_to_place
	sta new_x
	stx new_x + 2
	lda e_count4
	jsr tiles_to_place
	sta new_y
	stx new_y + 2
	D_ZERO
	lda #0
	ldx #4
	jsr smoke_right
	D_PARTS
	lda #SOUND_BREAK
	jsr sound_new
	lda a:press_i
	inc a
	sta a:press_i
	cmp #5
	bcc @block
	jsr limit
	jmp timer

; The block in column X, row Y of the map goes. Changes A, X, Y
opens:	lda #0
	jmp change_tile

; press_limit from e_count4, the number of rows. Changes A
limit:	lda e_count4
	bmi @none
	cmp #2
	bcc @none
	sta FACTOR_1
	lda #PRESS_LIFE
	sta FACTOR_2
	nop
	nop
	lda PRODUCT
	sta a:press_limit
	rts
@none:	stz a:press_limit
	rts

; In: A = a number of tiles. Out: X:A = that as a place, X its high word
tiles_to_place:
	sta FACTOR_1
	lda #TILE
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 2
	tax
	lda PRODUCT
	rts

; ---- Something happens at this count: a bute falls from the left or the right, or the round ends with a new lightning
event:	lda e_timer
	cmp #TIME(81)
	beq @left
	cmp #TIME(241)
	bne @right
@left:	lda #.loword(POS($6000))
	ldx #.hiword(POS($6000))
	jsr bute
@right:	lda e_timer
	cmp #TIME(1)
	beq :+
	cmp #TIME(161)
	bne @round
:	lda #.loword(POS($22000))
	ldx #.hiword(POS($22000))
	jsr bute
@round:	lda e_timer
	cmp #PRESS_ROUND
	bmi :+
	stz e_timer
	jsr lightning
:	jsr next
	jmp look

; press_next from e_timer: the first of the counts that is still to come. Changes A, X
next:	lda e_timer
	ldx #TIME(1)
	cmp #TIME(1)
	bmi @set
	ldx #TIME(81)
	cmp #TIME(81)
	bmi @set
	ldx #TIME(161)
	cmp #TIME(161)
	bmi @set
	ldx #TIME(241)
	cmp #TIME(241)
	bmi @set
	ldx #PRESS_ROUND
@set:	stx a:press_next
	rts

; A falling bute (323) at x = X:A (X the high word), y = 240, looking up. Changes A, X, Y, new_*
bute:	sta new_x
	stx new_x + 2
	lda #.loword(POS($1E000))
	sta new_y
	lda #.hiword(POS($1E000))
	sta new_y + 2
	lda #DIR_UP
	sta new_dir
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda #TYPE_BUTE_FALLING
	BOSS_MAKES
	rts

; The lightning (325) at its foot. Changes A, X, Y, new_*
lightning:
	NEW_AT_BODY PRESS_FOOT
	lda #DIR_LEFT
	sta new_dir
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda #TYPE_PRESS_LIGHTNING
	BOSS_MAKES
	rts

; ---- All other states. A = the state
other:	cmp #21
	bne :+
	jmp smokes
:	cmp #31
	bne :+
	jmp falls
:	cmp #501
	bne :+
	jmp dies
:	cmp #510
	bne :+
	jmp drops
:	cmp #100
	bne :+
	jmp begins
:	cmp #500
	bne :+
	jmp beaten
:	cmp #0
	beq first
	cmp #5
	beq still
	cmp #10
	beq hangs
	cmp #20
	bne :+
	jmp lies
:	cmp #30
	bne :+
	jmp shaft
:	jmp hang			; 6, 11, 520 and every other number: nothing happens

; State 0
first:	lda #10
	sta e_state
	stz e_dir			; DIR_RIGHT
	stz e_x
	stz e_x + 2
	stz e_y
	stz e_y + 2
	lda #40
	sta e_view_front
	sta e_view_back
	lda #60
	sta e_view_top
	sta e_view_bottom
	lda #SOUND_GROWL
	sta e_sounds
	lda #POS($6200)
	sta e_hit_front
	lda #POS($7800)
	sta e_hit_top
	lda #POS($5000)
	sta e_hit_back
	lda #POS($6000)
	sta e_hit_bottom
	lda #BIT_SHOWS_DAMAGE | BIT_KILL_EVENT | BIT_HARD | BIT_NO_WALLS
	sta e_bits
	lda #3
	sta e_size
	lda #10
	sta e_damage
	lda #1000
	sta e_event
	lda #700
	sta e_hp
	inc a:press_stale
	jmp hang

; State 5: it lies there without its shields
still:	lda #6
	sta e_state
	stz e_x
	stz e_x + 2
	stz e_y
	stz e_y + 2
	stz a:PART1 + r_type
	stz a:PART2 + r_type
	jmp hang

; State 10: it hangs in its place, and waits for its script
hangs:	lda #11
	sta e_state
	lda #.loword(PRESS_X)
	sta e_x
	lda #.hiword(PRESS_X)
	sta e_x + 2
	lda #.loword(PRESS_Y)
	sta e_y
	lda #.hiword(PRESS_Y)
	sta e_y + 2
	jmp hang

; State 20: at the bottom, no longer solid; then 21: a cloud of smoke at every 16th count
lies:	stz e_damage
	lda #21
	sta e_state
	lda #.loword(PRESS_X)
	sta e_x
	lda #.hiword(PRESS_X)
	sta e_x + 2
	lda #.loword(PRESS_BOTTOM)
	sta e_y
	lda #.hiword(PRESS_BOTTOM)
	sta e_y + 2
	lda #BIT_HARD
	trb e_bits
	stz a:PART1 + r_type
	stz a:PART2 + r_type
smokes:	unless_tick @hang
	lda e_timer
	inc a
	sta e_timer
	and #$000F
	bne @hang
	jsr smoke_near
@hang:	jmp hang

; State 30: from the top of the shaft; then 31: down, 4 pixels a step, until it lies at the bottom
shaft:	lda #31
	sta e_state
	lda #2
	sta e_frame
	inc a:press_stale
	lda #.loword(PRESS_X)
	sta e_x
	lda #.hiword(PRESS_X)
	sta e_x + 2
	lda #.loword(PRESS_SHAFT)
	sta e_y
	lda #.hiword(PRESS_SHAFT)
	sta e_y + 2
falls:	lda e_y
	clc
	adc #PRESS_FALLS
	sta e_y
	bcc :+
	inc e_y + 2
:	cmp #.loword(PRESS_BOTTOM)	; y >= the bottom?
	lda e_y + 2
	sbc #.hiword(PRESS_BOTTOM)
	bvc :+
	eor #$8000
:	bmi @hang
	lda #.loword(PRESS_BOTTOM)
	sta e_y
	lda #.hiword(PRESS_BOTTOM)
	sta e_y + 2
	stz e_frame
	inc a:press_stale
	lda #20
	sta e_state
	lda #SOUND_BLAST
	jsr sound_new
	lda #5				; five clouds along its lower edge
	sta a:press_i
@cloud:	lda #.loword(-40)
	tax
	ldy #40
	jsr random_between
	jsr boss_pixels
	clc
	adc e_x
	sta new_x
	txa
	adc e_x + 2
	sta new_x + 2
	lda e_y
	clc
	adc #.loword(PRESS_FOOT)
	sta new_y
	lda e_y + 2
	adc #.hiword(PRESS_FOOT)
	sta new_y + 2
	lda #DIR_LEFT
	sta new_dir
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda #TYPE_CLOUD
	BOSS_MAKES
	dec a:press_i
	bne @cloud
@hang:	jmp hang

; State 100: the shields and the eye, the first lightning; then the fight
begins:	lda #101
	sta e_state
	sta a:boss_fights		; from now on nothing else is on layer 2
	lda #9
	sta e_count4
	lda #.loword(-100)
	sta e_timer
	lda #PART_ALIVE
	sta a:PART1 + r_type
	lda #POS($1C00)
	sta a:PART1 + r_hit_front
	sta a:PART1 + r_hit_back
	lda #POS($1000)
	sta a:PART1 + r_hit_top
	sta a:PART1 + r_hit_bottom
	lda #BIT_STOPS_SHOTS | BIT_NO_WALLS
	sta a:PART1 + r_bits
	ldx #RECORD_SIZE - 2		; part 2 is a copy of part 1, as it is
:	lda a:PART1,x
	sta a:PART2,x
	dex
	dex
	bpl :-
	lda #PART_OF_0
	sta a:PART3 + r_type
	lda #BIT_SHOOTABLE
	tsb a:PART3 + r_bits
	lda #POS($C00)
	sta a:PART3 + r_hit_front
	sta a:PART3 + r_hit_back
	lda #POS($1000)
	sta a:PART3 + r_hit_top
	sta a:PART3 + r_hit_bottom
	jsr lightning
	jsr limit
	jsr next
	jsr hang_parts			; from now on they stay where they are
	jmp fight

; State 500: no more shots at the eye, lightning and rolling things go; then 501: it smokes, opens its eye and falls
beaten:	lda #BIT_SHOOTABLE
	trb a:PART3 + r_bits
	lda #501
	sta e_state
	stz e_timer
	stz e_count3
	lda #TYPE_PRESS_LIGHTNING
	jsl obj_delete_type
	lda #TYPE_ROLLING
	jsl obj_delete_type
dies:	unless_tick @hang
	lda e_timer
	inc a
	sta e_timer
	and #$000F
	bne :+
	lda #SOUND_BREAK
	jsr sound_new
	jsr smoke_near
:	lda e_timer
	cmp #TIME(95)
	bne :+
	ldx #1
	stx e_frame
	inc a:press_stale
:	cmp #TIME(98)
	bne :+
	ldx #2
	stx e_frame
	inc a:press_stale
:	cmp #TIME(100) + 1
	bmi @hang
	lda #510
	sta e_state
@hang:	jmp hang

; State 510: it falls, breaks the floor, jumps back once and falls out of the room. It kills what it meets, but in the step of the jump
drops:	lda e_yspeed
	clc
	adc #PRESS_GRAVITY
	sta e_yspeed
	lda #127
	sta e_damage
	MOVE_Y
	lda e_count3
	bne @gone
	lda #.loword(PRESS_FLOOR)	; y > the floor?
	cmp e_y
	lda #.hiword(PRESS_FLOOR)
	sbc e_y + 2
	bvc :+
	eor #$8000
:	bpl @gone
	lda #1
	sta e_count3
	lda #.loword(-LAUNCH_200_40)
	sta e_yspeed
	stz e_damage
	stz a:press_i
@block:	lda a:press_i			; seven blocks of the floor, row 14 from column 7 on
	clc
	adc #7
	tax
	ldy #14
	jsr opens
	lda a:press_i
	clc
	adc #7
	jsr tiles_to_place
	sta new_x
	stx new_x + 2
	lda #.loword(POS($1C000))
	sta new_y
	lda #.hiword(POS($1C000))
	sta new_y + 2
	D_ZERO
	lda #0
	tax
	jsr smoke_right			; no cloud, only its flash
	D_PARTS
	lda #SOUND_BREAK
	jsr sound_new
	lda a:press_i
	inc a
	sta a:press_i
	cmp #7
	bcc @block
@gone:	lda #.loword(PRESS_GONE)	; y > the end?
	cmp e_y
	lda #.hiword(PRESS_GONE)
	sbc e_y + 2
	bvc :+
	eor #$8000
:	bpl hang
	lda #520
	sta e_state
	stz a:boss_fights

; ---- The shields and the eye hang on the body
hang:	jsr hang_parts
	jmp look
; Changes A
hang_parts:
	HANG 1, r_x, -POS($3000)
	HANG 1, r_y, POS($6800)
	HANG 2, r_x, POS($3000)
	HANG 2, r_y, POS($6800)
	lda e_x
	sta a:PART3 + r_x
	lda e_x + 2
	sta a:PART3 + r_x + 2
	HANG 3, r_y, POS($5000)
	rts

; A cloud of smoke somewhere on the body. Changes A, X, Y, new_*
smoke_near:
	lda #40
	ldy #60
	jsr boss_place_near
	D_ZERO
	lda #0				; the original's spread of 1 is less than a pixel
	ldx #1
	jsr smoke_right
	D_PARTS
	rts
