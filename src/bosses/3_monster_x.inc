; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; BOSS 3 monster_x top 16 segment ENGINE look body shakes 6
; Monster X (MazeW). The original's routine 0x47E6F0 with its five helpers.
; Parts: 0 the inside, which can be shot while the fish missiles come; 1 and 2 its doors; 3 to 6 the targets behind the doors, with 60, 60,
; 100 and 100 points; 7 the picture of the inside; 9 to 12 the treads, two above and two below, soft and solid, which carry everything;
; 13 to 16 the legs between the inside and the treads, which are the launchers of the fish missiles (158).
; States: 0 not there; 1 it is made, 2 it sleeps; 10 it wakes; 100 it drives to the left, 200 to the right; 300 and 400 it brakes; 500 the
; doors open, the targets fire (156), 502 the doors shut; 600 the targets are gone: the doors open a little, the launchers fire, 602 the
; doors shut; 1000 it blows up, 1001 it is gone, and the cat (159) falls out. The scripts set 1 and 10.
; Treads: 10 stands, 100 to the left with a rattle, 102 the same as fast as it can, 200 and 202 to the right, 300 brakes on its way to the left,
; 400 to the right.
;
; At 60 steps: treads, inside and doors move in every frame, the counts, pictures, sounds and shots wait for the clock of 50. The inside
; follows its treads by 1 - (15/16)^(5/6) of the way in each frame.
;
; What it keeps beside the original's fields, to be quick:
;	mx_busy		0: treads and inside stand, so nothing has to be put to its place. $8000: everything has to be made anew, also the heights,
;			which never change after that
;	mx_hurts	which pair of treads runs over him now: 0 none, 1 the upper, 2 the lower one, $FFFF = say it to the treads again
;	mx_runs		all four treads run as fast as they can, $8000 to the left, 1 to the right, else 0: then their steps are one
;			short piece of code. They began at the counts 4, 8, 10 and 12, so their own counts are 4, 6 and 8 behind that of the first one
;	mx_aims		the state of the targets that live: 0, 10 or 11. (One that is dead does not go on, in the original either)
; What it does not keep, because nothing reads it: the places of the doors (they are part of the picture of the inside), those of the targets while the
; doors are shut, the treads' count of steps between two pictures (it follows from their timer), and in state 0 anything but part 0.
;
; The rule for all routines here: one step of part 0's state comes first, by a jump, and every state but 0 ends in `parts`; there all parts have their
; turn in the original's order. D = PARTS and DB = 0, only the monster_tread ones run with D = their own part. A, X, Y are nobody's between them.
;
; Its picture, on layer 2: part 7 shows inside and doors together, one picture for each pixel that they are open.
.include "shared_asks.inc"
.segment "ENGINE"

OWN_VARS
BOSS_VAR "mx_busy", 2
BOSS_VAR "mx_hurts", 2
BOSS_VAR "mx_aims", 2
BOSS_VAR "mx_runs", 2
; LOOK_MONSTER_X_* are the numbers of its pictures (looks.txt): TARGET + target, + 4 while it is about to fire; TREAD_* + the original's frame; LEG + leg;
; DOORS + pixels that the doors are open, while they move; STILL_* the same when they stand and no target lives; RED open by 20 pixels, the picture of a hit;
; DEAD asleep; SHUT_*: STILL_0 with the pixels of living targets that stand out beside the shut doors, of part 4, of part 5 or of both

MX_X		= POS($100000)		; 2048, 200
MX_Y		= POS($19000)
MX_NOWHERE	= POS(-$25800)		; where state 0 leaves it
MX_LIFE		= 700
MX_TREAD_LEFT	= POS($F8000)		; the treads: 64 pixels to each side, y 144 and 256
MX_TREAD_RIGHT	= POS($108000)
MX_TREAD_UP	= POS($12000)
MX_TREAD_LOW	= POS($20000)
MX_NEAR		= POS($800)		; how far above or below its middle a tread runs over him
MX_PULL		= ACCEL($20)
MX_FASTEST	= SPEED($400)
MX_RUNS_OVER	= 10			; damage of a tread
MX_ALL_RUN	= 13			; from this count of a way on all treads have begun
MX_FAST		= TIME(30)		; so long a tread rattles before it runs quietly
MX_FOLLOWS	= 3432			; 65536 * (1 - (15/16)^(5/6))
MX_WAKES	= TIME(100)
MX_DRIVES	= TIME(120)
MX_DRIVES_MOST	= 3			; ways to one side or the other before it brakes
MX_BRAKES	= TIME(50)
MX_OPEN		= TIME(300)
MX_SHUT		= TIME(50)
MX_HIT		= 200			; it shuts when it has lost so many points
MX_DOOR		= SPEED($200)		; a pixel a step
MX_WIDE		= POS($4000)		; how far the doors open for the targets
MX_NARROW	= POS($2800)		; ... for the fish missiles
MX_SHOT		= SPEED($600)
MX_SHOT_EVERY	= TIME(40)
MX_FISH_EVERY	= TIME(120)
MX_LAUNCH_X	= POS($3C00)		; where a missile leaves its leg
MX_LAUNCH_Y	= POS($C00)
MX_WARNS	= TIME(16)		; a target flickers so long before it fires
MX_BLOWS_UP	= TIME(100)
MX_WHITE	= TIME(50)
MX_TARGETS	= PART3

; ---- A tread in the fight, D = PARTS before and after. All else than standing is monster_tread. Changes A, X, Y
.macro MX_TREAD part
	.local at, stands, acts
at	= .ident(.sprintf("PART%d", part))
	lda a:at + r_state
	cmp #100
	bcs acts
	lda a:at + r_bits
	and #BIT_BOUNCY
	beq stands			; it has stood before
	lda a:at + r_state
