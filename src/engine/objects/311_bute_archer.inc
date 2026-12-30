; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 311
; NAME bute_archer
; BANK 7
; SPRITES 440
; Bute with a bow (type 311) in Sacred Ground B3 (room 82): it stands and shoots arrows (312), straight at Quote when he is near, upwards else. The
; original's 0x464090.
; States: 0 new, 1 waits until he is near and in front of it, 10 and 11 aims, 20 and 21 its bow flashes, 30 and 31 it has shot, 40 rests.
; Hit for 8 it is a dying bute (316) from the next step on. e_timer = steps in this state, e_timer2 = 1: it aims upwards.
ARCHER_ARROW	= SPEED($600)
ARCHER_SEES_X	= POS($28000)
ARCHER_SEES_Y	= POS($14000)
ARCHER_NEAR	= POS($1C000)
ARCHER_ABOVE	= POS($1000)
ARCHER_FAR_X	= POS($2C000)
ARCHER_FAR_Y	= POS($1E000)
ARCHER_AIMS	= TIME(10)
ARCHER_WAITS	= TIME(30)
ARCHER_RESTS	= TIME(150)
ARCHER_BEATEN	= 992

.include "shared_turns.inc"

; Goes to `far` when he is further away than this, exactly as far is near; 13 cycles. Changes A
.macro ARCHER_REACHES pos, player, distance, far
	.local @near, @below
	lda pos + 1
	sec
	sbc player + 1
	bmi @below
	cmp #(distance) / 256
	bcc @near
	bne far
	sep #$20
	.a8
	lda player
	cmp pos
	rep #$20
	.a16
	bcc far
	bra @near
@below:	cmp #.loword(-((distance) / 256))
	bcc far
	bne @near
	sep #$20
	.a8
	lda pos
	cmp player
	rep #$20
	.a16
	bcc far
@near:
.endmacro

	ROUTINE bute_archer
	lda e_state
	dec a
	bne @to_others
@waits:	lda e_dir			; until he comes in front of it for the first time
	dec a
	bne @looks_right
	lda e_x + 1
	sec
	sbc p_x + 1
	beq @same_left
	cmp #ARCHER_SEES_X / 256
	bcc @sees
	beq @farthest_left
	bra @ends
@to_others:
	jmp @others
@looks_right:
	lda p_x + 1
	sec
	sbc e_x + 1
	beq @same_right
	cmp #ARCHER_SEES_X / 256
	bcc @sees
	bne @ends
@same_left:				; just at a border: the lowest bytes decide
	sep #$20
	.a8
	lda p_x
	cmp e_x
	bra @border
@farthest_left:
@same_right:
	.a16
	sep #$20
	.a8
	lda e_x
	cmp p_x
@border:
	rep #$20
	.a16
	bcs @ends
@sees:
	WITHIN e_y, p_y, ARCHER_SEES_Y, @ends
	lda #10
	sta e_state
@ends:	lda e_hp
	cmp #ARCHER_BEATEN + 1
	bmi @beaten
	NEXT_OBJECT
@beaten:
	TURNS_INTO TYPE_BEATEN_BUTE
	stz e_state
	NEXT_OBJECT
@to_ends_1:
	jmp @ends

; State 40: a rest, whose count starts again as long as he is far away
@rests:	lda e_frame
	beq :+
	stz e_frame
	PICTURE_CHANGED
:	ARCHER_REACHES e_x, p_x, ARCHER_FAR_X, @far
	ARCHER_REACHES e_y, p_y, ARCHER_FAR_Y, @far
	unless_tick @to_ends_1
	lda e_timer
	inc a
	sta e_timer
	cmp #ARCHER_RESTS + 1
	bcc @to_ends
	lda #10
	sta e_state
	jmp @ends
@far:	stz e_timer
	jmp @ends
@to_shoots:
	jmp @shoots
@to_flashes:
	jmp @flashes
@to_rests:
	jmp @rests

; Any state but 1
@others:
	lda e_state
	cmp #40
	beq @to_rests
	cmp #21
	beq @to_flashes
	bcs @to_shoots
	cmp #11
	beq @aims
	cmp #10
	beq @begins
	cmp #20
	beq @to_begins_flash
	cmp #0
	bne @to_ends
	lda #1
	sta e_state
	jmp @waits
@to_begins_flash:
	jmp @begins_flash
@to_ends:
	jmp @ends
@begins:
	inc a				; the timer goes on from the state before: only the first time it takes 10 steps
	sta e_state
@aims:	FACE_PLAYER
	WITHIN e_x, p_x, ARCHER_NEAR, @upwards
	lda e_y + 1			; not more than 8 pixels above it
	sec
	sbc p_y + 1
	bmi @straight
	cmp #ARCHER_ABOVE / 256
	bcc @straight
	bne @upwards
	sep #$20
	.a8
	lda e_y
	cmp p_y
	rep #$20
	.a16
	bcs @upwards
; The first picture of aiming straight ahead is 1, of aiming upwards 4
@straight:
	stz e_timer2
	lda #1
	bra @aimed
@upwards:
	lda #1
	sta e_timer2
	lda #4
@aimed:	cmp e_frame
	beq :+
	sta e_frame
	PICTURE_CHANGED
:	unless_tick @no_tick
	inc e_timer
@no_tick:				; the timer of an earlier state may have passed the end already: that does not wait for the clock
	lda e_timer
	cmp #ARCHER_AIMS + 1
	bcc @on
	lda #20
	sta e_state
@on:	jmp @ends

@begins_flash:
	inc a
	sta e_state
	stz e_timer
@flashes:
	unless_tick @on			; two pictures, one step each
	lda e_timer2
	bne @up_flash
	lda e_frame
	inc a
	cmp #3
	bcc @flash_shown
	lda #1
	bra @flash_shown
@up_flash:
	lda e_frame
	inc a
	cmp #6
	bcc @flash_shown
	lda #4
@flash_shown:
	sta e_frame
	PICTURE_IS_A
	lda e_timer
	inc a
	sta e_timer
	cmp #ARCHER_WAITS + 1
	bcc @on
	lda #30
	sta e_state
	jmp @ends

; States from 22 on. 30: the arrow, straight to its side, or to its side and upwards as fast
@shoots:
	cmp #31
	beq @has_shot
	cmp #30
	bne @on
	inc a
	sta e_state
	stz e_timer
	NEW_HERE
	stz new_parent
	lda e_dir
	cmp #DIR_LEFT
	bne @to_right_side
	sta new_dir
	lda #.loword(-ARCHER_ARROW)
	bra @arrow_speed
@to_right_side:
	stz new_dir
	lda #ARCHER_ARROW
@arrow_speed:
	sta new_xspeed
	ldx #3
	lda e_timer2
	beq :+
	ldx #6
	lda #.loword(-ARCHER_ARROW)
:	sta new_yspeed
	stx e_frame
	PICTURE_CHANGED
	MAKE TYPE_BUTE_ARROW
@has_shot:
	unless_tick @to_on
	lda e_timer
	inc a
	sta e_timer
	cmp #ARCHER_WAITS + 1
	bcc :+
	lda #40
	sta e_state
	lda #TIME(101)
	jsr random_below
	sta e_timer
:	jmp @ends
@to_on:	jmp @on
