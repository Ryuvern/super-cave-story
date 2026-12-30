; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 117
; NAME curly_figure
; BANK 1
; Curly as a figure in scenes (type 117): she stands, walks, is thrown back or looks away as the script says. The original's 0x43E1E0. Where: the
; Sand Zone and her house, the Boulder Chamber, the Dark Place, the Core, Sacred Ground B1, the Seal Chamber.
; States: 0 new, 1 stands, 4 walks, 6 looks sad (5 with a puff of smoke), 11 walks to Quote, 20 turns her back, 21 looks up, 31 is thrown back, 32
; lies, 71 walks backwards; 3, 10, 30 and 70 begin the one behind them. Every other one only moves by the speed that she has.
; Only 1, 4, 31 and 32 have gravity. Walking shows the pictures 1, 2, 3 and 0 (the original's 1 to 4).
.include "shared_far.inc"
.include "shared_people.inc"
FIGURE_FALL	= ACCEL($40)
FIGURE_FASTEST	= SPEED($5FF)
FIGURE_WALK	= SPEED($200)
FIGURE_BACK	= SPEED($100)
FIGURE_THROWN	= LAUNCH_400_40
FIGURE_STEP	= TIME(4)
FIGURE_SLOW	= TIME(8)
FIGURE_NEAR	= POS($2800)

; FIGURE_WALKS: her walk: another picture every `time` + 1 steps. Changes A
.macro FIGURE_WALKS time
	.local @same, @known, @four
	unless_tick @known
	lda e_animtimer
	inc a
	cmp #(time) + 1
	bcc @same
	lda e_frame
	inc a
	cmp #4
	beq @four
	bcc :+
	lda #1
	bra :+
@four:	lda #0
:	sta e_frame
	PICTURE_CHANGED
	lda #0
@same:	sta e_animtimer
@known:
.endmacro
; FIGURE_SETS_OUT: the first step of a walk: the next state, the first picture
; Changes: A.
.macro FIGURE_SETS_OUT
	inc e_state
	lda #1
	sta e_frame
	stz e_animtimer
	PICTURE_CHANGED
.endmacro

	ROUTINE curly_figure
	lda e_state
	dec a
	jne @other
@stands:
	lda e_xspeed
	bne @stops
	IF_RESTS @falls
	NEXT_OBJECT
@stops:	stz e_xspeed
	HOLD_BY_SPEED
@falls:	FALLS_ON FIGURE_FALL, FIGURE_FASTEST

; Here A = the state less 1
@other:	jmi @first
	cmp #33 - 1
	bcs @above_32
	asl a
	tax
	jmp (.loword(@states),x)
@above_32:
	cmp #71 - 1
	jeq @backs_off
	cmp #70 - 1
	jeq @turns_away
	jmp @glides

@sets_out:
	FIGURE_SETS_OUT
	HOLD_FALLING HOLD_ACROSS
@walks:	FIGURE_WALKS FIGURE_STEP
	AHEAD FIGURE_WALK
	sta e_xspeed
	jmp @falls

; State 10: which side is he on?
@sees_him:
	FIGURE_SETS_OUT
	FALLS_NO_MORE
	HOLD HOLD_ACROSS
	lda #DIR_RIGHT
	sta e_dir
	lda p_x
	cmp e_x
	lda p_x + 2
	sbc e_x + 2
	bpl @comes
	lda #DIR_LEFT
	sta e_dir
@comes:	FIGURE_WALKS FIGURE_STEP
	WALKS_AHEAD FIGURE_WALK
	WITHIN e_x, p_x, FIGURE_NEAR, @on_way
	stz e_state
@on_way:
	jmp @glides

; State 70: she goes back, still looking at what she leaves
@turns_away:
	stz e_timer
	FIGURE_SETS_OUT
	FALLS_NO_MORE
	HOLD HOLD_ACROSS
@backs_off:
	lda e_dir
	cmp #DIR_LEFT
	beq :+
	lda #.loword(-FIGURE_BACK)
	bra @goes_back
:	lda #FIGURE_BACK
@goes_back:
	MOVE_BY_A e_x
	FIGURE_WALKS FIGURE_SLOW
	jmp @glides

; State 30: a blow throws her back, to where she does not look
@is_hit:
	inc e_state
	stz e_timer
	lda #.loword(-FIGURE_THROWN)
	sta e_yspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
@flies:	SHOWS_PICTURE 14
	AHEAD FIGURE_WALK
	eor #$FFFF
	inc a
	sta e_xspeed
	CAME_DOWN @lands
	jmp @falls
@lands:	inc e_state
	jmp @falls
@lies:	SHOWS_PICTURE 15
	jmp @stands

; State 5
@bang:	inc e_state
	NEW_HERE
	ldx #8
	txa
	CALL_NEAR smoke_right
@sad:	SHOWS_PICTURE 16
	bra @floats
@back:	SHOWS_PICTURE 12
	bra @no_walk
@looks_up:
	SHOWS_PICTURE 4
@no_walk:
	lda e_xspeed
	beq @floats
	stz e_xspeed
@floats:
	FALLS_NO_MORE			; the script may send her here from the floor
	lda e_xspeed			; or out of a walk
	bne @glides
	ldx e_behind
	lda f:RECORDS + r_draw,x
	and #HOLD_ACROSS
	beq @glides
	HOLD_BY_SPEED
@glides:				; she has no weight, and most of the time no speed
	lda e_xspeed
	beq :+
	MOVE_BY_A e_x
:	lda e_yspeed
	beq @end
	cmp #FIGURE_FASTEST + 1
	bmi :+
	lda #FIGURE_FASTEST
	sta e_yspeed
:	MOVE_BY_A e_y
@end:	NEXT_OBJECT

@first:	inc e_state
	stz e_frame
	stz e_animtimer
	PICTURE_CHANGED
	HOLD_FALLING
	jmp @stands
@states:	; from state 1 to 32; those without a line of their own only move by the speed they have
	.word .loword(@stands), .loword(@glides), .loword(@sets_out), .loword(@walks), .loword(@bang), .loword(@sad), .loword(@glides), .loword(@glides)
	.word .loword(@glides), .loword(@sees_him), .loword(@comes), .loword(@glides), .loword(@glides), .loword(@glides), .loword(@glides), .loword(@glides)
	.word .loword(@glides), .loword(@glides), .loword(@glides), .loword(@back), .loword(@looks_up), .loword(@glides), .loword(@glides), .loword(@glides)
	.word .loword(@glides), .loword(@glides), .loword(@glides), .loword(@glides), .loword(@glides), .loword(@is_hit), .loword(@flies), .loword(@lies)