acts:	tay
	lda #at
	tcd
	tya
	jsr monster_tread
	D_PARTS
stands:
.endmacro

; A leg hangs in the middle between the inside and its tread. field = r_x or r_y. Changes A, Y
.macro MX_LEG part, tread, field
	.local at, on
at	= .ident(.sprintf("PART%d", part))
on	= .ident(.sprintf("PART%d", tread))
	lda field
	clc
	adc a:on + field
	tay
	lda field + 2
	adc a:on + field + 2
	lsr a
	sta a:at + field + 2
	tya
	ror a
	sta a:at + field
.endmacro

.macro MX_ALL_DEAD			; Z set when no target lives
	lda a:PART3 + r_type
	ora a:PART4 + r_type
	ora a:PART5 + r_type
	ora a:PART6 + r_type
.endmacro

; When A, the state, is `number`: on to `where`, which may be far away. Keeps A and X
.macro IN_STATE number, where
	.local no
	cmp #number
	bne no
	jmp where
no:
.endmacro

; ---- One step of part 0: its five long states first, all others from `other` on
BOSS 3, monster_x
	unless_tick to_parts		; everything that it decides by itself counts
	lda e_state
	cmp #101
	beq to_left
	cmp #201
	beq to_right
	cmp #501
	bne :+
	jmp fires
:
	cmp #601
	beq to_missiles
	jmp other
to_missiles:
	jmp missiles
to_parts:
	jmp parts

; ---- 101, 201: it drives, for 120 steps at least and until he is behind it
to_left:
	ldx #100
	bra drives
to_right:
	ldx #200
drives:	lda e_timer
	inc a
	sta e_timer
	cmp #MX_ALL_RUN
	bcc starts
	cmp #MX_DRIVES + 1
	bcc to_parts
	ldy e_count3
	cpy #MX_DRIVES_MOST
	bcc :+
	pha
	txa				; 300 or 400
	clc
	adc #200
	sta e_state
	pla
:	cmp #MX_DRIVES + 2
	bcc to_parts
	lda e_x				; is he behind it? x = his x is not
	cpx #200
	beq @to_right
	cmp p_x
	lda e_x + 2
	sbc p_x + 2
	bcs to_parts
	lda #200
	bra @turns
@to_right:
	lda p_x
	cmp e_x
	lda p_x + 2
	sbc e_x + 2
	bcs to_parts
	lda #100
@turns:	sta e_state
	jmp parts
; Too early for all that: the treads begin or brake one after the other. A = the count, X = their new state
starts:	jsr monster_starts
	jmp parts

; ---- 301, 401: it brakes, then its doors open: for the targets while one lives, else for the launchers. X = 300 or 400, the new state of the treads
brakes:	lda e_timer
	inc a
	sta e_timer
	cmp #MX_ALL_RUN
	bcc starts
	cmp #MX_BRAKES + 1
	bcc to_parts_2
	ldx #500
	MX_ALL_DEAD
	bne :+
	ldx #600
:	stx e_state
to_parts_2:
	jmp parts

; ---- 501: the doors are open, the targets fire
fires:	lda e_timer
	inc a
	sta e_timer
	cmp #MX_OPEN + 1
	bcs @shuts
	MX_ALL_DEAD
	bne to_parts_2
@shuts:	lda #502
	sta e_state
	stz e_timer
	jmp parts

; ---- 601: the launchers fire, the inside can be hit. It shuts after its time, or when it has lost more than MX_HIT points
missiles:
	lda e_timer
	inc a
	sta e_timer
	cmp #MX_OPEN + 1
	bcs @shuts
	lda e_count4
	sec
	sbc #MX_HIT
	sec
	sbc e_hp
	beq to_parts_2
	bmi to_parts_2
@shuts:	lda #602
	sta e_state
	stz e_timer
	jmp parts

; ---- All other states. A = the state
other:	cmp #0
	bne :+
	inc a				; 0: it is not there yet
	sta e_hp
	lda #.loword(MX_NOWHERE)
	sta e_x
	lda #.hiword(MX_NOWHERE)
	sta e_x + 2
	rts
:	cmp #2
	beq to_parts_2
	ldx #300
	IN_STATE 301, brakes
	ldx #400
	IN_STATE 401, brakes
	IN_STATE 503, shut
	IN_STATE 603, shut
	IN_STATE 11, wakes
	IN_STATE 100, begins
	IN_STATE 200, begins
	IN_STATE 300, brakes_now
	IN_STATE 400, brakes_now
	IN_STATE 500, opens
	IN_STATE 502, shuts
	IN_STATE 600, opens
	IN_STATE 602, shuts
	IN_STATE 10, awake
	IN_STATE 1000, blows_up
	IN_STATE 1001, ends
	cmp #1
	bne :+
	jsr monster_made
:	jmp parts

; State 10, 11: it wakes
awake:	lda #11
	sta e_state
	sta a:boss_fights		; from now on nothing else is on layer 2, even when Quote outruns it
	stz e_timer
	stz e_count3
	stz a:PART7 + r_frame
	jsr monster_look
wakes:	ldy #MX_WAKES + 1
	bra waits
; State 503, 603: the doors go shut; then it drives towards him
shut:	ldy #MX_SHUT + 1
waits:	inc e_timer
	cpy e_timer
	beq @drives
	bcs to_parts_3
@drives:
	cpy #MX_WAKES + 1
	bne :+
	stz e_timer
:	ldx #200
	lda p_x				; x > his x?
	cmp e_x
	lda p_x + 2
	sbc e_x + 2
	bcs :+
	ldx #100
:	stx e_state
to_parts_3:
	jmp parts

