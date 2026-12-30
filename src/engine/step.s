; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; One step of the game in the original's order, and the first walk: every object acts and moves.
; The second walk, contact and walls, is in pass.s, after.s and contact.s.
;
; For all routines here: SA-1, A and X 16 bits, DB = 0. A, X, Y and the flags are lost unless a head says "keeps". While the objects act, D is the
; page of the one that acts; everywhere else it is 0 or, behind ENTER_LISTS, the page of the engine's variables.
.include "engine.inc"
.include "shared_made.inc"		; what several types look at
.import step_scripts, step_player, stars_step, step_boss, step_player_walls, boss_after, step_shots, step_effects
sight_near	= $4197CE		; so many were near enough in the last step to be shown between two of their steps. Its place is behind what src/sprites/turns.s keeps (src/join/agree.s checks that)
	.ifdef FRAME_BUSY
.segment "BWREST2" : far
.export sight_near : far
sight_begin:	.res 2			; SIGHT_ROOM, or less than 0 in a crowd: sight_count at the beginning of each step of this group
	.endif
.segment "ENGINE"

; engine_step: A16, X16, DB = 0. Leaves D = 0. The step_* routines belong to other parts; each ends with rts and leaves D = 0.
; The original's order: player, objects, boss, the player's walls, contact, the objects' walls, shots, effects and camera; scripts
; run at the head of the next step. Contact and walls of an object come in one walk: contact changes only the player, the walls
; only the object, so nobody can tell the difference.
engine_step:
	stz event_end
	.ifdef POOLS
	stz ends_made			; for the scripts' <DNA
	.endif
	.if STEPS <> 50
	stz a:found_type		; who becomes something else by a script (<CNP) acts at once, before all that is set below: where these two lie, the last step has
	.ifdef FRAME_BUSY		; noted its shots (near_shots)
	lda f:sight_begin
	.else
	lda #SIGHT_ROOM
	.endif
	sta a:sight_count
	.endif
	jsr step_scripts
	jsr step_player
	jsr stars_step			; the stars of the Whimsical Star, 0x421040
	.ifdef RESTING
	jsr rest_wake			; who rested and has to run in this step (rest.s)
	; Objects that make one picture together would come out of step, because each rests and wakes for itself: twelve pieces of a wall of light
	; (13), fans side by side (96 to 99). In the original all of a kind show the same picture in every step. So here they take it from TURNS
	.if STEPS <> 50
	lda step50
	beq @turned
	.endif
	lda f:TURNS
	clc
	adc #$0101
	and #$0303
	tax
	and #3
	cmp #3
	txa
	bcc :+
	and #$0300			; three pictures of a fan, four of the wall
:	sta f:TURNS
@turned:
	.endif
	.if STEPS <> 50
	.ifdef FRAME_BUSY
	lda steps_left			; in a crowd: nobody. All do the original's steps as they are then, for some 250 cycles less each. It is decided when nothing is
	cmp #4				; left of anybody's last step, so nobody jumps. By how many they are, and not by the time that a frame took: where somebody is
	bne @decided			; between two steps is also where he is hit, and that must not be another place because a pause or another machine takes other times
	lda f:shots_living		; a shot costs what four of those do: it asks the walls and everybody whom it can hit, and leaves smoke
	asl a
	asl a
	adc f:sight_near
	cmp #SIGHT_MOST + 1
	lda #SIGHT_ROOM
	bcc :+
	lda #.loword(-SIGHT_ROOM)
:	sta f:sight_begin
@decided:
	lda f:sight_begin
	.else
	lda #SIGHT_ROOM
	.endif
	sta a:sight_count
	lda a:cam_x			; who is so near the picture that he is shown between two of his steps
	asl a
	clc
	adc #2 * 256 + SIGHT
	sta sight_from
	stz a:found_type
	.endif
	jsr walk_act
	.ifdef FRAME_BUSY
	lda step50			; in a frame without a step nobody asks
	beq :+
	lda f:sight_begin
	sec
	sbc a:sight_count
	sta f:sight_near
