; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; BOSS 9 ballos top 5 segment ENGINE look body
; Ballos, the rock (Ballo1): the original's routine 0x4772F0 with those of his parts (0x478AA0, 0x478F20, 0x478FE0, 0x479010).
; Parts: 0 his life and place, hard and solid; 1 and 2 the left and the right eye, which can be shot while they are open and whose hits take the life
; of part 0; 3 the body on layer 2, soft, with the eyes in its picture; 4 his head, soft; 5 the box below, hard. In the third form shots hurt 3, 4 and
; 5 instead. States: 0 begins, 1 waits above the room. First form: 100 falls where Quote stands, 103 opens his eyes, 104 waits; 200 lies, 204 jumps at
; Quote. Second: 220 falls to the floor, shuts his eyes, 222 waits; 300 his eight eyes on a circle come out (type 342), 310 waits; 311 to 314 he rolls
; along the floor, up, along the ceiling and down on them, until none of them is open any more and he is below the middle of the ceiling.
; Third: 400 in the middle of the room, eight platforms come out (346); 410, 411 spikes rise from the floor (348); 420 to 428 the platforms turn one way
; and the other. 1000 he is beaten, 1002 the end. The scripts set 100, 200, 220, 300, 311 and 1000.
;
; What it keeps beside the original's fields, to be quick:
;	ballos_look	the look of part 3 for his eyes and his colour, without the white of a hit
;	ballos_stale	not 0: the look has to be put there again
;	ballos_red	what the third form adds to the number of the body's picture (e_frame of part 3): 0 or 2
;	ballos_eyes	not 0: the eyes open, shut or burst. Both do the same, so part 2 gets what part 1 has
;	ballos_beat, ballos_row, ballos_spike	state 411: its timer modulo 6 and 30, and / 30
; The parts are put to their places only in the states in which he moves.
;
; At 60 steps: he falls, jumps and rolls in every frame, and everything else counts on the clock of 50. His way to the middle of the room is
; PULL_NEARER's and ends just there. The cover that the original puts over him while eyes and platforms come out (343, 344) is made at 50 steps only: its
; picture is the one that part 3 shows anyway, and here it would be 61 sprites on top of it.
;
; The rule for all routines here: a state's routine is jumped to, does one step and ends in `looks`, which gives the eyes their step and makes the
; picture's number. D = PARTS, DB = 0, and A, X, Y, new_* are nobody's between them.
.include "shared_words.inc"
.include "shared_asks.inc"

; LOOK_BALLOS_* (looks.txt): ROCK both eyes open, RED the third form, EYES the eyes' own pictures from shut to nearly open, RED_EYES burst
.global camera_quake_strong, player_hurt, type_delete

.segment "ENGINE"

OWN_VARS
BOSS_VAR "ballos_look", 2
BOSS_VAR "ballos_stale", 2
BOSS_VAR "ballos_red", 2
BOSS_VAR "ballos_eyes", 2
BOSS_VAR "ballos_beat", 2
BOSS_VAR "ballos_row", 2
BOSS_VAR "ballos_spike", 2
BOSS_VAR "ballos_i", 2

BALLOS_X	= POS($28000)		; where he waits: 320, -64
BALLOS_Y	= -POS($8000)
BALLOS_FLOOR	= POS($20000)		; where he lies: 256, and the floor 48 pixels further down
BALLOS_LEFT	= POS($A000)		; he jumps between these
BALLOS_RIGHT	= POS($44000)
BALLOS_FALLS	= ACCEL($40)
BALLOS_DROPS	= ACCEL($55)		; ... in a jump
BALLOS_FASTEST	= SPEED($C00)
BALLOS_ACROSS	= SPEED($200)
.if STEPS = 50
BALLOS_JUMP	= $C00
.else
BALLOS_JUMP	= 2553			; as high as the original's: a gravity of 59
.endif
BALLOS_CLOUDS	= 256			; around his middle, up to 60 pixels away
BALLOS_LIFE	= 800
BALLOS_LIFE_2	= 1200
BALLOS_CRUSHES	= 16			; Quote below him
BALLOS_THROWS	= SPEED($200)		; whoever stands on the floor when he lands
BALLOS_ROLLS	= SPEED($3AA)
BALLOS_ROLLS_X1	= POS($DE00)		; the corners of the way
BALLOS_ROLLS_X2	= POS($40200)
BALLOS_ROLLS_Y1	= POS($DE00)
BALLOS_ROLLS_Y2	= POS($1C200)
BALLOS_LEAVES_1	= POS($26000)		; between these he may leave it
BALLOS_LEAVES_2	= POS($2A000)
BALLOS_MIDDLE	= POS($13E00)		; the third form: y 159
BALLOS_EYE_X	= POS($3000)		; the parts, from part 0
BALLOS_EYE_Y	= POS($4800)
BALLOS_HEAD	= POS($5800)
BALLOS_SPIKES	= POS($2A000)		; y 336
BALLOS_WEAK	= 500			; with more life than this he gives less energy