; State 100, 200: a new way to one side. A = the state
begins:	tax
	inc a
	sta e_state
	stz e_timer
	inc e_count3
	jmp drives
; State 300, 400. A = the state
brakes_now:
	tax
	inc a
	sta e_state
	stz e_timer
	jmp brakes
; State 500, 600: the doors open, for the targets or the missiles
opens:	inc a
	sta e_state
	stz e_timer
	jsr monster_targets
	lda e_state
	ldx #10
	cmp #501
	beq :+
	lda e_hp
	sta e_count4
	ldx #30
:	stx a:PART1 + r_state
	stx a:PART2 + r_state
	.repeat 4, N
	lda #LOOK_MONSTER_X_TARGET + N
	sta a:MX_TARGETS + N * RECORD_SIZE + r_look
	.endrepeat
	lda e_state
	cmp #501
	bne :+
	jmp fires
:	jmp missiles
; State 502, 602
shuts:	inc a
	sta e_state
	stz e_timer
	stz e_count3
	ldx #20
	cmp #503
	beq :+
	ldx #40
:	stx a:PART1 + r_state
	stx a:PART2 + r_state
	jmp shut

; State 1000: it blows up
blows_up:
	BOSS_QUAKE 2
	lda e_timer
	inc a
	sta e_timer
	and #7
	bne :+
	BOSS_SOUND SOUND_LARGE_HURT
:	lda #72
	ldy #64
	jsr boss_place_near
	D_ZERO
	lda #0				; the original's spread of 1 is less than a pixel
	ldx #1
	jsr smoke_right
	D_PARTS
	lda e_timer
	cmp #MX_BLOWS_UP + 1
	bcc parts_2
	stz e_timer
	inc e_state
	BOSS_STAR
	BOSS_SOUND SOUND_EXPLOSION
parts_2:
	jmp parts
; State 1001: the white star covers it; then all parts and the missiles are gone, and the cat falls out
ends:	BOSS_QUAKE 40
	inc e_timer
	lda e_timer
	cmp #MX_WHITE + 1
	bcc parts
	BOSS_GONE
	.repeat 17, N
	stz a:.ident(.sprintf("PART%d", N)) + r_type
	.endrepeat
	stz a:boss_fights
	lda #TYPE_X_MISSILE
	jsl obj_delete_type
	NEW_AT_BODY -POS($3000)
	lda #DIR_LEFT
	sta new_dir
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda #TYPE_X_DEFEATED
	ldy #0
	jsr create_object

; ---- The parts, in the original's order: treads, inside, legs, doors, targets. Nothing of the first half happens while mx_busy says that all stand.
; First the short way: all four treads run as fast as they can (mx_runs)
parts:	lda a:mx_busy
	bne moves
	jmp inside
moves:	lda a:mx_runs
	bne :+
	jmp moves_each
:	bpl moves_right
	.repeat 4, N
	.scope
at	= PART9 + N * RECORD_SIZE
	lda a:at + r_x
	sec
	sbc #MX_FASTEST
	sta a:at + r_x
	bcs :+
	dec a:at + r_x + 2
:
	.endscope
	.endrepeat
	bra moved_on
moves_right:	.repeat 4, N
	.scope
at	= PART9 + N * RECORD_SIZE
	lda a:at + r_x
	clc
	adc #MX_FASTEST
	sta a:at + r_x
	bcc :+
	inc a:at + r_x + 2
:
	.endscope
	.endrepeat
moved_on:	unless_tick runs_on
	inc a:PART10 + r_timer
	inc a:PART11 + r_timer
	inc a:PART12 + r_timer
	lda a:PART9 + r_timer
	inc a
	sta a:PART9 + r_timer
	lsr a
	bcc runs_on			; the other picture at every odd count, the sound at every second of them
	pha
	.repeat 4, N
	lda a:PART9 + N * RECORD_SIZE + r_frame
	eor #1
	sta a:PART9 + N * RECORD_SIZE + r_frame
	clc
	.if N < 2
	adc #LOOK_MONSTER_X_TREAD_UP
	.else
	adc #LOOK_MONSTER_X_TREAD_LOW
	.endif
	sta a:PART9 + N * RECORD_SIZE + r_look
	.endrepeat
	pla
	lsr a
	bcs moves_third
	BOSS_SOUND SOUND_MOTOR
	BOSS_SOUND SOUND_MOTOR
moves_third:	BOSS_SOUND SOUND_MOTOR
runs_on:
	jmp moved

; The long way: each tread by its own state
moves_each:
	MX_TREAD 9
	MX_TREAD 10
	MX_TREAD 11
	MX_TREAD 12
	lda e_timer			; the last one runs as fast as it can? Then all do
	cmp #MX_ALL_RUN
	bcc moved
	lda a:PART12 + r_state
	cmp #103
	bne :+
	lda a:PART12 + r_xspeed
	cmp #.loword(-MX_FASTEST)
	bne moved
	lda #$8000
	bra @all
:	cmp #203
	bne moved
	lda a:PART12 + r_xspeed
	cmp #MX_FASTEST
	bne moved
	lda #1
@all:	ldy e_state			; only while he drives: a script that wakes him anew leaves treads that brake beside others that run
	cpy #101
	beq :+
	cpy #201
	bne moved
:	sta a:mx_runs
moved:

; Is he on the way of the treads, less than 4 pixels above or below their place?
	lda a:p_y + 1
	sec
	sbc #.loword((MX_TREAD_UP - MX_NEAR) / 256)
	cmp #16 * MID / 2
	bcc @upper
	sbc #.loword((MX_TREAD_LOW - MX_TREAD_UP) / 256)
	cmp #16 * MID / 2
	bcc @lower
@none:	lda #0
	bra @hurts