:
	.endif
	jsr step_boss
	stz p_touch
	.if STEPS <> 50
	lda #0
	sta f:ride_x
	sta f:ride_y
	.endif
	jsr step_player_walls
	jsl far_walk_after		; the second walk, in a bank of its own (walk.inc)
	jsr boss_after			; the player against the parts of a boss, the parts against the map: 0x419450, 0x473080
	.ifdef POOLS
	jsr pool_step			; the small things, behind the objects that made them (src/pools)
	.endif
	jsr step_shots
	jsr step_effects
	.ifdef RESTING
	jsr rest_look			; who may rest from the next step on
	.endif
	inc steps
	jmp step_sweep

; engine_stands: behind the scripts, in place of all that, when they hold the game: only what the script's commands made and deleted is put in order.
; D = 0, DB = 0, and so afterwards
engine_stands:
	.ifdef POOLS
	lda pool_made
	beq :+
	jsl pool_unborn
:	.endif
	jmp list_sweep

; walk_act: every object that is awake acts, in the order of the list. There is no loop: each routine ends with NEXT_OBJECT, which jumps to the next
; one's, and behind the last one stands act_end, whose rts goes back to the caller. Meanwhile the window of the cartridge's RAM (BMAP, window_base)
; goes along with the objects. DB = 0. Leaves D = 0. Changes everything
walk_act:
	lda f:born_first
	bne @born
@shown:	stz new_pic
	lda #RECORD_BLOCK
	sta BMAP			; its upper byte is a register that only the main CPU can write
	stz window_base
	lda #WINDOW
	tcd
	ldx <r_go			; record 0 stands before the first object
	lda <r_page
	tcd
	jmp (.loword(acts),x)

; Who was made since the last walk has UNBORN_ROW, which draws nothing, however often the drawing comes by: now he acts, and is seen from this step on
@born:	jsr born_now
	bra @shown

act_end:				; behind the last one
	lda #0
	tcd
	; What is made from now on, until the next walk, is not seen before its first turn
	lda #UNBORN_ROW
	sta new_pic
	ldx shake_first
	bne @shaking
	rts

; Objects that were hit shake for some steps. The original counts down behind each object's routine; only the objects that shake
; are in this list, so the others don't pay for the question.
@shaking:
	ENTER_LISTS
@one:
	lda a:REC + r_shaking,x
	beq @next			; it was deleted in this step
	.if STEPS <> 50
	lda f:step50
	beq :+
	.endif
	dec a:REC + r_shaking,x
	beq @still
:	lda a:REC + r_shaking,x
@shows:	jsr shake_shows
@next:	lda a:REC + r_shake_next,x
	tax
	bne @one
	jsr shake_clean
	LEAVE_LISTS
	rts
@still:					; the original's drawing, behind the shots of this step, lets its damage rise as a number: main asks the weapons there (number_behind)
	lda a:REC + r_damage_shown,x
	beq @shows
	ldy <event_end
	cpy #EVENT_SPACE - EVENT_KEPT
	bcs @none
	lda #EVENT_SHAKEN
	sta a:.loword(EVENTS),y
	txa
	sta a:.loword(EVENTS) + 2,y
	tya
	adc #EVENT_SIZE
	sta <event_end
@none:	lda #0
	bra @shows
.assert ^EVENTS = ^RECORDS, error

; born_now: A = born_first. Whoever still has UNBORN_ROW gets 0, so the drawing finds his picture out. Any D, DB = 0. Keeps Y. Changes A, X
born_now:
	tax
	ENTER_LISTS
	cpx #BORN_NONE
	beq @done
	bcs @all
@one:	lda a:REC + r_pic,x
	cmp #UNBORN_ROW
	bne @all			; its record was free again and somebody else has it: the chain is not whole
	stz a:REC + r_pic,x
	lda a:REC + r_tile,x
	stz a:REC + r_tile,x
	tax
	bne @one
	bra @done
@all:	ldx a:REC + r_next
	beq @done
@each:	lda a:REC + r_pic,x
	cmp #UNBORN_ROW
	bne :+
	stz a:REC + r_pic,x
:	lda a:REC + r_next,x
	tax
	bne @each
