; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What the scripts ask of the objects: <ANP, <CNP, <DNP, <DNA, <MNP, <NCJ (src/script/script.inc has the names and what goes in).
; Far entries, A16 and X16, with the scripts' D ($3000), which flag_set needs, and DB = 0, which object_shake needs; both come back. They change A, X, Y
; and t_*, and what the routines of list.s that they call change; obj_change runs routines of types and changes everything. The near routines among
; them say what they keep.
; As the original does it: an object counts only while it lives, the first one is the one at the lowest place of the list, and a direction is
; DIR_RIGHT to DIR_DOWN, DIR_FACE (towards Quote) or DIR_KEEP.
.include "engine.inc"
.import flag_set			; far. A = number. Of the scripts
.import object_smokes			; X = object, which is gone already: the sound and the smoke of its death and nothing else. Of the weapons. D = 0, DB = 0. Keeps X
.import object_out, object_out_acts	; list.s, step.s
.import script_direction		; <MNP has a number too many for the registers

DIR_FACE	= 4			; as in src/names.inc
DIR_KEEP	= 5
MAP_BITS	= $7F00			; the bits of an object that come from the room's list or from a script and stay when its type changes

.segment "ENGINE"

; DB = the records' bank; the caller's is on the stack
.macro RECORDS_BANK
	phb
	pea .loword(^RECORDS * $0101)
	plb
	plb
.endmacro
; X = the first object behind X whose `field` is A; it goes to `none` when there is no other. X and Y in turn hold the one that is looked at: 18 cycles
; for each. DB = the records' bank, keeps A, changes Y
.macro LOOK_FOR field, none
	.local @next, @odd, @found
@next:	ldy a:REC + r_next,x
	beq none
	cmp a:REC + field,y
	beq @odd
	ldx a:REC + r_next,y
	beq none
	cmp a:REC + field,x
	bne @next
	bra @found
@odd:	tyx
@found:
.endmacro

; first_of_event: A = event. Out: X = the first living object with it, C = 0; none: X = 0, C = 1. Keeps A. Changes Y. next_of_event: the next one
; behind X
first_of_event:
	ldx #0
next_of_event:
	RECORDS_BANK
@look:	LOOK_FOR r_event, @none
	ldy a:REC + r_type,x
	bmi @look			; gone in this step, but still in the list
	plb
	clc
	rts
@none:	ldx #0
	plb
	sec
	rts

.import script_dirparam			; the direction as the script has it
; turn: object X looks in direction A. The original: towards Quote is right when the object's x is below his, else left. Keeps X, Y. Changes A
turn:
	cmp #DIR_KEEP
	beq @done
	cmp #DIR_FACE
	bne @set
	lda f:RECORDS + r_x + 2,x
	cmp f:p_x + 2
	bne :+
	lda f:RECORDS + r_x,x
	cmp f:p_x
:	lda #DIR_LEFT
	bcs @set
	lda #DIR_RIGHT
@set:	pha
	lda f:script_dirparam
	cmp #6				; from here on it is a number and no direction (SETTING in src/script/world.s): the object gets it as it is
	bcc :+
	sta 1,s
:	pla
	sta f:RECORDS + r_dir,x
	lda #0
	sta f:RECORDS + r_pic,x		; the drawing works its picture out anew
@done:	rts

; A = number of a tile: its place goes into this field of object X. Changes A
.macro TILE_INTO field
	pha
	and #7
	xba
	asl a
	asl a
	asl a
	asl a
	asl a
	sta f:RECORDS + field,x
	pla
	lsr a
	lsr a
	lsr a
	sta f:RECORDS + field + 2,x
.endmacro

; obj_state, <ANP: A = event, X = state, Y = direction. The first living object with it
obj_state:
	phy
	phx
	jsr first_of_event
	pla
	ply
	bcs @none
	sta f:RECORDS + r_state,x
	tya
	jsr turn
	jsr object_wake			; whoever is told something does not rest
@none:	rtl

; obj_move, <MNP: A = event, X = column, Y = row; script_direction. The first living object with it
obj_move:
	phy
	phx
	jsr first_of_event
	pla
	ply
	bcs @none
	TILE_INTO r_x
	tya
	TILE_INTO r_y
	lda #0
	sta f:RECORDS + r_box_w,x	; its walls have to be tested anew
	lda f:script_direction
	jsr turn
	jsr object_wake
@none:	rtl

; obj_type_lives, <NCJ: A = type. Out: carry set = a living object of this type is there
obj_type_lives:
	RECORDS_BANK
	ldx #0
	LOOK_FOR r_type, @none		; one that is gone has bit 15 set
	plb
	sec
	rtl
@none:	plb
	clc
	rtl

; obj_delete, <DNP: A = event. All living objects with it are gone, and their flags are set
obj_delete:
	jsr first_of_event
@one:
	bcs @done
	pha				; the event
	lda f:RECORDS + r_flag,x
	pha
	jsr object_delete
	pla
	phx
	jsl flag_set
	plx
	pla
	jsr next_of_event
	bra @one
@done:	rtl