; `pos` is less than this place, or more: goes `there`. They compare with a sign, because he waits above the room, at a y below 0. Change A
.macro IF_LESS pos, place, there
	lda pos
	cmp #.loword(place)
	lda pos + 2
	sbc #.hiword(place)
	bmi there
.endmacro
.macro IF_MORE pos, place, there
	lda #.loword(place)
	cmp pos
	lda #.hiword(place)
	sbc pos + 2
	bmi there
.endmacro
; pos = this place. Changes A
.macro PLACE_IS pos, place
	lda #.loword(place)
	sta pos
	lda #.hiword(place)
	sta pos + 2
.endmacro
; One more in e_timer, in a frame that counts; to `looks` unless it is above `count`
.macro BALLOS_COUNTS count
	.local @on, @there
	unless_tick @on
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(count) + 1
	bcs @there
@on:	jmp looks
@there:
.endmacro
; A few steps of a strong quake
.macro BOSS_QUAKE_STRONG count
	lda #count
	BOSS_FAR_A camera_quake_strong
.endmacro
; Both eyes get this state, and `eyes` begins with it at the end of this step. Changes A
.macro EYES_ARE state
	lda #state
	sta a:PART1 + r_state
	sta a:PART2 + r_state
	sta a:ballos_eyes
.endmacro

BOSS 9, ballos
	lda e_state
	cmp #421
	bcc :+
	cmp #429
	bcc turns
:	cmp #311
	bcc :+
	cmp #315
	bcc to_rolls
:	jmp others
to_rolls:
	jmp rolls

; ---- 421 to 428: he hangs in the middle, and his platforms do what these states say
turns:	unless_tick looks
	lda e_state
	asl a
	tax
	lda e_animtimer
	inc a
	sta e_animtimer
	cmp f:paces - 2 * 421,x
	bcs next_turn
; What the third form throws, by e_timer: three swords from 270 on, eight archers at 301, then from 0 again; and red energy at any time
throws:	lda e_timer
	inc a
	cmp #TIME(301)
	bcs to_butes
	sta e_timer
	cmp #TIME(270)
	bcs to_sword
; Red energy, by chance: at one of 11 steps, or, when his life is not above BALLOS_WEAK, at one of 5
energy:	ldy #10
	lda e_hp
	cmp #BALLOS_WEAK + 1
	bpl :+
	ldy #4
:	ldx #0
	jsr random_between
	cmp #2
	beq to_gives

; ---- What his picture shows, behind every state: his eyes, then the white of a hit
looks:	lda a:ballos_eyes
	bne to_eyes
looks_2:
	lda e_shaking
	ora a:ballos_stale
	bne flickers
	rts
to_eyes:
	jmp eyes
to_gives:
	jmp gives
to_sword:
	jmp sword
to_butes:
	jmp butes
next_turn:
	stz e_animtimer
	lda e_state
	inc a
	cmp #429
	bcc :+
	lda #421
:	sta e_state
	bra throws

; The number of the body's picture: ballos_look, white in two steps of four while he shakes. ballos_stale stays set while it is white
flickers:
	ldx #0
	lda e_shaking
	beq @known
	.if STEPS <> 50
	lda step50			; the flicker counts
	bne :+
	lda a:PART3 + r_frame		; as it was
	and #1
	tax
	bra @known
:	.endif
	lda a:boss_blink		; one byte in the original
	inc a
	and #$00FF
	sta a:boss_blink
	and #2
	beq @known
	inx
@known:	stx a:ballos_stale
	txa
	clc
	adc a:ballos_red
	sta a:PART3 + r_frame
	lda a:ballos_look
	cpx #0
	beq :+
	ora #LOOK_FLASH
:	sta a:PART3 + r_look
	rts
; For 421 to 428: the count of e_animtimer at which the next one begins
paces:	.word TIME(501), TIME(201), TIME(21), TIME(201), TIME(501), TIME(201), TIME(21), TIME(201)

; ---- 311 to 314: he rolls round the room. A = the state. At each corner he is put just there, and the next state begins
rolls:	cmp #312
	beq rolls_up
	bcc rolls_left
	cmp #314
	beq rolls_down
	jmp rolls_top
; 311: along the floor to the left
rolls_left:
	lda #DIR_LEFT
	sta e_dir
	lda #.loword(-BALLOS_ROLLS)
	jsr rolls_across
	IF_LESS e_x, BALLOS_ROLLS_X1, :+
	bra rolls_x
