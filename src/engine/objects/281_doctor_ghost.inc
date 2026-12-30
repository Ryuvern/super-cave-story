; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 281
; NAME doctor_ghost
; BANK 5
; The Doctor without a body (type 281), made by the script of the Black Space (room 68): a swarm of red energy (270) around an object that nobody sees; the
; script carries it to Misery. The original's 0x45E360. States: 0 new, 1 waits; 10 and 11: a spark in each of 151 steps, from 128 pixels below it;
; 20 and 21: 251 steps later all of them go at once; 12 and 22 nothing more. e_timer = steps in 11 and 21.
GHOST_SPARKS	= TIME(150)
GHOST_STAYS	= TIME(250)

	ROUTINE doctor_ghost
	lda e_state
	dec a
	beq @end			; 1: most of the time it waits for a script
	bmi @first
	cmp #11 - 1
	beq @sparks
	cmp #21 - 1
	beq @stays
	cmp #10 - 1
	beq @begins
	cmp #20 - 1
	bne @end
	stz e_timer
	lda #21
	sta e_state
@stays:	unless_tick @end
	inc e_timer
	lda e_timer
	cmp #GHOST_STAYS + 1
	bcc @end
	lda #22
	sta e_state
	lda #270
	jsr type_delete
@end:	NEXT_OBJECT
@first:	inc e_state
	NEXT_OBJECT
@begins:
	inc e_state
	stz e_timer
@sparks:
	unless_tick @end
	inc e_timer
	NEW_BESIDE 0, POS($10000)
	stz new_xspeed
	stz new_yspeed
	stz new_dir			; DIR_RIGHT: it swarms around this
	THIS_HANDLE
	stx new_parent
	MAKE TYPE_RED_ENERGY
	lda e_timer
	cmp #GHOST_SPARKS + 1
	bcc :+
	inc e_state
:	NEXT_OBJECT
