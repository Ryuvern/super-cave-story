; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What the routine of a type uses besides engine.inc: objects.s includes it.
; In a routine: D = the page of its record, DB = 0, A, X, Y 16 bits. The fields are e_x ...; record.inc lists them.

; Variables that several types look at (the crystal's place, Sue's state ...): a file asks for one in its head, "; SHARED name bytes",
; and make_objects.py gives each a place in OBJECT_VARS. They keep their value from room to room and from game to game, as
; the original's do: only power-on sets them to 0, so a file that needs a 0 writes it. In cartridge RAM: lda name takes the long address.
.include "shared_made.inc"
; Far routines of other parts (src/names.inc): called with CALL_FAR from any bank
; What routines read of them
.global p_up		; the player: not 0: he looks up; down, in the air
.global p_down
.global p_frame		; his picture, 0 to 11 as in the original
.global pad_pressed	; the platform: buttons that went down in this step
.global boss_there		; the bosses: 2 * the number of the room's boss, 0 = none
.global back_kind		; the backgrounds: 2 * the kind of the room's (KIND_* of src/backgrounds): 10 and 12: things are blown to the left
.global room_number	; the rooms. In cartridge RAM: lda f:room_number
.global shots_of		; the weapons: the shots that fly of each weapon: lda a:shots_of + 2 * weapon (WEAPON_*, src/weapons/weapons.inc)
.global camera_quake, camera_quake_strong, camera_on_point, flag_set, flag_test, flag_clear, screen_flash, fsound_stop, fmap_in_front

; ---- Sounds, effects and what other parts do

; A sound of this step, the original's number
.macro SOUND number
	lda #number
	jsr sound_new
.endmacro

; A near routine of another part (weapons: effect_new, object_dies, shot_make ...). They want D = 0. A, X, Y and the carry go in and
; come back; N and Z do not. 19 cycles more than the call.
; The weapons leave the window at their own block (shot_make, number_new, blade_or_missile, and object_dies through them:
; src/weapons/weapons.inc), and the routine goes on in its record: so the window is put back, by the gate for a bank of types (gates.s,
; window_back) and here for a routine in the engine's own bank. Without that the next object is read from the shots' memory.
.macro CALL_NEAR routine
	phd
	pea 0
	pld
	jsr routine
	pld
	.ifdef TYPE_BANK
	.if TYPE_BANK = 0
	WINDOW_BACK
	.endif
	.endif
.endmacro
; The window shows the records of the object in D again. Keeps all registers and flags. 43 cycles
.macro WINDOW_BACK
	php
	pha
	lda window_base			; $0000, $2000, $4000 or $6000: the window's first handle
	xba
	lsr a
	lsr a
	lsr a
	lsr a
	lsr a				; carry is clear
	adc #RECORD_BLOCK
	sta BMAP			; its upper byte is a register that only the main CPU can write
	pla
	plp
.endmacro
; A far routine of another part (scripts, camera, colour, sound: flag_set, camera_quake, screen_flash ...). They want D = $3000
.macro CALL_FAR routine
	phd
	pea $3000
	pld
	jsl routine
	pld
.endmacro