:	PLACE_IS e_x, BALLOS_ROLLS_X1
	inc e_state
rolls_x:
	jsr hangs_x
	jmp looks
; 312: up at the left side
rolls_up:
	lda #DIR_UP
	sta e_dir
	lda #.loword(-BALLOS_ROLLS)
	jsr rolls_along
	IF_LESS e_y, BALLOS_ROLLS_Y1, :+
	bra rolls_y
:	PLACE_IS e_y, BALLOS_ROLLS_Y1
	inc e_state
rolls_y:
	jsr hangs_y
	jmp looks
; 314: down at the right side
rolls_down:
	lda #DIR_DOWN
	sta e_dir
	lda #BALLOS_ROLLS
	jsr rolls_along
	IF_MORE e_y, BALLOS_ROLLS_Y2, :+
	bra rolls_y
:	PLACE_IS e_y, BALLOS_ROLLS_Y2
	lda #311
	sta e_state
	jmp rolls_y
; 313: along the ceiling to the right. The open eyes keep e_count3 above 0; when none is open any more he leaves the way near the middle, to 400
rolls_top:
	stz e_dir			; DIR_RIGHT
	lda #BALLOS_ROLLS
	jsr rolls_across
	IF_MORE e_x, BALLOS_ROLLS_X2, @corner
@asks:	lda e_count3
	bne @counts
@none:	IF_MORE e_x, BALLOS_LEAVES_1, :+
	jmp rolls_x
:	IF_LESS e_x, BALLOS_LEAVES_2, :+
	jmp rolls_x
:	lda #400
	sta e_state
	jmp rolls_x
@counts:
	unless_tick @on
	dec e_count3
	beq @none
@on:
	jmp rolls_x
@corner:
	PLACE_IS e_x, BALLOS_ROLLS_X2
	inc e_state
	bra @asks
; One step across, or up and down (rolls_along), by the speed A, which becomes his; the other speed is 0. Change A
rolls_across:
	sta e_xspeed
	stz e_yspeed
	MOVE_BY_A e_x
	rts
rolls_along:
	sta e_yspeed
	stz e_xspeed
	MOVE_BY_A e_y
	rts

; ---- The parts hang on him: across, and up and down (hangs_y). Change A
hangs_x:
	lda e_x
	sta a:PART3 + r_x
	sta a:PART4 + r_x
	sta a:PART5 + r_x
	sec
	sbc #BALLOS_EYE_X
	sta a:PART1 + r_x
	lda e_x + 2
	sta a:PART3 + r_x + 2
	sta a:PART4 + r_x + 2
	sta a:PART5 + r_x + 2
	sbc #0
	sta a:PART1 + r_x + 2
	lda e_x
	clc
	adc #BALLOS_EYE_X
	sta a:PART2 + r_x
	lda e_x + 2
	adc #0
	sta a:PART2 + r_x + 2
	rts
hangs_y:
	lda e_y
	sta a:PART3 + r_y
	sta a:PART5 + r_y
	sec
	sbc #BALLOS_EYE_Y
	sta a:PART1 + r_y
	sta a:PART2 + r_y
	lda e_y + 2
	sta a:PART3 + r_y + 2
	sta a:PART5 + r_y + 2
	sbc #0
	sta a:PART1 + r_y + 2
	sta a:PART2 + r_y + 2
	lda e_y
	sec
	sbc #BALLOS_HEAD
	sta a:PART4 + r_y
	lda e_y + 2
	sbc #0
	sta a:PART4 + r_y + 2
	rts

; ---- All other states. A = the state
others:	IS_STATE 203, lies
	IS_STATE 204, jumps
	IS_STATE 411, spikes
	IS_STATE 101, waits
	IS_STATE 102, falls
	IS_STATE 103, opens
	IS_STATE 221, falls_shut
	IS_STATE 301, rises
	IS_STATE 401, to_middle
	IS_STATE 1001, dies
	IS_STATE 1002, ends
	IS_STATE 100, to_falls
	IS_STATE 200, to_lies
	IS_STATE 201, lies_down
	IS_STATE 220, to_falls_shut
	IS_STATE 300, to_rises
	IS_STATE 400, to_middle_0
	IS_STATE 410, before_spikes
	IS_STATE 420, to_turns
	IS_STATE 1000, to_dies
	cmp #0
	bne :+
	jmp begins
:	jmp looks			; 1, 104, 222, 310: he waits