; obj_delete_type, <DNA: A = type. All living objects of it are gone with the sound and the smoke of their death, and their flags are set
obj_delete_type:
	.ifdef POOLS
	pea $FFFF			; 3,s: the flag that was set last. A room's enemies often share one, and 35 of them go in one step
	.endif
	pha				; the type: 1,s
	.ifdef POOLS
	RECORDS_BANK			; for all of them: from here on 2,s and 4,s
	.ifdef PLACES_STAY
	.error "PLACES_STAY reads the type from 1,s"
	.endif
	.endif
	.ifdef PLACES_STAY		; the comparison build makes each cloud of the original, and 255 records have to do for its 512 places: here those of the
	jsr sweep_now			; dead are free at once and not behind the step. Without that, 33 of them keep 17 clouds from being made after the Ironhead
	.endif
	ldx #0
@next:
	.ifdef POOLS
	lda 2,s
	LOOK_FOR r_type, @done
	.else
	lda 1,s
	RECORDS_BANK
	LOOK_FOR r_type, @done
	plb
	.endif
	.ifdef PLACES_STAY
@found:	lda f:RECORDS + r_next,x
	pha
	.endif
	jsr object_delete		; first, as in the original: a cloud may take its place in the list
	.ifdef PLACES_STAY
	jsr sweep_now
	.endif
	lda f:RECORDS + r_flag,x
	.ifdef POOLS
	cmp 4,s
	beq :+
	sta 4,s
	.endif
	phx
	jsl flag_set
	plx
:	phb
	phd
	pea 0
	plb
	plb
	lda #0
	tcd
	jsr object_smokes
	pld
	plb
	.ifdef PLACES_STAY
	plx				; the one that stood behind it
	beq @end
	lda f:RECORDS + r_type,x
	cmp 1,s
	beq @found
	.endif
	jmp @next
@done:	plb
@end:	pla
	.ifdef POOLS
	pla
	.endif
	rtl
	.ifdef PLACES_STAY
; sweep_now: what is gone leaves the list: only outside of the walks, and nobody else may be on his way through it. Its record can be read until the
; next object is made. Keeps X
sweep_now:
	phx
	phb
	phd
	pea 0
	plb
	plb
	lda #0
	tcd
	jsr list_sweep
	pld
	plb
	plx
	rts
	.endif

; obj_change, <CNP: A = event, X = type, Y = direction. All living objects with it become objects of that type where they are: everything as
; a new one has it, but the bits of the room's list, flag, event, the walls it touched, the marks and the parent stay, and what its last hits have left:
; the steps to shake and the damage that is still to rise (the original's 0x46FAB0 touches neither). Each one's routine runs once, at once.
; All the while it is out of the walks' ways, and it comes into them once, at the end: looking for its neighbours past all that rest between them
; costs up to 800 cycles.
obj_change:
	phy				; the direction: 5,s
	phx				; the type: 3,s
	jsr first_of_event
@one:
	bcc :+
	pla
	pla
	rtl
:	pha				; the event: 1,s
	jsr object_out			; an object that rests is out already
	lda f:RECORDS + r_pic,x
	eor #UNBORN_ROW
	beq @picture_kept		; not seen yet: it is a link there
	lda f:RECORDS + r_tile,x	; where its own picture lies: it is still seen when there is no room for the new one in this frame (`wait` in src/sprites/slots.s).
	bpl @picture_kept		; Without it he is away for one picture. A sprite that is there whole is found anew
	lda #0
@picture_kept:
	pha
	lda f:RECORDS + r_parent,x
	pha
	lda f:RECORDS + r_ymark + 2,x
	pha
	lda f:RECORDS + r_ymark,x
	pha
	lda f:RECORDS + r_xmark + 2,x
	pha
	lda f:RECORDS + r_xmark,x
	pha
	lda f:RECORDS + r_event,x
	pha
	lda f:RECORDS + r_flag,x
	pha
	lda f:RECORDS + r_dir,x
	pha
	lda f:RECORDS + r_bits,x
	and #MAP_BITS
	pha
	lda f:RECORDS + r_touch,x
	pha
	lda f:RECORDS + r_damage_shown,x
	pha
	lda f:RECORDS + r_shaking,x
	pha
	lda 29,s			; 13 words above: the type
	jsr object_become
	pla
	beq :+
	jsr object_shake		; object_become has taken it out of the list of those that shake: it comes in once
:	pla
	sta f:RECORDS + r_damage_shown,x
	pla
	sta f:RECORDS + r_touch,x
	pla
	ora f:RECORDS + r_bits,x
	sta f:RECORDS + r_bits,x
	pla
	sta f:RECORDS + r_dir,x
	pla
	sta f:RECORDS + r_flag,x
	pla
	sta f:RECORDS + r_event,x
	pla
	sta f:RECORDS + r_xmark,x
	pla
	sta f:RECORDS + r_xmark + 2,x
	pla
	sta f:RECORDS + r_ymark,x
	pla
	sta f:RECORDS + r_ymark + 2,x
	pla
	sta f:RECORDS + r_parent,x
	pla
	sta f:RECORDS + r_tile,x
	lda 5,s
	jsr turn
	lda f:RECORDS + r_next,x	; the one behind it, before its routine can end it
	pha
	jsr object_out_acts
	plx
	lda f:RECORDS + r_prev,x	; next_of_event begins behind the one it gets
	tax
	pla
	jsr next_of_event
	jmp @one