@upper:	tax
	bne :+
	jsr @edge
	beq @none
:	lda #1
	bra @hurts
@edge:	lda a:p_y			; exactly 4 pixels are not enough
	and #$00FF
	rts
@lower:	tax
	bne :+
	jsr @edge
	beq @none
:	lda #2
@hurts:	cmp a:mx_hurts
	beq @follow
	sta a:mx_hurts
	jsr monster_hurts

; The inside follows the middle of its treads by a sixteenth of the way
@follow:
	lda a:PART9 + r_x
	clc
	adc a:PART10 + r_x
	tay
	lda a:PART9 + r_x + 2
	adc a:PART10 + r_x + 2
	tax
	tya
	clc
	adc a:PART11 + r_x
	tay
	txa
	adc a:PART11 + r_x + 2
	tax
	tya
	clc
	adc a:PART12 + r_x
	tay
	txa
	adc a:PART12 + r_x + 2
	lsr a				; / 4: the lower word
	sta w_1
	tya
	ror a
	lsr w_1
	ror a
	sec
	sbc e_x				; at most 32 pixels
	.if STEPS = 50
	bmi @back
	lsr a
	lsr a
	lsr a
	lsr a
	beq @rests
	clc
	adc e_x
	sta e_x
	bcc @place
	inc e_x + 2
	bra @place
@back:	eor #$FFFF
	inc a
	lsr a
	lsr a
	lsr a
	lsr a
	beq @rests
	sta w_1
	lda e_x
	sec
	sbc w_1
	sta e_x
	bcs @place
	dec e_x + 2
	bra @place
	.else
	sta FACTOR_1
	lda #MX_FOLLOWS
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 2
	beq @rests
	bmi @back
	clc
	adc e_x
	sta e_x
	bcc @place
	inc e_x + 2
	bra @place
@back:	clc
	adc e_x
	sta e_x
	bcs @place
	dec e_x + 2
	bra @place
	.endif
@rests:	lda a:PART9 + r_state		; it stands. The treads, too?
	ora a:PART10 + r_state
	ora a:PART11 + r_state
	ora a:PART12 + r_state
	cmp #11
	bcs @place
	lda a:PART9 + r_bits
	ora a:PART10 + r_bits
	ora a:PART11 + r_bits
	ora a:PART12 + r_bits
	and #BIT_BOUNCY
	bne @place
	lda a:mx_busy
	and #$8000
	sta a:mx_busy
@place:

; ---- The inside: it can be hit while the launchers fire
inside:	lda a:PART7 + r_state
	beq @shut
	cmp #11
	beq @open
	cmp #10
	bne legs
	lda #11
	sta a:PART7 + r_state
	lda a:PART7 + r_count1		; the original's count, which nothing reads
	asl a
	asl a
	adc a:PART7 + r_count1
	asl a
	adc #40
	sta a:PART7 + r_timer
	lda #BIT_SHOOTABLE
	tsb e_bits
@open:	lda e_shaking
	bne @flickers
@plain:	lda a:PART7 + r_frame
	beq legs
	stz a:PART7 + r_frame
	bra @looks
@shut:	lda e_bits
	and #BIT_SHOOTABLE
	beq legs
	trb e_bits
	bra @plain
@flickers:
	unless_tick legs
	lda a:boss_blink		; one byte in the original
	tax
	inc a
	and #$00FF
	sta a:boss_blink
	txa
	lsr a
	and #1
	cmp a:PART7 + r_frame
	beq legs
	sta a:PART7 + r_frame
@looks:	jsr monster_look

; ---- The legs: each fires a fish missile every 121 steps, the first ones 30 steps apart
legs:	lda a:PART13 + r_state
	beq doors
	unless_tick doors
	lda a:PART13 + r_state
	cmp #10
	bne @count
	jsr monster_loads
@count:	.repeat 4, N
	lda a:.ident(.sprintf("PART%d", 13 + N)) + r_timer
	bne :+
	ldx #8 * N
	ldy #.ident(.sprintf("PART%d", 13 + N))
	jsr monster_missile
	lda #MX_FISH_EVERY + 1
:	dec a
	sta a:.ident(.sprintf("PART%d", 13 + N)) + r_timer
	.endrepeat

; ---- The doors
doors:	lda a:PART1 + r_state
	beq targets
	jsr monster_doors

; ---- The targets
targets:
	lda a:mx_aims
	bne :+
	jmp places
:
	.if STEPS <> 50
	lda step50
	bne :+
	jmp places
:
	.endif
	lda a:mx_aims
	cmp #10
	bne @count
	jsr monster_aims
@count:	.repeat 4, N
	.scope
at	= MX_TARGETS + N * RECORD_SIZE
	lda a:at + r_type
	beq on
	lda a:at + r_timer
	beq shot
	dec a
	sta a:at + r_timer
	cmp #MX_WARNS - 1
	bcs on
	inc a				; two steps red, two plain
	and #2
	beq :+
	lda #1
:	sta a:at + r_frame
	asl a
	asl a
	adc #LOOK_MONSTER_X_TARGET + N
	sta a:at + r_look
	bra on
shot:	stz a:at + r_frame
	lda #LOOK_MONSTER_X_TARGET + N
	sta a:at + r_look
	ldx #at
	jsr monster_shot
on:
	.endscope
	.endrepeat

; ---- What moves with the inside is put to its place behind everything that asks where it was
places:	lda a:mx_busy
	beq life
	jsr monster_place
; Its end: the life of the inside is 0
life:	lda e_hp
	beq :+
	rts