; First form. 100: he will come down where Quote is now, and a mark (333) blinks there; 101 waits, 102 falls
to_falls:
	lda #101
	sta e_state
	stz e_timer
	stz e_frame
	jsr plain_new
	lda p_x
	sta e_x
	sta new_x
	lda p_x + 2
	sta e_x + 2
	sta new_x + 2
	PLACE_IS new_y, POS($26000)
	stz new_dir			; DIR_RIGHT
	lda #TYPE_BALLOS_TARGET
	BOSS_MAKES
	jsr hangs_x
waits:	BALLOS_COUNTS 30
	inc e_state
	jmp looks
falls:	jsr drops_40
	bcc @hangs
	inc e_state
	stz e_timer
	BOSS_QUAKE_STRONG 30
	BOSS_SOUND SOUND_BLAST
	; Quote is below him
	lda e_y
	clc
	adc #POS($6000)
	tay
	lda e_y + 2
	adc #0
	cpy p_y
	sbc p_y + 2
	bpl @no_hurt
	lda p_x
	sec
	sbc e_x
	tay
	lda p_x + 2
	sbc e_x + 2
	beq @right
	inc a
	bne @no_hurt
	cpy #.loword(1 - POS($3000))
	bcc @no_hurt
	bra @hurt
@right:	cpy #POS($3000)
	bcs @no_hurt
@hurt:	lda #BALLOS_CRUSHES
	jsr player_hurt
@no_hurt:
	jsr clouds_below
	jsr throws_him
@hangs:	jsr hangs_y
	jmp looks
; 103: 50 steps after he has come down he opens his eyes; then he waits for his script (104)
opens:	unless_tick @end
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(50)
	bne @end
	inc e_state
	EYES_ARE 100
@end:	jmp looks

; 200, 201, 203: he lies, 50 steps or every third time 150, then he jumps to the side on which Quote is
to_lies:
	lda #201
	sta e_state
	stz e_count3
lies_down:
	lda #203
	sta e_state
	stz e_xspeed
	stz e_damage
	lda e_count3
	inc a
	sta e_count3
	ldx #TIME(50)
	IS_MULTIPLE 3, :+
	ldx #TIME(150)
:	stx e_timer
lies:	unless_tick @end
	dec e_timer
	beq @up
	bpl @end
@up:	inc e_state
	lda #.loword(-BALLOS_JUMP)
	sta e_yspeed
	lda e_x				; carry: Quote is to the right of him
	cmp p_x
	lda e_x + 2
	sbc p_x + 2
	asl a
	lda #BALLOS_ACROSS
	bcs :+
	lda #.loword(-BALLOS_ACROSS)
:	sta e_xspeed
@end:	jmp looks
; 204: he jumps, and turns at two places of the room. Where he lands, he lies again (201)
jumps:	IF_LESS e_x, BALLOS_LEFT, @right
	IF_MORE e_x, BALLOS_RIGHT, @left
@goes:	MOVE_X
	jsr hangs_x
	lda #BALLOS_DROPS
	jsr drops
	bcs @lands
	jsr hangs_y
	jmp looks
@right:	lda #BALLOS_ACROSS
	sta e_xspeed
	bra @goes
@left:	lda #.loword(-BALLOS_ACROSS)
	sta e_xspeed
	bra @goes
@lands:	lda #201
	sta e_state
	stz e_timer
	lda e_y
	clc
	adc #POS($7000)
	tay
	lda e_y + 2
	adc #0
	cpy p_y
	sbc p_y + 2
	bpl :+
	lda #BALLOS_CRUSHES
	jsr player_hurt
:	jsr throws_him
	BOSS_QUAKE_STRONG 30
	BOSS_SOUND SOUND_QUAKE
	; Bones fly to both sides
	jsr plain_new
	NEW_AT_BODY POS($6800)
	lda e_x
	sec
	sbc #POS($1800)
	sta new_x
	lda e_x + 2
	sbc #0
	sta new_x + 2
	lda #TYPE_BALLOS_BONE_SPAWNER
	BOSS_MAKES
	jsr plain_new
	NEW_AT_BODY POS($6800)
	lda e_x
	clc
	adc #POS($1800)
	sta new_x
	lda e_x + 2
	adc #0
	sta new_x + 2
	stz new_dir			; DIR_RIGHT
	lda #TYPE_BALLOS_BONE_SPAWNER
	BOSS_MAKES
	BOSS_SOUND SOUND_BLAST
	jsr clouds_below
	jsr hangs_y
	jmp looks

; Second form. 220, 221: he falls to the floor and shuts his eyes
to_falls_shut:
	inc e_state
	lda #BALLOS_LIFE_2
	sta e_hp
	EYES_ARE 200
	stz e_xspeed
	stz e_frame
	stz e_shaking
	lda #$FF00
	and a:boss_blink
	sta a:boss_blink
