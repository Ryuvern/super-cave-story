; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; BOSS 5 ironhead top 0 segment ENGINE look picture
; Ironhead (Stream). The original's routine 0x47A8A0. One part, not solid, that swims through the room.
; States: 0 begins; 100 begins to wait, 101 waits for 50 steps and sends 13 fish (197); 250 comes in, 251 swims through: to the right it
; swings around a mark that runs 2 pixels a step, to the left around one that runs 1 pixel a step and up or down after Quote, and spits three
; shots (198) at its steps 300, 310 and 320; 1000 it is beaten (its script), 1001 it drifts off to the left and shakes.
;
; Its marks are count1 and count2 of the original: their low words in e_count1 and e_count2, the high words in iron_x_high and iron_y_high.
; What it keeps beside the original's fields: iron_stale, not 0: e_look has to be made again (the picture changed, or it flickered).
; Its look is LOOK_IRONHEAD_BODY + e_frame, and LOOK_IRONHEAD_HURT + e_frame while a hit makes it white. The beaten one, 8, has no white one.
;
; At 60 steps it swims with the original's own steps, a pull of 8 and its marks as they are, and is shown between two of them
; (src/engine/objects/shared_between.inc). iron_rest_x, iron_rest_y: what is left of the last one.
;
; The rule for all routines here: a state's routine is jumped to, does one step and ends in `look`, which makes the picture's number. D = PARTS, DB = 0,
; and A, X, Y, new_* are nobody's between them.
.segment "ENGINE"
.include "shared_words.inc"
.include "../engine/objects/shared_between.inc"

OWN_VARS
BOSS_VAR "iron_x_high", 2
BOSS_VAR "iron_y_high", 2
BOSS_VAR "iron_stale", 2
BOSS_VAR "iron_rest_x", 2
BOSS_VAR "iron_rest_y", 2
BOSS_VAR "iron_shake_x", 2	; state 1001: how far it is from its mark, -1 to 1 pixel
BOSS_VAR "iron_shake_y", 2
BOSS_VAR "iron_i", 2		; clouds still to come

IRON_WAITS	= TIME(50)
IRON_MARK_RIGHT	= POS($400)		; its mark on the way to the right, for a step
IRON_MARK_LEFT	= POS($200)		; and to the left, across, up and down
IRON_FASTEST	= POS($200)		; up and down
IRON_IN_LEFT	= POS($1E000)		; where it comes in, and where it turns
IRON_IN_RIGHT	= POS($5A000)
IRON_TURNS_LEFT	= POS($5A000)
IRON_TURNS_RIGHT = POS($22000)
IRON_DRIFTS	= SPEED($200)		; state 1001
IRON_SPITS	= TIME(300)
IRON_PICTURE	= TIME(2)		; steps for each picture, less 1
IRON_CLOUDS	= 32
IRON_PULL	= POS(8)

; speed += or -= its pull. Out: A = the new speed, and the flags N and Z of it, by which the callers go on
.macro IRON_FASTER speed
	lda speed
	clc
	adc #IRON_PULL
	sta speed
.endmacro
.macro IRON_SLOWER speed
	lda speed
	sec
	sbc #IRON_PULL
	sta speed
.endmacro
; What is left of its last step (shared_between.inc)
.macro IRON_WHOLE_STEP
	LAST_PART e_x, a:iron_rest_x
	LAST_PART e_y, a:iron_rest_y
.endmacro
; A mark goes `way` further, a constant above 0: to the right or down (MARK_ON), or to the left or up (MARK_BACK). mark = its low word, high = its
; high one.
; Change A
.macro MARK_ON mark, high, way
	lda mark
	clc
	adc #way
	sta mark
	bcc :+
	inc a:high
:
.endmacro
.macro MARK_BACK mark, high, way
	lda mark
	sec
	sbc #way
	sta mark
	bcs :+
	dec a:high
:
.endmacro