:	lda e_state
	cmp #2				; not made yet: a room can begin with a frame that does not count, and his life is still 0 there
	bcc @done
	cmp #1000
	bcs @done
	lda #1000
	sta e_state
	stz e_timer
	lda #150
	sta e_shaking
	lda #300
	sta a:PART9 + r_state
	sta a:PART10 + r_state
	sta a:PART11 + r_state
	sta a:PART12 + r_state
	stz a:mx_runs
	inc a:mx_busy
@done:	rts

; The legs, and the targets while the doors are not shut, go with the inside. Changes A, Y
monster_place:
	lda e_x
	sta a:PART7 + r_x
	lda e_x + 2
	sta a:PART7 + r_x + 2
	MX_LEG 13, 9, r_x
	MX_LEG 14, 10, r_x
	MX_LEG 15, 11, r_x
	MX_LEG 16, 12, r_x
	lda a:PART1 + r_count1
	ora a:PART1 + r_state
	beq :+
	jsr monster_targets
:	lda a:mx_busy
	bmi monster_all
	rts
; A target that lives hangs on the inside
.macro MX_TARGET part, field, offset
	.local dead
	lda a:.ident(.sprintf("PART%d", part)) + r_type
	beq dead
	HANG part, field, offset
dead:
.endmacro
; The targets to their places across; up and down they never move. Changes A
monster_targets:
	MX_TARGET 3, r_x, -POS($2C00)
	MX_TARGET 4, r_x, POS($3800)
	MX_TARGET 5, r_x, -POS($1E00)
	MX_TARGET 6, r_x, POS($2200)
	rts

; Everything anew: the heights and all pictures. A = mx_busy, whose highest bit asked for it and goes. Changes A, Y
monster_all:
	inc a
	and #$7FFF
	sta a:mx_busy
	lda e_y
	sta a:PART7 + r_y
	lda e_y + 2
	sta a:PART7 + r_y + 2
	MX_LEG 13, 9, r_y
	MX_LEG 14, 10, r_y
	MX_LEG 15, 11, r_y
	MX_LEG 16, 12, r_y
	MX_TARGET 3, r_y, -POS($2000)
	MX_TARGET 4, r_y, -POS($2000)
	MX_TARGET 5, r_y, POS($1C00)
	MX_TARGET 6, r_y, POS($1C00)
	.repeat 4, N
	lda #LOOK_MONSTER_X_LEG + N
	sta a:.ident(.sprintf("PART%d", 13 + N)) + r_look
	lda a:.ident(.sprintf("PART%d", 9 + N)) + r_frame
	clc
	.if N < 2
	adc #LOOK_MONSTER_X_TREAD_UP
	.else
	adc #LOOK_MONSTER_X_TREAD_LOW
	.endif
	sta a:.ident(.sprintf("PART%d", 9 + N)) + r_look
	.endrepeat
; monster_look: the picture of inside and doors (part 7), by the state, the doors and whether it is hit. Changes A, Y
monster_look:
	lda e_state
	cmp #11
	bcs :+
	lda #2
	sta a:PART7 + r_frame
	lda #LOOK_MONSTER_X_DEAD
	bra @set
:	lda a:PART1 + r_state
	bne @moves
	lda a:PART1 + r_count1
	beq @shut
	cmp #MX_NARROW
	bne @wide
	lda a:PART7 + r_frame
	lsr a
	lda #LOOK_MONSTER_X_STILL_20
	bcc @set
	lda #LOOK_MONSTER_X_RED
	bra @set
@shut:	lda a:PART4 + r_type		; the two targets whose pixels stand out, as long as they live
	beq @first_dead
	lda a:PART5 + r_type
	beq :+
	lda #LOOK_MONSTER_X_SHUT_BOTH
	bra @set
:	lda #LOOK_MONSTER_X_SHUT_1
	bra @set
@first_dead:
	lda a:PART5 + r_type
	beq :+
	lda #LOOK_MONSTER_X_SHUT_2
	bra @set
:	lda #LOOK_MONSTER_X_STILL_0
	bra @set
@wide:	lda #LOOK_MONSTER_X_STILL_32	; the drawing shows DOORS + 32 in its place where a block in front meets a target (BODY_ASKS)
	bra @set
@moves:	lda a:PART1 + r_count1		; whole pixels
	xba
	and #$00FF
	lsr a
	clc
	adc #LOOK_MONSTER_X_DOORS
	ldy a:PART7 + r_frame
	beq @set
	ora #LOOK_FLASH			; hit, and the doors shut on it: the original's inside flickers until they are shut
@set:	sta a:PART7 + r_look
	rts

; The doors go on: one pixel a step. When they are open or shut, what is behind them gets its new state, the targets or the inside and the launchers.
; A = the state of the doors: 10 and 30 they open, 20 and 40 they shut. Changes A, X, Y, w_1
monster_doors:
	cmp #20
	beq @shuts
	cmp #40
	beq @shuts
	cmp #10
	beq @opens
	cmp #30
	beq @opens
	jmp monster_look		; no such state
@opens:	ldy #MX_WIDE
	cmp #10
	beq :+
	ldy #MX_NARROW
:	sty w_1
	lda a:PART1 + r_count1
	clc
	adc #MX_DOOR
	cmp w_1
	beq @set
	bcc @set
	lda w_1
	jsr monster_doors_stand
	ldy #10
	bra @tell
@set:	sta a:PART1 + r_count1
	sta a:PART2 + r_count1
	jmp monster_look
@shuts:	lda a:PART1 + r_count1
	sec
	sbc #MX_DOOR
	bcs @set
	lda #0
	jsr monster_doors_stand
	ldy #0
; Y = the new state of what is behind them: the targets, or the inside and the launchers. X = the state they had
@tell:	cpx #30
	bcs monster_tells_launchers
	sty a:PART3 + r_state
	sty a:PART4 + r_state
	sty a:PART5 + r_state
	sty a:PART6 + r_state
	sty a:mx_aims
	cpy #0
	bne monster_look_2
	.repeat 4, N			; shut: nobody can hit or see them
	.scope