falls_shut:
	jsr drops_40
	bcc @hangs
	inc e_state
	stz e_timer
	BOSS_QUAKE_STRONG 30
	BOSS_SOUND SOUND_QUAKE
	jsr clouds_below
	jsr throws_him
@hangs:	jsr hangs_y
	jmp looks

; 300: the eight eyes come out while he rises; 301: until he is at the height at which he will roll
to_rises:
	inc e_state
	stz e_timer
	stz a:ballos_i
@four:	jsr plain_parent
	NEW_AT_BODY 0
	lda a:ballos_i
	bne :+
	inc a				; the original's direction 0 is 1 here
:	jsr @eye
	jsr plain_parent
	NEW_AT_BODY 0
	lda a:ballos_i
	clc
	adc #544			; every second one opens again in the third form
	jsr @eye
	lda a:ballos_i
	clc
	adc #64
	sta a:ballos_i
	cmp #256
	bcc @four
	jsr covers
	bra rises
; One of them. A = its angle on the circle, 0 to 255, + 512 when it opens again in the third form
@eye:	sta new_dir
	lda #TYPE_BALLOS_ROTATOR
	ldy #90
	jmp create_object
rises:	PLACE_IS e_ymark, BALLOS_ROLLS_Y2
	jsr pulled
	BALLOS_COUNTS 50
	lda #310
	jmp there

; Third form. 400, 401: he sinks from the ceiling to the middle of the room, then his eight platforms come out
to_middle_0:
	inc e_state
	stz e_timer
	stz e_xspeed
	stz e_yspeed
	lda #339
	jsr type_delete
to_middle:
	PLACE_IS e_ymark, BALLOS_MIDDLE
	jsr pulled
	BALLOS_COUNTS 50
	stz a:ballos_i
@eight:	jsr plain_parent
	NEW_AT_BODY 0
	lda a:ballos_i
	bne :+
	inc a
:	sta new_dir
	lda #TYPE_BALLOS_PLATFORM
	ldy #80
	jsr create_object
	lda a:ballos_i
	clc
	adc #32
	sta a:ballos_i
	cmp #256
	bcc @eight
	jsr covers
	lda #410
; He is there: just at the mark. A = the next state
there:	sta e_state
	stz e_timer
	.if STEPS <> 50
	lda e_ymark
	sta e_y
	lda e_ymark + 2
	sta e_y + 2
	jsr hangs_y
	.endif
	jmp looks
; He comes nearer to the height e_ymark by an eighth of the way in a step, with his parts. Changes A, at 50 steps Y, w_1, w_2, too
pulled:	PULL_FACTOR PULL_8TH
	PULL_NEARER e_y, e_ymark, 3
	jmp hangs_y

; 411: spikes rise from the floor, one every 30 steps from left to right, with a noise
before_spikes:
	BALLOS_COUNTS 50
	stz e_timer
	inc e_state
	stz a:ballos_beat
	stz a:ballos_row
	stz a:ballos_spike
	jmp looks
spikes:	unless_tick @end
	inc e_timer
	lda a:ballos_beat
	inc a
	cmp #6
	bcc :+
	lda #0
:	sta a:ballos_beat
	lda a:ballos_row
	inc a
	cmp #TIME(30)
	bcc :+
	inc a:ballos_spike
	lda #0
:	sta a:ballos_row
	cmp #1
	bne @noise
	jsr plain_new
	lda a:ballos_spike
	inc a
	sta FACTOR_1
	lda #POS($4000)
	sta FACTOR_2
	nop
	nop
	lda PRODUCT
	sta new_x
	lda PRODUCT + 2
	sta new_x + 2
	PLACE_IS new_y, BALLOS_SPIKES
	lda #TYPE_BALLOS_SPIKES
	ldy #384
	jsr create_object
@noise:	lda a:ballos_beat
	cmp #3
	bcc :+
	BOSS_SOUND SOUND_QUAKE
:	lda e_timer
	cmp #TIME(540) + 1
	bcc @end
	lda #420
	sta e_state
@end:	jmp looks

; 420: he turns red, in a cloud of smoke, with open eyes. From now on shots hurt his body
to_turns:
	inc e_state
	stz e_timer
	stz e_animtimer
	BOSS_QUAKE_STRONG 30
	BOSS_SOUND SOUND_EXPLOSION
	EYES_ARE 102
	lda #2
	sta a:ballos_red
	lda #BIT_SHOOTABLE
	tsb a:PART3 + r_bits
	tsb a:PART4 + r_bits
	tsb a:PART5 + r_bits
	.ifdef POOLS
	lda #60
	tay
	ldx #BALLOS_CLOUDS
	jsr boss_smokes
	.else
	jsr plain_new
	lda #BALLOS_CLOUDS
	sta a:ballos_i