BOSS 5, ironhead
	lda e_state
	cmp #251
	beq swims
	jmp other

; ---- 251: it swims through the room. First its mark goes on, then its speed changes towards the mark (pulled), then it moves by it
swims:	IRON_WHOLE_STEP
	.if STEPS <> 50
	lda step50
	bne :+
	jmp look
:	.endif
	lda e_dir
	bne to_left
	MARK_ON e_count1, iron_x_high, IRON_MARK_RIGHT
	bra pulled
to_left:
	MARK_BACK e_count1, iron_x_high, IRON_MARK_LEFT
	lda e_count2			; the mark goes after Quote
	cmp p_y
	lda a:iron_y_high
	sbc p_y + 2
	bpl @above
	MARK_ON e_count2, iron_y_high, IRON_MARK_LEFT
	bra pulled
@above:	MARK_BACK e_count2, iron_y_high, IRON_MARK_LEFT
pulled:	lda e_x
	cmp e_count1
	lda e_x + 2
	sbc a:iron_x_high
	bpl @left
	IRON_FASTER e_xspeed
	bra @across
@left:	IRON_SLOWER e_xspeed
@across:
	lda e_y
	cmp e_count2
	lda e_y + 2
	sbc a:iron_y_high
	bpl @up
	IRON_FASTER e_yspeed
	bmi @moves
	cmp #IRON_FASTEST + 1
	bcc @moves
	lda #IRON_FASTEST
	bra @limit
@up:	IRON_SLOWER e_yspeed
	bpl @moves
	cmp #.loword(-IRON_FASTEST)
	bcs @moves
	lda #.loword(-IRON_FASTEST)
@limit:	sta e_yspeed
@moves:	MOVE_X
	MOVE_Y
	lda e_dir
	bne @is_left
	lda #.loword(IRON_TURNS_LEFT)	; x > there: it turns, and the count of its way back begins now
	cmp e_x
	lda #.hiword(IRON_TURNS_LEFT)
	sbc e_x + 2
	bpl swim_picture
	lda #DIR_LEFT
	sta e_dir
	lda #100
	sta e_state
	bra @counts
@is_left:
	lda e_x
	cmp #.loword(IRON_TURNS_RIGHT)
	lda e_x + 2
	sbc #.hiword(IRON_TURNS_RIGHT)
	bpl @counts
	stz e_dir			; DIR_RIGHT
	lda #100
	sta e_state
	bra swim_picture
@counts:
	lda e_timer
	inc a
	sta e_timer
	sec
	sbc #IRON_SPITS
	cmp #21
	bcs swim_picture
	jmp spits
; The end of a step of the swimming: what of it is shown now, and the next picture when this one was there long enough
swim_picture:
	BETWEEN_PART
	SHOWN e_x, e_xspeed, a:iron_rest_x
	SHOWN e_y, e_yspeed, a:iron_rest_y
	lda e_animtimer
	inc a
	cmp #IRON_PICTURE + 1
	bcs @next
	sta e_animtimer
	bra look
@next:	stz e_animtimer
	lda e_frame
	inc a
	cmp #8
	bcc :+
	lda #0
:	sta e_frame
	inc a:iron_stale

; ---- look: the picture's number (e_look) from e_frame, plain, or white in two steps of four while it shakes. Every frame ends here. Changes A,
; iron_stale, boss_blink
look:	lda e_shaking
	ora a:iron_stale
	bne flicker
quiet:	rts
flicker:
	lda e_shaking
	beq plain
	.if STEPS <> 50
	lda step50			; the flicker counts
	beq quiet
	.endif
	lda a:boss_blink		; one byte in the original
	inc a
	and #$00FF
	sta a:boss_blink
	sta a:iron_stale		; look again behind it, too
	and #2
	bne plain_once
	lda e_frame
	cmp #8
	bcs plain_once			; the beaten one has no white one
	adc #LOOK_IRONHEAD_HURT
	sta e_look
	inc a:iron_stale
	rts