at	= MX_TARGETS + N * RECORD_SIZE
	stz a:at + r_look
	lda a:at + r_type
	beq dead
	stz a:at + r_frame
	lda #BIT_SHOOTABLE
	trb a:at + r_bits
dead:
	.endscope
	.endrepeat
	bra monster_look_2
monster_tells_launchers:
	sty a:PART7 + r_state
	sty a:PART13 + r_state
	sty a:PART14 + r_state
	sty a:PART15 + r_state
	sty a:PART16 + r_state
	cpy #0
	bne monster_look_2
	.repeat 4, N
	stz a:MX_TARGETS + N * RECORD_SIZE + r_look
	.endrepeat
monster_look_2:
	jmp monster_look
; The doors have come to their end and stand. A = how far they are open; it stays. Out: X = the state they had
monster_doors_stand:	sta a:PART1 + r_count1
	sta a:PART2 + r_count1
	ldx a:PART1 + r_state
	stz a:PART1 + r_state
	stz a:PART2 + r_state
	rts

; The targets that live can be hit from now on, and fire one after the other. Changes A
monster_aims:
	lda #11
	sta a:mx_aims
	.repeat 4, N
	.scope
at	= MX_TARGETS + N * RECORD_SIZE
	lda a:at + r_type
	beq dead
	lda #11
	sta a:at + r_state
	lda #TIME(10 * N + 40)
	sta a:at + r_timer
	lda #BIT_SHOOTABLE
	tsb a:at + r_bits
dead:
	.endscope
	.endrepeat
	rts

; Target X fires at him (156), up to 2 of 256 parts of a turn beside him. X = the address of its part. Changes A, X, Y, new_*, w_1
monster_shot:
	lda #MX_SHOT_EVERY
	sta a:r_timer,x
	.repeat 4, N
	lda a:r_x + 2 * N,x
	sta new_x + 2 * N
	.endrepeat
	jsr angle_to_player
	pha
	ldx #.loword(-2)
	ldy #2
	jsr random_between
	clc
	adc 1,s
	and #$00FF
	sta 1,s
	ldx #MX_SHOT
	stx w_1
	jsr sine_times
	sta new_yspeed
	pla
	jsr cosine_times
	sta new_xspeed
	lda #DIR_LEFT
	sta new_dir
	stz new_parent
	lda #TYPE_GAUDI_FLYING_SHOT
	BOSS_MAKES
	BOSS_SOUND SOUND_ENERGY_SHOT
	rts

; The launchers begin, one after the other. Changes A
monster_loads:
	.repeat 4, N
	lda #11
	sta a:.ident(.sprintf("PART%d", 13 + N)) + r_state
	lda #TIME(30 * N + 30)
	sta a:.ident(.sprintf("PART%d", 13 + N)) + r_timer
	.endrepeat
	rts

; A launcher fires a fish missile (158) out of the end of its leg. Y = the address of its part, X = 8 * its number. Changes A, X, Y, new_*
monster_missile:
	lda a:r_x,y
	clc
	adc f:monster_ways,x
	sta new_x
	lda a:r_x + 2,y
	adc f:monster_ways + 2,x
	sta new_x + 2
	lda a:r_y,y
	clc
	adc f:monster_ways + 4,x
	sta new_y
	lda a:r_y + 2,y
	adc f:monster_ways + 6,x
	sta new_y + 2
	txa
	lsr a
	lsr a
	tax
	lda f:monster_dirs,x
	sta new_dir			; the original's number: 158 reads it so
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda #TYPE_X_MISSILE
	BOSS_MAKES
	BOSS_SOUND SOUND_ENERGY_SHOT
	rts
; For each launcher: where its missile begins beside the leg, x and y, and which way it looks
monster_ways:
	.word .loword(-MX_LAUNCH_X), .hiword(-MX_LAUNCH_X), MX_LAUNCH_Y, 0, MX_LAUNCH_X, 0, MX_LAUNCH_Y, 0
	.word .loword(-MX_LAUNCH_X), .hiword(-MX_LAUNCH_X), .loword(-MX_LAUNCH_Y), .hiword(-MX_LAUNCH_Y), MX_LAUNCH_X, 0, .loword(-MX_LAUNCH_Y), .hiword(-MX_LAUNCH_Y)
monster_dirs:
	.word 3, 2, 0, 1

; The treads begin one after the other, at the counts 4, 8, 10 and 12. A = the count, X = their new state. Changes A, mx_runs, mx_busy
monster_starts:
	cmp #4
	bcc @done
	beq @first
	cmp #8
	beq @second
	cmp #10
	beq @third
	cmp #12
	bne @done
	stx a:PART12 + r_state
	bra @busy
@first:	stx a:PART9 + r_state
	bra @busy
@second:
	stx a:PART10 + r_state
	bra @busy
@third:	stx a:PART11 + r_state
@busy:	stz a:mx_runs
	lda a:mx_busy
	ora #1
	sta a:mx_busy
@done:	rts

; mx_hurts has changed, or a tread stands or runs that did not before: what each tread does to him. Out: D = PARTS. Changes A, Y
monster_hurts:
	lda #PART9
	ldy #1
	jsr @tread
	lda #PART10
	jsr @tread
	lda #PART11
	iny
	jsr @tread
	lda #PART12
	jsr @tread
	D_PARTS
	rts
@tread:	tcd
	lda e_state
	cmp #100
	bcc @not
	cpy a:mx_hurts
	bne @not
	lda #MX_RUNS_OVER
	sta e_damage
	lda #BIT_FRONT_ONLY
	tsb e_bits
	rts