@cloud:	ldx #.loword(-60)
	ldy #60
	jsr beside_x
	ldx #.loword(-60)
	ldy #60
	jsr beside_y
	lda #DIR_LEFT
	sta new_dir
	lda #TYPE_CLOUD
	ldy #0
	jsr create_object
	dec a:ballos_i
	bne @cloud
	.endif
	jmp turns

; ---- What the third form throws
; Eight archers (350) at the end of the room on that side of him on which Quote is, at heights by chance
butes:	stz e_timer
	lda #8
	sta a:ballos_i
@bute:	jsr plain_new
	ldx #.loword(-4)
	ldy #4
	jsr random_between
	jsr quarter_tiles
	sta new_x
	stx new_x + 2
	lda e_x				; is Quote to the right of him?
	cmp p_x
	lda e_x + 2
	sbc p_x + 2
	bpl @left
	lda new_x
	clc
	adc #.loword(POS($4E000))
	sta new_x
	lda new_x + 2
	adc #.hiword(POS($4E000))
	sta new_x + 2
	bra @height
@left:	stz new_dir			; DIR_RIGHT
@height:
	ldx #8
	ldy #68
	jsr random_between
	jsr quarter_tiles
	sta new_y
	stx new_y + 2
	lda #TYPE_BUTE_ARCHER_RED
	BOSS_MAKES
	dec a:ballos_i
	bne @bute
	jmp energy
; In: A = quarters of a tile, may be below 0. Out: X:A = that as a place, X its high word
quarter_tiles:
	sta FACTOR_1
	lda #POS($800)
	sta FACTOR_2
	nop
	nop
	ldx PRODUCT + 2
	lda PRODUCT
	rts
; A sword (353) at three counts, 270, 280 and 290, up out of his head with four clouds. A = e_timer, just compared with TIME(270)
sword:	beq @comes
	cmp #TIME(280)
	beq @comes
	cmp #TIME(290)
	bne @end
@comes:	jsr plain_new
	NEW_AT_BODY -POS($6800)
	lda #DIR_UP
	sta new_dir
	lda #TYPE_BUTE_SWORD_RED
	BOSS_MAKES
	BOSS_SOUND SOUND_ENERGY_SHOT
	lda #4
	sta a:ballos_i
@cloud:	NEW_AT_BODY -POS($6800)
	CLOUD
	dec a:ballos_i
	bne @cloud
@end:	jmp energy
; Red energy (270) that falls from his lower half, from a place by chance
gives:	jsr plain_new
	ldx #.loword(-40)
	ldy #40
	jsr beside_x
	ldx #0
	ldy #40
	jsr beside_y
	lda #DIR_DOWN
	sta new_dir
	lda #TYPE_RED_ENERGY
	ldy #0
	jsr create_object
	jmp looks

; ---- He is beaten: nobody stands on him any more
to_dies:
	inc e_state
	stz e_timer
	EYES_ARE 300
	lda #2
	sta a:ballos_red
	lda #BIT_HARD | BIT_SOFT
	trb e_bits
	trb a:PART3 + r_bits
	trb a:PART4 + r_bits
	trb a:PART5 + r_bits
dies:	unless_tick @end
	lda e_timer
	inc a
	sta e_timer
	bit #3
	bne @smoke
	IS_MULTIPLE 3, @smoke
	BOSS_SOUND SOUND_BLAST
@smoke:	lda #60
	tay
	jsr boss_place_near
	D_ZERO
	lda #0				; the original's spread of 1 is less than a pixel
	ldx #1
	jsr smoke_right
	D_PARTS
	lda e_timer
	cmp #TIME(150) + 1
	bcc @end
	stz e_timer
	inc e_state
	BOSS_STAR
	BOSS_SOUND SOUND_EXPLOSION
@end:	jmp looks
; 1002: the star covers him. After 50 steps his parts are gone, with the archers and the spikes
ends:	unless_tick @end
	BOSS_QUAKE_STRONG 40
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(50)
	bne @end
	.repeat 6, N
	stz a:.ident(.sprintf("PART%d", N)) + r_type
	.endrepeat
	lda #TYPE_BUTE_ARCHER_RED
	jsl obj_delete_type
	lda #TYPE_BALLOS_SPIKES
	jsl obj_delete_type
	stz e_xmark			; ... and the row on the floor with them
@end:	jmp looks

; ---- The eyes, one step while ballos_eyes is not 0. They open (100, 101), are open (102), shut (200, 201), burst (300). Part 1 has their state, and
; part 2 gets a copy. Then on to looks_2
eyes:	lda a:PART1 + r_state
	cmp #101
	beq @opens
	cmp #201
	beq @shuts
	cmp #100
	beq @to_open
	cmp #200
	beq @to_shut
	cmp #300
	beq @bursts
	lda #3				; 102
	bra @done
