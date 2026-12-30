; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 17
; NAME recharge
; BANK 2
; Refill (type 17): it fills life and weapons. Its light burns (state 2), flickers (3) or is out (4), each for a random time. The original's 0x42A0B0.
; States: 0 new, 1 it chooses. e_timer = steps until the next choice. When a script has put it there after a fight (right), it jumps up in smoke first.
OWN_FIELDS
OWN "recharge_seen", 2			; e_own: 0 until it has its first picture, in its second step

RECHARGE_FALL	= ACCEL($40)
RECHARGE_FASTEST = SPEED($5FF)

	ROUTINE recharge
	lda e_state
	cmp #3
	beq @flickers
	bcs @out
	cmp #2
	beq @burns
	jmp @chooses
@burns:	lda e_frame			; it burns
	bne @lights
@counts:
	unless_tick @stands
	dec e_timer
	beq @next
@stands:
	IF_RESTS @moves
	NEXT_OBJECT
@lights:
	stz e_frame
	PICTURE_CHANGED
	bra @counts
; 4, and any state above it: its light is out
@out:	lda e_frame
	cmp #1
	beq @counts
	lda #1
	sta e_frame
	PICTURE_CHANGED
	bra @counts
; 3: another picture in each step
@flickers:
	unless_tick @stands
	lda e_animtimer
	inc a
	sta e_animtimer
	and #1
	eor #1
	sta e_frame
	PICTURE_CHANGED
	dec e_timer
	bne @stands
@next:	lda #1
	sta e_state
	bra @stands

	; It lands or falls, and it is seen from its second step on
@moves:	lda e_own
	bne @was_seen
	inc e_own
	SHOW
@was_seen:
	bit e_touch
	bmi @lands
	HOLD HOLD_DOWN
	bra @falls
@lands:	HOLD 0
@falls:	FALL RECHARGE_FALL, RECHARGE_FASTEST
	NEXT_OBJECT

; A = e_state: 0 it is new, 1 it chooses
@chooses:
	tax
	beq @first
	jsr @choose
	jmp @stands
@first:	HIDE
	lda e_dir
	bne @still			; DIR_RIGHT is 0
	lda #.loword(-LAUNCH_200_40)
	sta e_yspeed
	NEW_HERE
	lda #12
	tay
	ldx #4
	jsr smoke_thrown
@still:	jsr @choose
	jmp @falls

; @choose: what comes next, and for how long; the last picture stays for this step. 10 of 31 times it burns, 15 it flickers, 6 its light is out.
; Changes: A, X, Y, e_state, e_timer, e_animtimer
@choose:
	lda #31
	jsr random_below
	ldx #2
	cmp #10
	bcc :+
	inx
	cmp #25
	bcc :+
	inx
:	stx e_state
	lda #64 - 16 + 1		; random(16, 64) steps
	jsr random_below
	clc
	adc #TIME(16)
	sta e_timer
	stz e_animtimer
	rts