@not:	stz e_damage
	lda #BIT_FRONT_ONLY
	trb e_bits
	rts

; The tread's other picture, D = its part: the numbers of a pair differ by one, and the second one is odd. Changes A
.macro MX_OTHER_PICTURE
	.local @second, @set
	lda e_frame
	eor #1
	sta e_frame
	lsr a
	bcs @second
	dec e_look
	bra @set
@second:	inc e_look
@set:
.endmacro

; monster_tread: one step of a tread that does not stand, or has just stopped. In: D = its part, A = its state. Keeps D. Changes A, X, Y
; While it gets faster: 130 to 190 cycles
monster_tread:
	cmp #103
	beq @left
	cmp #203
	beq @right
	cmp #101
	beq @rattles_left
	cmp #201
	beq @rattles_right
	cmp #300
	bcc :+
	jmp monster_tread_brakes
:	cmp #102
	beq @quiet_left
	cmp #202
	beq @quiet_right
	cmp #100
	beq @begins_left
	bcc :+
	ldx #4				; 200
	jsr monster_tread_wakes
	bra @rattles_right
:	stz e_frame			; it stands from now on
	lda #BIT_BOUNCY
	trb e_bits
	jmp monster_tread_look
; 102, 202: from now on without a rattle
@quiet_left:
	unless_tick @left
	jsr @quiet
	bra @left
@quiet_right:
	unless_tick @right
	jsr @quiet
	bra @right
@quiet:	inc e_state
	stz e_frame
	lda #BIT_BOUNCY
	trb e_bits
	jmp monster_tread_look
@begins_left:
	ldx #2
	jsr monster_tread_wakes
; 101, 201: with a rattle
@rattles_left:
	jsr @rattles
@left:	lda e_xspeed			; 103 begins here, too: first the way, then the count
	sec
	sbc #MX_PULL
	bpl @speed
	cmp #.loword(-MX_FASTEST)
	bcs @speed
	lda #.loword(-MX_FASTEST)
	bra @speed
@rattles_right:
	jsr @rattles
@right:	lda e_xspeed
	clc
	adc #MX_PULL
	bmi @speed
	cmp #MX_FASTEST
	bcc @speed
	lda #MX_FASTEST
@speed:	sta e_xspeed
	MOVE_X
	unless_tick @done
	lda e_state
	cmp #103
	beq @counts
	cmp #203
	bne @done
@counts:
	lda e_timer
	inc a
	sta e_timer
	lsr a
	bcc @done			; the other picture at every odd count, the sound at every second of them
	pha
	MX_OTHER_PICTURE
	pla
	lsr a
	bcs @done
	lda #SOUND_MOTOR
	jmp sound_new
@done:	rts
; 101, 201: it gets going: the other picture in every step, the rattle in every second one, and behind the count MX_FAST the next state. Changes A
@rattles:
	unless_tick @done
	MX_OTHER_PICTURE
	lda e_timer
	inc a
	sta e_timer
	cmp #MX_FAST + 1
	bcc :+
	inc e_state
	rts
:	lsr a
	bcc @done
	lda #SOUND_MOTOR_SKIPS
	jmp sound_new

; Its picture from its frame. D = its part. Changes A
monster_tread_look:
	lda e_dir
	cmp #DIR_UP
	beq :+
	lda #LOOK_MONSTER_X_TREAD_LOW - LOOK_MONSTER_X_TREAD_UP
	bra @add
:	lda #0
@add:	clc
	adc #LOOK_MONSTER_X_TREAD_UP
	adc e_frame
	sta e_look
	rts

; It turns, X = its first picture: from now on it can run over him. D = its part; its state becomes the next one. Changes A
monster_tread_wakes:
	stx e_frame
	inc e_state
	lda e_state
	cmp #300
	bcs :+				; the brakes keep the count of the way
	stz e_timer
:	lda #BIT_BOUNCY
	tsb e_bits
	lda #$FFFF
	sta a:mx_hurts
	bra monster_tread_look

; 300, 400 and the states behind them: slower and slower, with the rattle, until it stands in state 10. D = its part, A = its state
monster_tread_brakes:
	ldx #4
	cmp #300
	beq @now
	ldx #2
	cmp #400
	bne @braking
@now:	jsr monster_tread_wakes
@braking:
	.if STEPS <> 50
	lda step50
	beq :+
	.endif
	MX_OTHER_PICTURE
:	lda e_state
	cmp #400
	bcs @from_right
	lda e_xspeed
	clc
	adc #MX_PULL
	beq @still_on
	bmi @still_on
	bra @stands
@from_right:
	lda e_xspeed
	sec
	sbc #MX_PULL
	bmi @stands
@still_on:
	sta e_xspeed
	MOVE_X
	unless_tick @done
	lda e_timer
	lsr a
	bcc @done
	lda #SOUND_MOTOR_SKIPS
	jmp sound_new
@stands:
	stz e_xspeed
	lda #10
	sta e_state
	lda #$FFFF
	sta a:mx_hurts
@done:	rts

; State 1: it is made from the list monster_parts: pairs of a place in RAM and the number that goes there, 0 ends it. An odd place: that part (the
; place less 1) becomes a copy of the part whose place is the second word. Changes A, X, Y
monster_made:
	ldx #0
@next:	lda f:monster_parts,x
	beq @done
	tay
	lda f:monster_parts + 2,x
	inx
	inx
	inx
	inx
	pha
	tya
	lsr a
	bcs @copy
	pla
	sta a:0,y
	bra @next
@copy:	pla
	phx
	tax
	dey
	lda #RECORD_SIZE - 1
	mvn #$00, #$00
	plx
	bra @next
@done:	rts

