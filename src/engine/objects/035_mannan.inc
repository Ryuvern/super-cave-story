; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 35
; NAME mannan
; BANK 1
; Mannan (type 35), a gravestone that never moves: each hit lets it throw a shot (103), and after more than ten points of damage it breaks.
; The original's 0x42CCB0. It stands in Grasstown.
; Sound: 71 breaking. e_timer = steps in this state. States: 0 and 1 it waits, 2 it has thrown, 3 broken and blinking, 4 nothing more.
.include "shared_long.inc"
MANNAN_BREAKS	= 90			; below this life; it begins with 100
MANNAN_FRONT	= POS($1000)
MANNAN_DOWN	= POS($1000)
MANNAN_THROWS	= TIME(20)
MANNAN_WORTH	= 2			; always experience, never a heart or missiles

	ROUTINE mannan
	lda e_state
	cmp #2
	bcs @busy
	lda e_hp
	cmp #MANNAN_BREAKS
	jmi @breaks
	lda e_shaking
	jne @throws
	NEXT_OBJECT

; Z = state 2: it has thrown and rests for 20 steps, but breaks at once when it has lost enough
@busy:	bne @broken
	lda e_hp
	cmp #MANNAN_BREAKS
	jmi @breaks
	unless_tick @end
	lda e_timer
	inc a
	sta e_timer
	cmp #MANNAN_THROWS + 1
	bcc @end
	stz e_timer
	lda #1
	sta e_state
	stz e_frame
	PICTURE_CHANGED
@end:	NEXT_OBJECT

@broken:
	cmp #4				; it blinks twice, then nothing more happens
	bcs @end
@blinks:
	unless_tick @end
	lda e_timer
	inc a
	sta e_timer
	ldx #3
	cmp #TIME(50)
	beq @shows
	cmp #TIME(60)
	beq @shows
	dex
	cmp #TIME(53)
	beq @shows
	cmp #TIME(63)
	beq @shows
	cmp #TIME(100) + 1
	bcc @end
	lda #4
	sta e_state
	bra @end
@shows:	stx e_frame
	PICTURE_CHANGED
	bra @end

; A shot flies out of its front, the side that it looks to
@throws:
	lda e_dir
	beq @to_its_right
	NEW_BESIDE -MANNAN_FRONT, MANNAN_DOWN
	bra @place_ready
@to_its_right:
	NEW_BESIDE MANNAN_FRONT, MANNAN_DOWN
@place_ready:
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda e_dir
	sta new_dir
	MAKE TYPE_MANNAN_SHOT
	lda #1
	sta e_frame
	PICTURE_CHANGED
	inc a
	sta e_state
	stz e_timer
	NEXT_OBJECT

; Sound, smoke, experience. From now on nobody can hurt it, and it hurts nobody
@breaks:
	SOUND SOUND_CRASH
	NEW_HERE
	ldx #8
	lda #12
	CALL_NEAR smoke_right
	NEW_HERE
	lda #MANNAN_WORTH
	jsr exp_drop
	lda #3
	sta e_state
	stz e_timer
	stz e_damage
	lda #2
	sta e_frame
	PICTURE_CHANGED
	BITS_OFF BIT_SHOOTABLE
	jmp @blinks