plain:	stz a:iron_stale
plain_once:
	lda e_frame
	clc
	adc #LOOK_IRONHEAD_BODY
	sta e_look
	rts

; Its three shots (198): A = the steps since the first, 0 to 20. By chance they fly up to 3 pixels a step to the left and up
; to 3 up or down
spits:	tax
	beq @shot
	cmp #10
	beq @shot
	cmp #20
	beq @shot
	jmp swim_picture
@shot:	BOSS_SOUND SOUND_ENERGY_SHOT
	lda #.loword(-3)
	tax
	ldy #3
	jsr random_between		; up or down first, as the original's call has it
	jsr whole_speed
	sta new_yspeed
	lda #.loword(-3)
	tax
	ldy #0
	jsr random_between
	jsr whole_speed
	sta new_xspeed
	lda e_x
	clc
	adc #POS($1400)
	sta new_x
	lda e_x + 2
	adc #0
	sta new_x + 2
	lda e_y
	clc
	adc #POS($200)
	sta new_y
	lda e_y + 2
	adc #0
	sta new_y + 2
	stz new_dir			; DIR_RIGHT
	stz new_parent
	lda #TYPE_IRONHEAD_SHOT
	BOSS_MAKES
	jmp swim_picture
; In: A = -3 to 3 pixels a step of the original. Out: A = that as a speed of this build
whole_speed:
	xba
	and #$FF00
	asl a
	BOSS_SPEED_IS_A
	rts

; ---- All other states; those that nobody names here only show themselves
other:	IRON_WHOLE_STEP			; if it swam until now
	lda e_state
	cmp #101
	bne :+
	jmp waits
:	cmp #1001
	bne :+
	jmp drifts
:	cmp #100
	bne :+
	jmp begins_to_wait
:
	cmp #250
	bne :+
	jmp comes
:	cmp #1000
	bne :+
	jmp beaten
:	cmp #0
	beq first
	jmp look

; State 0
first:	stz e_dir			; DIR_RIGHT
	lda #100
	sta e_state
	lda #.loword(POS($14000))
	sta e_x
	lda #.hiword(POS($14000))
	sta e_x + 2
	lda #.loword(POS($10000))
	sta e_y
	lda #.hiword(POS($10000))
	sta e_y + 2
	lda #40
	sta e_view_front
	lda #12
	sta e_view_top
	sta e_view_bottom
	lda #24
	sta e_view_back
	lda e_sounds
	and #$FF00
	ora #SOUND_GROWL
	sta e_sounds
	lda #POS($2000)
	sta e_hit_front
	sta e_hit_back
	lda #POS($1400)
	sta e_hit_top
	sta e_hit_bottom
	lda #BIT_SHOWS_DAMAGE | BIT_KILL_EVENT | BIT_SHOOTABLE | BIT_NO_WALLS
	sta e_bits
	lda #3
	sta e_size
	lda #10
	sta e_damage
	lda #1000
	sta e_event
	lda #400
	sta e_hp
	inc a:iron_stale
	jmp look

; State 100, then 101: a fish at every fourth step
begins_to_wait:
	lda #101
	sta e_state
	lda #BIT_SHOOTABLE
	trb e_bits
	stz e_timer
waits:	unless_tick @look
	lda e_timer
	inc a
	sta e_timer
	cmp #IRON_WAITS + 1
	bmi :+
	lda #250
	sta e_state
	stz e_timer
	lda #0
:	and #3
	bne @look
	ldx #2				; the row first, then the column
	ldy #13
	jsr random_between
	jsr tiles
	sta new_y
	stx new_y + 2
	ldx #15
	ldy #18
	jsr random_between
	jsr tiles
	sta new_x
	stx new_x + 2
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
	lda #TYPE_IRONHEAD_FISH
	BOSS_MAKES
@look:	jmp look
; In: A = tiles, 0 to 127. Out: X:A = that as a place, X its high word
tiles:	pha
	.repeat 16 - TILE_SHIFT
	lsr a
	.endrepeat
	tax
	pla
	xba
	.repeat TILE_SHIFT - 8
	asl a
	.endrepeat
	rts

; State 250: it comes in from the side where it is
comes:	.if STEPS <> 50
	lda step50			; with the step in which it is there
	bne :+
	jmp look
:	.endif
	inc e_state
	lda e_dir
	bne @right
	lda #.loword(IRON_IN_LEFT)
	sta e_x
	lda #.hiword(IRON_IN_LEFT)
	sta e_x + 2
	lda p_y
	sta e_y
	lda p_y + 2
	sta e_y + 2
	bra @marks
@right:	lda #.loword(IRON_IN_RIGHT)
	sta e_x
	lda #.hiword(IRON_IN_RIGHT)
	sta e_x + 2
	ldx #2
	ldy #13
	jsr random_between
	jsr tiles
	sta e_y
	stx e_y + 2
@marks:	jsr marks
	jsr half_speed
	sta e_yspeed
	jsr half_speed
	sta e_xspeed
	lda #BIT_SHOOTABLE
	tsb e_bits
	jmp swims
; Out: A = a speed by chance, up to a pixel a step to either side. Changes X, Y
half_speed:
	lda #.loword(-512)
	tax
	ldy #512
	jmp random_between
; Its marks are where it is now. Changes A
marks:	lda e_x
	sta e_count1
	lda e_x + 2
	sta a:iron_x_high
	lda e_y
	sta e_count2
	lda e_y + 2
	sta a:iron_y_high
	rts

; State 1000: smoke, its fish and the blocks go; then 1001: it drifts off
beaten:	lda #BIT_SHOOTABLE
	trb e_bits
	lda #8
	sta e_frame
	inc a:iron_stale
	stz e_damage
	lda #1001
	sta e_state
	jsr marks
	stz a:iron_shake_x
	stz a:iron_shake_y
	BOSS_QUAKE 20
	.ifdef POOLS
	lda #128
	ldy #64
	ldx #IRON_CLOUDS
	jsr boss_smokes
	.else
	lda #IRON_CLOUDS
	sta a:iron_i
:	jsr cloud
	dec a:iron_i
	bne :-
	.endif
	lda #TYPE_IRONHEAD_FISH
	jsl obj_delete_type
	lda #TYPE_IRONHEAD_BRICK
	jsl obj_delete_type
	lda #TYPE_BRICK_SPAWNER
	jsl obj_delete_type
drifts:
	MARK_BACK e_count1, iron_x_high, IRON_DRIFTS
	unless_tick @there
	lda #3				; -1 to 1 pixel, across first
	jsr random_below
	sta a:iron_shake_x
	lda #3
	jsr random_below
	sta a:iron_shake_y
@there:	lda a:iron_shake_x
	jsr shaken
	clc
	adc e_count1
	sta e_x
	txa
	adc a:iron_x_high
	sta e_x + 2
	lda a:iron_shake_y
	jsr shaken
	clc
	adc e_count2
	sta e_y
	txa
	adc a:iron_y_high
	sta e_y + 2
	unless_tick @look
	lda e_timer
	inc a
	sta e_timer
	and #3
	bne @look
	jsr cloud
@look:	jmp look
; In: A = 0 to 2. Out: X:A = A - 1 pixels as a way, X its high word
shaken:	dec a
	jmp boss_pixels

; A cloud of smoke somewhere around it. The speed that the original gives it is never seen: only its two random numbers are drawn, at 50 steps.
; Changes A, X, Y, new_*
cloud:	CLOUD_SPEEDS
	lda #128			; pixels to a side, and up or down
	ldy #64
	jsr boss_place_near
	CLOUD
	rts