@to_open:
	inc a
	sta a:PART1 + r_state
	stz a:PART1 + r_frame
	stz a:PART1 + r_animtimer
@opens:	jsr @counts
	bcc @end
	inc a
	cmp #3
	bcc @is
	ldx #102
	stx a:PART1 + r_state
	bra @done
@to_shut:
	inc a
	sta a:PART1 + r_state
	lda #3
	sta a:PART1 + r_frame
	stz a:PART1 + r_animtimer
@shuts:	jsr @counts
	bcc @end
	dec a
	bne @is
	ldx #202
	stx a:PART1 + r_state
@done:	stz a:ballos_eyes
; Both have picture A
@is:	sta a:PART1 + r_frame
@end:	lda a:PART1 + r_state
	sta a:PART2 + r_state
	lda a:PART1 + r_animtimer
	sta a:PART2 + r_animtimer
	lda a:PART1 + r_frame
	cmp a:PART2 + r_frame
	beq :+
	sta a:PART2 + r_frame
	jsr face
:	jmp looks_2
; Three steps for each picture. Out: carry set = this one is over, A = its number. Changes A
@counts:
	unless_tick @not
	lda a:PART1 + r_animtimer
	inc a
	sta a:PART1 + r_animtimer
	cmp #TIME(2) + 1
	bcc @still
	stz a:PART1 + r_animtimer
	lda a:PART1 + r_frame
	rts
@not:	clc
@still:	rts
@bursts:
	inc a
	sta a:PART1 + r_state
	lda #.loword(-POS($800))
	ldx #.loword(PART1 - PARTS)
	jsr @smokes
	lda #POS($800)
	ldx #.loword(PART2 - PARTS)
	jsr @smokes
	lda #4
	bra @done
; Ten clouds at a part, A beside it across. X = the part less PARTS, A = a way with its sign. Changes A, X, Y, new_*
@smokes:
	ldy #0
	cmp #0
	bpl :+
	dey
:	clc
	adc a:PARTS + r_x,x
	sta new_x
	tya
	adc a:PARTS + r_x + 2,x
	sta new_x + 2
	lda a:PARTS + r_y,x
	sta new_y
	lda a:PARTS + r_y + 2,x
	sta new_y + 2
	D_ZERO
	lda #4
	ldx #10
	jsr smoke_right
	D_PARTS
	rts
; Another picture of the eyes: A = its number, 0 shut to 3 open, 4 burst. Shots hurt them only when they are open, and the look has to be made again.
; Changes A, X
face:	pha
	cmp #3
	beq @open
	bcs @look			; burst: nothing changes
	lda #BIT_SHOOTABLE
	trb a:PART1 + r_bits
	trb a:PART2 + r_bits
	bra @look
@open:	lda #BIT_SHOOTABLE
	tsb a:PART1 + r_bits
	tsb a:PART2 + r_bits
@look:	pla
	asl a
	tax
	lda f:faces,x
	ldx a:ballos_red
	beq :+
	cmp #LOOK_BALLOS_ROCK
	bne :+
	lda #LOOK_BALLOS_RED
:	sta a:ballos_look
	inc a:ballos_stale
	rts
faces:	.word LOOK_BALLOS_EYES, LOOK_BALLOS_EYES_HALF, LOOK_BALLOS_EYES_SHUT, LOOK_BALLOS_ROCK, LOOK_BALLOS_RED_EYES

; ---- Helpers
; He falls, faster by A (drops) or by BALLOS_FALLS (drops_40) in each step. Out: carry set = he lies on the floor, just there. Change A
drops_40:
	lda #BALLOS_FALLS
drops:	clc
	adc e_yspeed
	cmp #BALLOS_FASTEST + 1
	bmi :+
	lda #BALLOS_FASTEST
:	sta e_yspeed
	MOVE_Y
	IF_MORE e_y, BALLOS_FLOOR, :+
	clc
	rts
:	PLACE_IS e_y, BALLOS_FLOOR
	stz e_yspeed
	sec
	rts
; Quote is thrown up when he stands on the floor. Changes A
throws_him:
	bit p_touch			; TOUCH_FLOOR
	bpl :+
	lda #.loword(-BALLOS_THROWS)
	sta p_yspeed
:	rts
.assert TOUCH_FLOOR = $8000, error, "throws_him"
; 16 clouds along his lower edge. Changes A, X, Y, new_*
clouds_below:
	lda #16
	sta a:ballos_i