@done:	stz a:.loword(born_first)
	LEAVE_LISTS
	rts

; shake_clean: takes the objects with e_shaking = 0 out of the list of those that shake. DB, D as in LISTS. Changes A, X, Y.
shake_clean:
	ldy #0				; the last one that stays
	ldx <shake_first
	beq @end
@one:
	lda a:REC + r_shaking,x
	beq @out
	txy
	lda a:REC + r_shake_next,x
	tax
	bne @one
@end:	rts
@out:
	lda a:REC + r_shake_next,x	; the one before it leads past it
	pha
	stz a:REC + r_shake_next,x
	tyx
	bne @middle
	sta <shake_first
	bra @next
@middle:
	sta a:REC + r_shake_next,x
@next:
	plx
	bne @one
	rts

; object_acts: the routine of object X runs once, now, outside the walks. A living object that is awake. Any D, any DB, and both come
; back. Changes everything else; the window stays at its record.
; While it runs the object is out of the walks' ways, as one that rests: so whatever its routine makes or ends, the ways lead past it, and
; its own way leads back here.
; object_out_acts: the same for one that is out of them already (obj_change): it comes into them behind its step.
.import object_out, unhit
.export object_out_acts
.export water_y : abs			; the colours (src/colour/world.s) and the picture of the water hang on it
object_out_acts:
	phb
	phd
	phx
	pea .loword(^RECORDS * $0101)
	plb
	plb
	lda #LISTS
	tcd
	jsr unhit			; object_become keeps one that rests where shots find it
	stz a:REC + r_link,x
	pea 0
	plb
	plb
	bra acts_now
object_acts:
	phb
	phd
	pea 0
	plb
	plb
	phx
	jsr object_out
acts_now:
	lda #ACT_BACK			; its way leads back to act_back
	sta f:RECORDS + r_go,x
	txa				; the window shows its record
	and #$6000
	sta window_base
	xba
	lsr a
	lsr a
	lsr a
	lsr a
	lsr a
	clc
	adc #RECORD_BLOCK
	sta BMAP			; as walk_act: the upper byte is a register that only the main CPU can write
	lda f:RECORDS + r_act,x
	tay
	txa
	and #$1F00
	ora #WINDOW
	tcd
	tyx
	jmp (.loword(acts),x)
act_back:
	plx
	lda f:RECORDS + r_type,x
	bmi :+				; it has ended itself, or is gone and waits for list_sweep
	jsr object_wake
:	pld
	plb
	rts

; object_shake: object X shakes for A steps; X = 0: nothing is done. Any D, DB = 0. Keeps X, Y. Changes A, t_1, t_2.
object_shake:
	cpx #0				; nobody: create_object had no place left
	beq @nobody
	phy
	sta t_2
	ENTER_LISTS
	lda a:REC + r_shaking,x
	bne @known
	lda <shake_first
	sta a:REC + r_shake_next,x
	stx <shake_first
@known:
	lda <t_2
	sta a:REC + r_shaking,x
	jsr shake_shows
	LEAVE_LISTS
	ply
@nobody:
	rts

; Near entries of what lives in the second walk's bank (walk.inc), for the weapons, the bosses and the types of the engine's bank
.repeat 2, H
	.import .ident(.sprintf("far_rest_begins_%d", H)) : far, .ident(.sprintf("far_rest_ends_%d", H)) : far
	.export .ident(.sprintf("rest_begins_%d", H)), .ident(.sprintf("rest_ends_%d", H))
.ident(.sprintf("rest_begins_%d", H)):
	jsl .ident(.sprintf("far_rest_begins_%d", H))
	rts
.ident(.sprintf("rest_ends_%d", H)):
	jsl .ident(.sprintf("far_rest_ends_%d", H))
	rts
	.import .ident(.sprintf("far_own_walls_%d", H)) : far
	.export .ident(.sprintf("own_walls_%d", H))
.ident(.sprintf("own_walls_%d", H)):
	jsl .ident(.sprintf("far_own_walls_%d", H))
	rts
.endrepeat
; What each of them does, takes and changes stands at its routine in pass.s and contact.s: walk_after is all of contact and walls; place_player makes
; the bounds of the contact in x follow Quote, whom somebody has moved; player_hurt takes A from his life; script_start asks for script A; solid_soft
; is his contact with something that he can walk through slowly, by the numbers in w_*
.import far_walk_after : far, far_place_player : far, far_player_hurt : far, far_script_start : far, far_solid_soft : far
walk_after:
	jsl far_walk_after
	rts
place_player:
	jsl far_place_player
	rts
player_hurt:
	jsl far_player_hurt
	rts
script_start:
	jsl far_script_start
	rts
solid_soft:
	jsl far_solid_soft
	rts
; ... and far entries of what the second walk asks of the engine's bank (ENGINE_CALL)
.macro WAY_OUT name
	.export .ident(.concat("out_", .string(name))) : far
.ident(.concat("out_", .string(name))):
	jsr name
	rtl
.endmacro
	WAY_OUT sound_new
	WAY_OUT event_new
	WAY_OUT object_delete
	WAY_OUT void_boxes

; Ways to the next object that lead into another 8 KB: the window goes there first, then the walk goes on with the object's own e_act. D is its page
; already
.repeat 4, WIN
.repeat 2, H
.ident(.sprintf("window_%d_%d", WIN, H)):
	lda #RECORD_BLOCK + WIN
	sta BMAP
	lda #WIN * $2000
	sta window_base
	ldx <r_act + H * RECORD_SIZE
	jmp (.loword(acts),x)
.endrepeat
.endrepeat

; The routine of each type, for the lower and the upper record of a page.
; kinds.inc says which types have one.
.include "kinds.inc"
.ifdef ACTS_APART			; a cartridge with banks of types: each has this table at the same place (bank.s)
.segment "ACTS"
.endif
acts:
	KIND_ENTRIES
.repeat 4, WIN
	.word .loword(.ident(.sprintf("window_%d_0", WIN))), .loword(.ident(.sprintf("window_%d_1", WIN)))
.endrepeat
	.word .loword(act_end)
	.word .loword(act_none_0), .loword(act_none_1)
	.word .loword(act_back)
.segment "ENGINE"
	KIND_WAYS
; For the tables of the other banks
.repeat 4, WIN
.repeat 2, H
	.export .ident(.sprintf("far_window_%d_%d", WIN, H)) : far := .ident(.sprintf("window_%d_%d", WIN, H))
.endrepeat
.endrepeat
.export far_act_end : far := act_end, far_act_back : far := act_back

; engine_forgets: a game begins, a new one or a saved one: nobody has shot yet. The original sets this time to 0 in both (0x41D5E3, 0x41D530) and at no
; change of room: without it Curly runs to where an enemy of the last game stood. The place that belongs to it stays, as there
engine_forgets:
	lda #0
	sta f:curly_time
	rts

; engine_start: an empty world, when the cartridge starts. The engine's variables in I-RAM become 0, those of the pool, the list and the room's
; pictures what an empty room has. D = 0, DB = 0. Changes A, X, Y, t_1, t_2, t_6, t_8
engine_start:
	jsl engine_clear
	.ifdef POOLS
	jsr pool_clear
	.endif
	lda #.loword(no_pictures)
	sta room_pictures
	lda #^no_pictures
	sta room_pictures + 2
	jmp list_start
.segment "WALK"
; engine_clear: the first half of that. All variables of the engine from places_free on, its locals too, and what several types look at (OBJECT_VARS)
; become 0, and the arithmetic unit multiplies. Far. DB = 0. Keeps Y. Changes A, X
engine_clear:
	ldx #ENGINE_LOCALS_END - $3200 - 2
@clear:
	stz a:$3200,x
	dex
	dex
	bpl @clear
	stz MATH_MODE
	ldx #REST_BITS - OBJECT_VARS - 2	; what several types look at (make_objects.py, SHARED)
	lda #0
@shared:
	sta f:OBJECT_VARS,x
	dex
	dex
	bpl @shared
	rtl
.segment "ENGINE_DATA"
no_pictures:	.res 2 * SPRITES	; until the loader has set the room's table
