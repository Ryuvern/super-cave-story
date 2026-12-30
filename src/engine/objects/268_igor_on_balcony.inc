; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 268
; NAME igor_on_balcony
; BANK 1
; BETWEEN x=balcony_rest_x y=balcony_rest_y
; Igor on the balcony (type 268, room 62): he sleeps until Quote is near (0, 1), walks at him (10, 11), jumps over him (20, 30), lands with a quake
; (40) and spits a fan of shots (50, 51). When Quote is too far away he sleeps again, whatever he was doing, and keeps his speed. The original's
; 0x45B3D0. e_timer = steps in the states 20, 40 and 51.
; Pictures: 0, 1 standing, 2 to 5 walking, 8, 9 his mouth is open, 10 in the air, 11 crouching. balcony_slopes: for FALL_NOTED.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_igor.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "balcony_slopes", 2
OWN "balcony_rest_x", 2
OWN "balcony_rest_y", 2

; To `there` when he shows this picture already, otherwise he shows it from now on
.macro PICTURE_UNLESS number, there
	lda #number
	cmp e_frame
	beq there
	sta e_frame
	PICTURE_CHANGED
.endmacro

; Goes on only while |e_x - p_x| <= distance, otherwise to `no`: WITHIN_2, but the distance itself counts. The difference of the second bytes is in
; A, with its flags. The same for y. Changes A
.macro UP_TO pos, player, distance, no
	.local @yes, @below
	bmi @below
	cmp #(distance) / 256
	bcc @yes
	bne no
	sep #$20
	.a8
	lda player
	cmp pos
	rep #$20
	.a16
	bcs @yes
	bra no
@below:	cmp #.loword(-(distance) / 256)
	bcc no
	bne @yes
	sep #$20
	.a8
	lda pos
	cmp player
	rep #$20
	.a16
	bcc no
@yes:
.endmacro

; In the next step he crouches for his jump. Changes A
.macro CROUCHES
	lda #20
	sta e_state
	stz e_timer
.endmacro

	ROUTINE igor_on_balcony
	FLIES_BEGINS e_balcony_rest_x, e_balcony_rest_y
	ldx e_state
	dex				; X stays the state - 1
	jne @awake
@sleeps:
	PICTURES 20, 0, 1
@looks:	lda e_x + 1			; near enough? The original looks only across, at any height
	sec
	sbc p_x + 1
	WITHIN_2 e_x, p_x, POS($E000), POS($6000), @shaken
@wakes:	lda #10
	sta e_state
	bra @on
@shaken:
	lda e_shaking
	bne @wakes
@on:	lda e_xspeed
	beq @falls
@moves:	MOVE_X
@falls:	FALL_NOTED POS($33), POS($5FF), e_balcony_slopes, @finish

; He sleeps again
@far:	lda #1
	sta e_state
	lda e_frame			; none of the two pictures of standing?
	cmp #2
	jcc @sleeps
	PICTURE 0
	jmp @sleeps

@gone:	jmp @far
@awake:	lda e_x + 1
	sec
	sbc p_x + 1
	tay
	UP_TO e_x, p_x, POS($28000), @gone
	lda e_y + 1
	sec
	sbc p_y + 1
	UP_TO e_y, p_y, POS($1E000), @gone
	cpx #11 - 1
	jne @other
; State 11: he walks until Quote is within 64 pixels or a wall is ahead. Y = e_x - p_x, in half pixels
@walks:	tya
	WITHIN_2 e_x, p_x, POS($8000), POS($8000), @ahead
	CROUCHES
@ahead:	lda e_dir
	cmp #DIR_LEFT
	bne @right
	bit e_touch
	bvc @to_left			; TOUCH_LEFT
	CROUCHES
@to_left:
	GOES_LEFT POS($200)
	bra @steps
@right:	lda e_touch
	and #TOUCH_RIGHT
	beq @to_right
	CROUCHES
@to_right:
	GOES_RIGHT POS($200)
@steps:
	PICTURES 4, 2, 5
@walked:
	jmp @falls

@other:	lda e_state
	cmp #51
	jeq @spits
	cmp #30
	jeq @flies
	jcs @lands
	cmp #20
	beq @crouches
	cmp #10
	beq @sets_out
	inc e_state			; 0
	lda e_y
	clc
	adc #POS($1000)
	sta e_y
	PUT_Y
	bcc :+
	inc e_y + 2
:	jmp @sleeps

; State 10
@sets_out:
	inc e_state
	stz e_timer
	stz e_animtimer
	PICTURE 0
	TURNS_TO_PLAYER DIR_LEFT, DIR_RIGHT
	WALK_BEGINS
	lda e_x + 1
	sec
	sbc p_x + 1
	tay
	jmp @walks

; State 20
@crouches:
	PICTURE_UNLESS 11, @waits
	stz e_xspeed
	WALK_ENDS
@waits:
	inc e_timer
	lda e_timer
	cmp #TIME(10) + 1
	bcc @rest_1
	lda #30
	sta e_state
	lda #.loword(-POS($5FF))
	sta e_yspeed
	AHEAD_AT POS($200)
	SOUND SOUND_HEAVY_JUMP
	WALK_BEGINS
	NOTE_DOWN e_balcony_slopes
	jmp @moves
@rest_1:
	jmp @falls
; State 30: in the air
@flies:	PICTURE_UNLESS 10, @flown
@flown:	bit e_touch
	bpl @fly			; TOUCH_FLOOR
	lda #40
	sta e_state
	stz e_timer
	QUAKE TIME(20)
	SOUND SOUND_QUAKE
@fly:	jmp @moves

; State 40 and 50
@lands:	cmp #50
	beq @opens
	PICTURE_UNLESS 11, @rises	; 40
	stz e_xspeed
	WALK_ENDS
@rises:
	inc e_timer
	lda e_timer
	cmp #TIME(30) + 1
	bcc @stays
	lda #50
	sta e_state
@stays:	jmp @falls

@opens:	inc e_state
	stz e_timer
	TURNS_TO_PLAYER DIR_LEFT, DIR_RIGHT
; State 51
@spits:
	inc e_timer			; his mouth flickers, and he spits
	lda e_timer
	cmp #TIME(30) + 1
	bcc @mouth
	and #3
	dec a
	bne @mouth
	IGOR_SPITS $A00
@mouth:	ldx #8
	lda e_timer
	cmp #TIME(50)
	bcs :+
	and #2
	beq :+
	inx
:	cpx e_frame
	beq :+
	stx e_frame
	PICTURE_CHANGED
:	lda e_timer
	cmp #TIME(82) + 1
	bcc @stay
	lda #10
	sta e_state
	TURNS_TO_PLAYER DIR_LEFT, DIR_RIGHT
@stay:	jmp @falls
@finish:	FLIES_ENDS e_balcony_rest_x, e_balcony_rest_y