@cloud:	ldx #.loword(-40)
	ldy #40
	jsr beside_x
	lda e_y
	clc
	adc #POS($5000)
	sta new_y
	lda e_y + 2
	adc #0
	sta new_y + 2
	CLOUD
	dec a:ballos_i
	bne @cloud
	rts
; new_x (beside_x) or new_y (beside_y) = his place and X to Y pixels further, by chance. Change A, X, Y
beside_x:
	jsr random_between
	jsr boss_pixels
	clc
	adc e_x
	sta new_x
	txa
	adc e_x + 2
	sta new_x + 2
	rts
beside_y:
	jsr random_between
	jsr boss_pixels
	clc
	adc e_y
	sta new_y
	txa
	adc e_y + 2
	sta new_y + 2
	rts
; A new object that looks left, stands and has no parent; or him as its parent (plain_parent). Change A
plain_new:
	stz new_parent
	bra :+
plain_parent:
	lda #BOSS_HANDLE
	sta new_parent
:	lda #DIR_LEFT
	sta new_dir
	stz new_xspeed
	stz new_yspeed
	rts
; The cover of 343 and 344 (see the head): nothing at 60 steps. Changes A, X, Y, new_*
covers:
	.if STEPS = 50
	jsr plain_parent
	NEW_AT_BODY 0
	lda #TYPE_BALLOS_BODY
	ldy #24
	jsr create_object
	.repeat 2, N
	jsr plain_parent
	NEW_AT_BODY -BALLOS_EYE_Y
	.repeat 2, W
	lda a:.ident(.sprintf("PART%d", N + 1)) + r_x + 2 * W
	sta new_x + 2 * W
	.endrepeat
	.if N = 1
	stz new_dir			; DIR_RIGHT
	.endif
	lda #TYPE_BALLOS_SHUT_EYE
	ldy #32
	jsr create_object
	.endrepeat
	.endif
	rts

; ---- 0: he and all his parts, above the room
begins:	BEGIN_FIELDS first, first_end
	lda #LOOK_BALLOS_EYES
	sta a:ballos_look
	stz a:ballos_red
	stz a:ballos_eyes
	inc a:ballos_stale
	jsr hangs_x
	jsr hangs_y
	jmp looks
first:	BEGINS PART0, r_type, PART_ALIVE
	BEGINS PART0, r_state, 1
	BEGINS PART0, r_dir, DIR_LEFT
	BEGINS_AT PART0, BALLOS_X, BALLOS_Y
	BEGINS PART0, r_sounds, SOUND_GROWL
	BEGINS_BOX PART0, POS($4000), POS($4000), POS($6000), POS($6000)
	BEGINS PART0, r_bits, BIT_SHOWS_DAMAGE | BIT_KILL_EVENT | BIT_HARD | BIT_NO_WALLS
	BEGINS PART0, r_size, 3
	BEGINS PART0, r_damage, 0
	BEGINS PART0, r_event, 1000
	BEGINS PART0, r_hp, BALLOS_LIFE
	.repeat 2, N
	BEGINS .ident(.sprintf("PART%d", N + 1)), r_type, PART_OF_0
	BEGINS .ident(.sprintf("PART%d", N + 1)), r_bits, BIT_NO_WALLS
	BEGINS .ident(.sprintf("PART%d", N + 1)), r_hp, 10000
	BEGINS_VIEW .ident(.sprintf("PART%d", N + 1)), 12, 12, 0, 16
	BEGINS_BOX .ident(.sprintf("PART%d", N + 1)), POS($1800), POS($1800), 0, POS($2000)
	.endrepeat
	BEGINS PART1, r_dir, DIR_LEFT
	BEGINS PART2, r_dir, DIR_RIGHT
	BEGINS PART3, r_type, PART_OF_0
	BEGINS PART3, r_dir, DIR_LEFT
	BEGINS PART3, r_bits, BIT_SOFT | BIT_STOPS_SHOTS | BIT_NO_WALLS
	BEGINS_VIEW PART3, 60, 60, 60, 60
	BEGINS_BOX PART3, POS($6000), POS($6000), POS($3000), POS($4000)
	BEGINS PART4, r_type, PART_OF_0
	BEGINS PART4, r_dir, DIR_LEFT
	BEGINS PART4, r_bits, BIT_SOFT | BIT_STOPS_SHOTS | BIT_NO_WALLS
	BEGINS_BOX PART4, POS($4000), POS($4000), POS($1000), POS($1000)
	BEGINS PART5, r_type, PART_OF_0
	BEGINS PART5, r_dir, DIR_LEFT
	BEGINS PART5, r_bits, BIT_STOPS_SHOTS | BIT_NO_WALLS | BIT_HARD
	BEGINS_BOX PART5, POS($4000), POS($4000), 0, POS($6000)
first_end:
