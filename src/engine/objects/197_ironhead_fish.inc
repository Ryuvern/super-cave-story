; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 197
; NAME ironhead_fish
; BANK 5
; BETWEEN x=fish_rest_x y=fish_rest_y
; The fish that come before the Ironhead (type 197, room 31): harmless on their way in, with spikes on their way back to the left, where they die at
; the end of the room. The original's 0x44E020. States: 0 its first step, 10 on its way in, 20 with spikes. A dozen or two live at once.
; It has one row of pictures: e_dir is DIR_RIGHT from its first step on, and nothing asks for it here.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_moves.inc"
.include "shared_swim.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "fish_rest_x", 2
OWN "fish_rest_y", 2
FISH_UP_DOWN	= POS($200)
FISH_COMES	= POS($800)
FISH_LEFT_END	= POS($6000)
FISH_PICTURE	= TIME(2)
FISH_HURTS	= 3
FISH_PULL	= POS($C)

; It shows the picture A, to the right. Changes A
.macro FISH_SHOWS
	sta e_frame
	asl a
	asl a
	adc e_pics			; the carry is clear: e_frame is small
	sta e_pic
.endmacro
; Its way for this step: pulled to the left all the time. Goes to `bounces`, with A = e_touch, when a floor or a ceiling touches it. Changes A
.macro FISH_SWIMS bounces
	lda e_touch
	bit #TOUCH_FLOOR | TOUCH_UP
	bne bounces
	lda e_xspeed
	sec
	sbc #FISH_PULL
	sta e_xspeed
	MOVE_BY_SIGN e_x
	MOVE_Y
.endmacro

; Before the routine, so that its short branches reach them
fish_bounces:				; the original looks at the ceiling first
	ldx #FISH_UP_DOWN
	bit #TOUCH_FLOOR
	beq :+
	ldx #.loword(-FISH_UP_DOWN)
:	stx e_yspeed
	MOVE_Y
	lda e_xspeed
	sec
	sbc #FISH_PULL
	sta e_xspeed
	MOVE_BY_A e_x
	jmp fish_shown

	ROUTINE ironhead_fish
	FLIES_BEGINS e_fish_rest_x, e_fish_rest_y, SPEEDS
	lda e_state
	cmp #20
	bne @not_yet
	lda e_frame			; another picture in each step: 2 and 3
	inc a
	cmp #4
	bcc :+
	lda #2
:	FISH_SHOWS
	lda e_x + 1
	cmp #FISH_LEFT_END / 256
	bmi @ends
@swims:	FISH_SWIMS @bounces
	jmp fish_shown
@bounces:
	jmp fish_bounces
@not_yet:
	jmp @other
@ends:	lda e_sounds			; it dies like any other, but without its sound
	and #$00FF
	sta e_sounds
; Behind DIES the routine may go on: its bits let it become a type 3, and the record stays its own
	DIES
	jmp @swims
@other:	cmp #10
	beq @comes
	cmp #0
	beq @first
	jmp @swims			; no state of its own
@first:
	lda #10				; its first step
	sta e_state
	stz e_animtimer
	stz e_dir			; DIR_RIGHT
	stz e_pic
	lda #.loword(-512)
	tax
	ldy #512
	jsr random_between
	sta e_yspeed
	lda #FISH_COMES
	sta e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
@comes:	lda e_animtimer
	inc a
	cmp #FISH_PICTURE + 1
	bcc @same
	lda e_frame
	inc a
	cmp #2
	bcc @picture
	lda #0
@picture:
	FISH_SHOWS
	lda #0
@same:	sta e_animtimer
	lda e_xspeed
	bmi @back
	jmp @swims
@back:	lda #FISH_HURTS
	sta e_damage
	lda #20
	sta e_state
	jmp @swims
fish_shown:	FLIES_ENDS e_fish_rest_x, e_fish_rest_y, FREE, , SPEEDS