; An effect (the original's number, EFFECT_* of weapons.inc) at new_x, new_y; direction: the original's number, 0 when nothing is said
.macro EFFECT number, direction
	lda #number
	.ifblank direction
	ldx #0
	.else
	ldx #direction
	.endif
	CALL_NEAR effect_new
.endmacro

; The room shakes for so many steps, weakly (0x40F310) or strongly (0x40F320). The new number always counts
.macro QUAKE steps
	lda #steps
	CALL_FAR camera_quake
.endmacro
.macro QUAKE_STRONG steps
	lda #steps
	CALL_FAR camera_quake_strong
.endmacro

; Story flag A: set it; or ask it: the carry is set when the flag is
.macro FLAG_SET_A
	CALL_FAR flag_set
.endmacro
.macro FLAG_ASK_A
	.local @clear
	phd
	pea $3000
	pld
	jsl flag_test
	clc
	beq @clear
	sec
@clear:	pld
.endmacro

; This object dies as if a shot had killed it: sound, smoke, what it leaves, its flag (0x471B80). It becomes type 3 or is gone; the
; routine goes on to NEXT_OBJECT.
.macro DIES
	THIS_HANDLE
	CALL_NEAR object_dies
.endmacro
; It dies when the shots meet the objects of this step, where it is then: the original's "alive |= 8". The routine goes on as ever, so what else it
; does in its last step still counts, and the smoke and what it leaves begin to move in the next step as in the original
.macro KILLED
	THIS_HANDLE
	CALL_NEAR object_kill
.endmacro
; It bursts: it dies in this step, and until then its hit box reaches `across` pixels to each side and `upright` up and down: the contact behind all
; objects hurts him with `hurts`, and each shot in there strikes it and is used up. Changes A, X, Y, t_*
.macro BURSTS across, upright, hurts
	lda #hurts
	sta e_damage
	lda #across
	sta t_1
	sta t_3
	lda #upright
	sta t_2
	sta t_4
	THIS_HANDLE
	jsr object_hit_box
	KILLED
.endmacro
; It is gone without a trace. The routine goes on; as the last thing of a routine OBJECT_ENDS is cheaper
.macro GONE
	THIS_HANDLE
	jsr object_delete
.endmacro

; ---- New objects

; new_x, new_y = this object's middle. 32 cycles
.macro NEW_HERE
	lda e_x
	sta new_x
	lda e_x + 2
	sta new_x + 2
	lda e_y
	sta new_y
	lda e_y + 2
	sta new_y + 2
.endmacro
; ... = a place beside it: two numbers, POS(n) of the original's, also below 0. 44 cycles
.macro NEW_BESIDE across, down
	lda e_x
	clc
	adc #.loword(across)
	sta new_x
	lda e_x + 2
	adc #.hiword(across)
	sta new_x + 2
	lda e_y
	clc
	adc #.loword(down)
	sta new_y
	lda e_y + 2
	adc #.hiword(down)
	sta new_y + 2
.endmacro
; No speed, nobody's, the original's direction 0 (left)
.macro NEW_PLAIN
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
.endmacro
; A new object of this type at new_x, new_y with new_xspeed, new_yspeed, new_dir, new_parent. place: the original's "from place", 256
; when nothing is said. Out: X = its handle and the carry clear; X = 0 and the carry set: the list is full, as in the original
.macro MAKE type, place
	lda #type
	.ifblank place
	ldy #LATE_PLACES
	.else
	ldy #place
	.endif
	jsr make_object
.endmacro

; ---- Questions

; -left < pos - player < right, for any two distances up to 16,000 pixels, exactly to 1/512 pixel: goes to `no` otherwise. WITHIN of
; engine.inc is faster (13 cycles) and right for distances that are multiples of 256 (half a pixel); this one takes 26 to 35. Changes A, X
.macro WITHIN_ANY pos, player, left, right, no
	.local @below, @yes
	lda pos				; the way from him to it
	sec
	sbc player
	tax
	lda pos + 2
	sbc player + 2
	bmi @below
	cmp #.hiword(right)		; he is at a smaller place: right is asked
	bcc @yes
	bne no
	cpx #.loword(right)
	bcs no
	bra @yes
@below:	cmp #.hiword(-(left))
	bcc no
	bne @yes
	cpx #.loword(-(left))
	bcc no
	beq no
@yes:
.endmacro

; The carry is set when this object's x is above Quote's (he is on its left), to 1/512 pixel. 16 cycles. Changes A
.macro RIGHT_OF_PLAYER
	lda p_x
	cmp e_x
	lda p_x + 2
	sbc e_x + 2
	asl a
.endmacro

; It looks at Quote as most types do: left when its x is above his, else right. Says so to the drawing when that changes. Changes A
.macro FACE_PLAYER
	.local @left, @set, @same
	lda p_x
	cmp e_x
	lda p_x + 2
	sbc e_x + 2
	bmi @left
	lda e_dir
	beq @same
	lda #DIR_RIGHT
	bra @set
@left:	lda e_dir
	cmp #DIR_LEFT
	beq @same
	lda #DIR_LEFT
@set:	sta e_dir
	PICTURE_CHANGED
@same:
.endmacro

; ---- Numbers

; A speed stays between -most and most
.macro LIMIT speed, most
	.local @below, @done
	lda speed
	bmi @below
	cmp #(most) + 1
	bcc @done
	lda #most
	sta speed
	bra @done
@below:	cmp #.loword(-(most))
	bcs @done
	lda #.loword(-(most))
	sta speed
@done:
.endmacro
; speed += change (also below 0), and it stays between -most and most
.macro PUSH speed, change, most
	.local @below, @done
	lda speed
	clc
	adc #.loword(change)
	bmi @below
	cmp #(most) + 1
	bcc @done
	lda #most
	bra @done
@below:	cmp #.loword(-(most))
	bcs @done
	lda #.loword(-(most))
@done:	sta speed
.endmacro

; The next picture every speed + 1 steps, from `first` to `last` and round again, as NXEngine's ANIMATE(speed, first, last) and the
; original's usual lines: the count goes up, above `speed` it is 0 and the frame goes on, and a frame above `last` becomes `first`.
; Behind unless_tick, as everything that counts. Changes A
.macro ANIMATE speed, first, last
	.local @keep, @range, @done
	lda e_animtimer
	inc a
	cmp #(speed) + 1
	bcc @keep
	stz e_animtimer
	inc e_frame
	PICTURE_CHANGED
	bra @range
@keep:	sta e_animtimer
@range:	lda e_frame
	cmp #(last) + 1
	bcc @done
	lda #first
	sta e_frame
	PICTURE_CHANGED
@done:
.endmacro

; ---- This object

; It flies at the angle A with the speed `speed` (SPEED(n), not negative). Changes A, X, w_1
.macro THROW speed
	pha
	lda #speed
	sta w_1
	lda 1,s
	jsr cosine_times
	sta e_xspeed
	pla
	jsr sine_times
	sta e_yspeed
.endmacro

; Nobody sees it from now on, or it is seen again. Its place in the order of the drawing stays; HOLD has to be said again
.macro HIDE
	THIS_HANDLE
	jsr object_hide
.endmacro
.macro SHOW
	THIS_HANDLE
	jsr object_show
.endmacro
; It shows another sprite of those in its head (SPRITES), by NXEngine's number
.macro SPRITE number
	THIS_HANDLE
	lda #number
	jsr object_sprite
.endmacro

; Bits of e_bits are set or cleared. With BIT_NO_WALLS or BIT_PASS_44 among them the walls are asked anew
.macro BITS_ON bits
	lda #bits
	tsb e_bits
	.if (bits) & (BIT_NO_WALLS | BIT_PASS_44)
	VOID_BOX
	.endif
.endmacro
.macro BITS_OFF bits
	lda #bits
	trb e_bits
	.if (bits) & (BIT_NO_WALLS | BIT_PASS_44)
	VOID_BOX
	.endif
.endmacro
