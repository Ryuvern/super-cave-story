; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 89
; NAME igor_beaten
; BANK 1
; SPRITES 261 264
; Igor is beaten (type 89), in the Egg Corridor: he trembles in smoke (1), flickers between his large and his small form (2), shrinks (3) and stays
; small (4). The original's 0x439580.
; Pictures: 12 of sprite 261 is the large form, 0 to 2 of sprite 264 the small one. beaten_sprite: the one that state 2 has set.
; The original moves the cut of the large picture by a pixel where he trembles; here the drawing moves it, as with who is hit (HIT_RIGHT).
.include "shared_igor.inc"
OWN_FIELDS
OWN "beaten_slopes", 2
OWN "beaten_sprite", 2
IGOR_LARGE	= 261
IGOR_SMALL	= 264

; So many clouds of smoke, from all over him. Changes A, X, Y and what smoke_thrown changes
.macro IGOR_SMOKES clouds
	NEW_HERE
	lda #12
	ldx #clouds
	ldy #12
	jsr smoke_thrown
.endmacro
; Every so many steps one cloud; goes to `done` in the others. Changes the same
.macro IGOR_SMOKES_EVERY steps, done
	lda e_timer
	ldx #TIME(steps)
	jsr divide
	tya
	bne done
	IGOR_SMOKES 1
.endmacro

	ROUTINE igor_beaten
	lda e_state
	cmp #2
	jeq @flickers
	jcs @small
	dec a
	beq @trembles

	inc e_state			; 0
	HOLD 0				; what the fighting one has left
	PICTURE 12
	TURNS_TO_PLAYER DIR_LEFT, DIR_RIGHT
	SOUND SOUND_BIG_CRASH
	IGOR_SMOKES 8
@trembles:
	unless_tick @falls
	inc e_timer
	lda e_timer
	cmp #TIME(100) + 1
	bcc :+
	stz e_timer
	inc e_state
:	lda e_timer
	lsr a
	bcs @smokes			; it changes every two steps
	and #1
	asl a
	asl a
	sta o_1
	ldx e_behind
	lda f:RECORDS + r_draw,x
	and #.loword(~HIT)
	ora #CHAIN_CLOSER
	ora o_1				; HIT_RIGHT, or nothing
	sta f:RECORDS + r_draw,x
@smokes:
	IGOR_SMOKES_EVERY 5, @falls
@falls:	FALL_NOTED ACCEL($40), SPEED($5FF), e_beaten_slopes

@flickers:
	unless_tick @still
	inc e_timer
	lda e_timer
	cmp #TIME(100)
	bcs @shows_small		; from here on he stays small
	and #2
	beq @shows_small
	lda #IGOR_LARGE
	cmp e_beaten_sprite
	beq @shown
	ldx #12
	bra @changes
@shows_small:
	lda #IGOR_SMALL
	cmp e_beaten_sprite
	beq @shown
	ldx #0
@changes:
	sta e_beaten_sprite
	stx e_frame
	tay
	THIS_HANDLE
	tya
	jsr object_sprite
	PICTURE_CHANGED
@shown:	lda e_timer
	cmp #TIME(150) + 1
	bcc :+
	stz e_timer
	inc e_state
:	IGOR_SMOKES_EVERY 9, @still
@still:	jmp @falls

@small:	cmp #4
	beq @still
	unless_tick @still
	inc e_animtimer
	lda e_animtimer
	cmp #TIME(50) + 1
	bcc @still
	stz e_animtimer
	inc e_frame
	PICTURE_CHANGED
	lda e_frame
	cmp #2
	bne @still
	inc e_state
	bra @still
