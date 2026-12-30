; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 256
; NAME doctor_crowned
; BANK 5
; The Doctor before the fight (type 256, room 65). A script lets him laugh (state 10 with his back to us, 50 at us), turn round (20) and call the
; red crystals (40); then the boss (263) takes his place. e_timer2 = how often he laughed. The original's 0x458010.
; States: 0 his first step, 1 his back to us, 11 and 51 he laughs, 21 has turned round, 41 his arm is up.
CROWNED_LAUGHS	= TIME(5)
CROWNED_TIMES	= 5

; He shows this picture from now on
.macro CROWNED_PICTURE number
	.local @same
	lda e_frame
	cmp #number
	beq @same
	lda #number
	sta e_frame
	PICTURE_CHANGED
@same:
.endmacro
; Two pictures from `first` on, six steps each, six times; then the state `behind`
.macro CROWNED_LAUGH first, behind
	.local @end
	unless_tick @end
	inc e_animtimer
	lda e_animtimer
	cmp #CROWNED_LAUGHS + 1
	bcc @end
	stz e_animtimer
	PICTURE_CHANGED
	inc e_frame
	lda e_frame
	cmp #first + 2
	bcc @end
	lda #first
	sta e_frame
	inc e_timer2
	lda e_timer2
	cmp #CROWNED_TIMES + 1
	bcc @end
	lda #behind
	sta e_state
@end:	NEXT_OBJECT
.endmacro

	ROUTINE doctor_crowned
; Each of 10, 20, 40 and 50 begins the state behind it
	lda e_state
	cmp #1
	beq @back
	bcc @first
	cmp #21
	bne :+
	jmp @turned
:	cmp #41
	bne :+
	jmp @arm
:	cmp #11
	bne :+
	jmp @laughs
:	cmp #51
	bne :+
	jmp @laughs_at
:	cmp #10
	bne :+
	jmp @laugh
:	cmp #20
	bne :+
	jmp @turn
:	cmp #40
	bne :+
	jmp @crystals
:	cmp #50
	bne :+
	jmp @laugh_at
:	NEXT_OBJECT

@first:	inc e_state
	lda #0				; no place yet: the crystals (257) hang still until the boss says one
	sta crystal_x
	sta crystal_x + 2
	lda e_y
	sec
	sbc #POS($1000)
	sta e_y
	bcs @back
	dec e_y + 2
@back:	CROWNED_PICTURE 0
	NEXT_OBJECT

@laugh:	inc e_state
	stz e_animtimer
	stz e_timer2
	CROWNED_PICTURE 0
@laughs:
	CROWNED_LAUGH 0, 1

@turn:	inc e_state
@turned:
	CROWNED_PICTURE 2
	NEXT_OBJECT

@laugh_at:
	inc e_state
	stz e_animtimer
	stz e_timer2
	CROWNED_PICTURE 4
@laughs_at:
	CROWNED_LAUGH 4, 41

@crystals:				; one for each way they fly. The second one gets an early place, so it flies behind him
	inc e_state
	NEW_BESIDE -POS($1C00), -POS($2000)
	NEW_PLAIN
	MAKE TYPE_RED_CRYSTAL
	stz new_dir			; DIR_RIGHT
	MAKE TYPE_RED_CRYSTAL, 170
@arm:	CROWNED_PICTURE 4
	NEXT_OBJECT