.macro MX_SAY part, field, value
	.word .ident(.sprintf("PART%d", part)) + field, .loword(value)
.endmacro
.macro MX_PLACE part, field, place
	MX_SAY part, field, .loword(place)
	MX_SAY part, field + 2, .hiword(place)
.endmacro
.macro MX_BOX part, front, top, back, bottom		; the hit box
	MX_SAY part, r_hit_front, front
	MX_SAY part, r_hit_top, top
	MX_SAY part, r_hit_back, back
	MX_SAY part, r_hit_bottom, bottom
.endmacro
.macro MX_VIEW part, front, top, back, bottom		; the picture's, in pixels
	MX_SAY part, r_view_front, front
	MX_SAY part, r_view_top, top
	MX_SAY part, r_view_back, back
	MX_SAY part, r_view_bottom, bottom
.endmacro
.macro MX_COPY part, from
	.word .ident(.sprintf("PART%d", part)) + 1, .ident(.sprintf("PART%d", from))
.endmacro
monster_parts:
	MX_SAY 0, r_hp, MX_LIFE
	MX_SAY 0, r_state, 2
	MX_PLACE 0, r_x, MX_X
	MX_PLACE 0, r_y, MX_Y
	MX_SAY 0, r_dir, DIR_LEFT
	MX_SAY 0, r_sounds, SOUND_GROWL
	MX_BOX 0, POS($3000), POS($3000), POS($3000), POS($3000)
	MX_SAY 0, r_bits, BIT_NO_WALLS | BIT_KILL_EVENT | BIT_SHOWS_DAMAGE
	MX_SAY 0, r_size, 3
	MX_SAY 0, r_event, 1000
	MX_SAY 0, r_frame, 0
	MX_SAY 1, r_type, PART_ALIVE
	MX_SAY 1, r_size, 3
	MX_SAY 1, r_dir, DIR_LEFT
	MX_VIEW 1, 24, 24, 24, 24
	MX_SAY 1, r_bits, BIT_NO_WALLS
	MX_COPY 2, 1
	MX_SAY 2, r_dir, DIR_RIGHT
	MX_SAY 3, r_type, PART_ALIVE
	MX_SAY 3, r_dir, DIR_LEFT
	MX_SAY 3, r_hp, 60
	MX_SAY 3, r_sounds, SOUND_GROWL + SOUND_CRASH * 256
	MX_SAY 3, r_size, 2
	MX_VIEW 3, 8, 8, 8, 8
	MX_BOX 3, POS($A00), POS($A00), POS($A00), POS($A00)
	MX_SAY 3, r_bits, BIT_NO_WALLS
	MX_SAY 3, r_count1, 0
	MX_COPY 4, 3
	MX_SAY 4, r_count1, 1
	MX_COPY 5, 3
	MX_SAY 5, r_count1, 2
	MX_SAY 5, r_hp, 100
	MX_COPY 6, 3
	MX_SAY 6, r_count1, 3
	MX_SAY 6, r_hp, 100
	MX_SAY 7, r_type, PART_ALIVE
	MX_SAY 7, r_dir, DIR_LEFT
	MX_VIEW 7, 52, 24, 52, 24
	MX_SAY 7, r_sounds, SOUND_LARGE_HURT
	MX_BOX 7, POS($1000), POS($3000), POS($1000), POS($2000)
	MX_SAY 7, r_bits, BIT_NO_WALLS
	MX_SAY 7, r_size, 3
	MX_SAY 7, r_frame, 0
	MX_SAY 9, r_type, PART_ALIVE
	MX_SAY 9, r_state, 0
	MX_SAY 9, r_dir, DIR_UP
	MX_PLACE 9, r_x, MX_TREAD_LEFT
	MX_PLACE 9, r_y, MX_TREAD_UP
	MX_VIEW 9, 36, 8, 36, 24
	MX_SAY 9, r_sounds, SOUND_LARGE_HURT
	MX_BOX 9, POS($3800), POS($1000), POS($3800), POS($2000)
	MX_SAY 9, r_bits, BIT_NO_WALLS | BIT_SOFT | BIT_STOPS_SHOTS | BIT_FRONT_ONLY
	MX_SAY 9, r_size, 3
	MX_COPY 10, 9
	MX_PLACE 10, r_x, MX_TREAD_RIGHT
	MX_COPY 11, 9
	MX_SAY 11, r_dir, DIR_DOWN
	MX_PLACE 11, r_y, MX_TREAD_LOW
	MX_SAY 11, r_view_top, 24
	MX_SAY 11, r_view_bottom, 8
	MX_SAY 11, r_hit_top, POS($2000)
	MX_SAY 11, r_hit_bottom, POS($1000)
	MX_COPY 12, 11
	MX_PLACE 12, r_x, MX_TREAD_RIGHT
	MX_COPY 13, 9
	MX_VIEW 13, 30, 16, 42, 16
	MX_SAY 13, r_count3, 9
	MX_SAY 13, r_frame, 0
	MX_SAY 13, r_bits, BIT_NO_WALLS
	MX_COPY 14, 13
	MX_SAY 14, r_view_front, 42
	MX_SAY 14, r_view_back, 30
	MX_SAY 14, r_count3, 10
	MX_SAY 14, r_frame, 1
	MX_COPY 15, 13
	MX_SAY 15, r_count3, 11
	MX_SAY 15, r_frame, 2
	MX_COPY 16, 15
	MX_SAY 16, r_view_front, 42
	MX_SAY 16, r_view_back, 30
	MX_SAY 16, r_count3, 12
	MX_SAY 16, r_frame, 3
	.word mx_busy, $8000
	.word mx_hurts, $FFFF
	.word mx_runs, 0
	.word 0
