; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The list of objects: making them, taking them away, and the three chains.
;
; For all routines here: SA-1, A and X 16 bits. D and DB are anything and come back as they were, unless a head says otherwise. "D and DB as in LISTS"
; means as ENTER_LISTS (engine.inc) leaves them: D = LISTS, where the engine's variables are one byte away, and DB = the bank of the records. The
; handle of an object, which is what X and Y hold here, is the place of its record. A, X, Y and the flags are lost unless a head says "keeps".
;
; e_next and e_prev hold all objects in the order of their places; record 0 stands at both ends. e_link and e_go lead through those
; that are awake, ready for the walks: D of the next record and the entry of its routine. They repeat what the next object is, so whoever
; changes the type of an object or its neighbours calls relink. e_draw and e_behind hold those that have a picture (below).
;
; An object that is gone stays in the list, without a routine, until list_sweep at the end of the step: the walk may stand on it, and
; others may be on their way through the list. An object that ends itself as the last thing it does (OBJECT_ENDS) goes at once.
; Its record goes to the end of the queue of free ones, so a handle that somebody still holds shows the old object for long.
.include "engine.inc"
.segment "ENGINE"

	.ifdef SWEEPS_LATER
.segment "BWREST2" : far
rewards_top:	.res 2			; the weapons': what waits to be left (src/weapons/drops.s, reward_or_later)
.export rewards_top
.segment "ENGINE"
	.endif

; list_start: no objects at all, and every record free. Before the first room (engine_start).
; Changes: A, X, Y, t_1, t_2, t_6, t_8 and all variables of the list
list_start:
	ENTER_LISTS
	jsr list_open
	jsr list_linked
	LEAVE_LISTS
	rts

; set_link: the walks go from object X to object Y (0: from the start, to the end). It writes the three fields of X that the walk reads when it leaves
; X: its page, its link and its go. Between two records of the same window (8 KB) the entry of Y's routine stands in go itself; into another window go
; is a step that changes the window first and then reads e_act. D and DB as in LISTS. Keeps X, Y. Changes A, t_1, t_2. 71 cycles.
set_link:
	tya
	beq @end
	stx <t_1
	eor <t_1
	sta <t_2			; what is different in the two handles
	and #$6000
	bne @window
	tya
	and #$1F00
	ora #WINDOW
	sta a:REC + r_page,x
	sta <t_1
	lda <t_2
	and #RECORD_SIZE
	eor #RECORD_SIZE
	beq :+
	lda #LINK_SAME_HALF
:	ora <t_1
	sta a:REC + r_link,x
	lda a:REC + r_act,y
	sta a:REC + r_go,x
	rts
@window:				; bits 13 and 14 of the handle are its window, bit 7 its half
	tya
	and #$6000
	xba
	lsr a
	lsr a
	lsr a				; window * 4
	sta <t_2
	tya
	and #RECORD_SIZE
	beq @lower
	inc <t_2
	inc <t_2
@lower:
	lda <t_2
	clc
	adc #ACT_WINDOW
	sta a:REC + r_go,x
	tya
	and #$1F00
	ora #WINDOW
	sta a:REC + r_page,x
	ora <t_2
	adc #LINK_WINDOW		; carry is clear
	sta a:REC + r_link,x
	rts
@end:
	lda #WINDOW
	sta a:REC + r_page,x
	ora #LINK_END
	sta a:REC + r_link,x
	lda #ACT_END
	sta a:REC + r_go,x
	rts

; link_around: the walks' ways to X and from X, wherever the ones that are awake may be; nothing when X rests itself. D and DB as in LISTS. Keeps X.
; Changes A, Y, t_1, t_2.
link_around:
	lda a:REC + r_place,x
	bpl :+
	rts
:	phx
	txy
	jsr awake_before
link_far:				; X = the one before Y; on the stack the handle that comes back in X
	jsr set_link
	tyx
	jsr awake_behind
	txy
	plx
	jmp set_link
; link_woken: the same for one of several that object_woken has woken, in any order. One of them that stands behind X and came first has given X its
; way on already (r_page is no longer 0), and the way of the one before X still leads past both: so only the way to X is made. Else link_around has to
; look: the way of the one before may lead to X itself already, for of three the middle one may come first. D and DB as in LISTS. Keeps X. Changes A,
; Y, t_1, t_2
link_woken:
	ldy a:REC + r_page,x
	beq link_around
	phx
	txy
	jsr awake_before
	jsr set_link
	plx
	rts
; link_known: the same for X, which has no way yet, and nobody behind it was woken and linked since the one before it got his (object_wake,
; create_object). D and DB as in LISTS. Keeps X. Changes A, Y, t_1, t_2
link_known:
	phx
	txy
	jsr awake_before
	; The way on from there is X's own from now on: looking for its end past all that rest costs up to 800 cycles, twelve times in one frame when a script changes many
	stx <t_1
	tya
	eor <t_1
	bit #$6000
	bne @far			; another window: the way has another form
	and #RECORD_SIZE
	beq :+
	lda #LINK_SAME_HALF
:	sta <t_2
	lda a:REC + r_page,x
	beq @far			; it was woken itself, and nobody has linked it yet (object_woken)
	sta a:REC + r_page,y
	lda a:REC + r_link,x
	bit #<~LINK_SAME_HALF
	beq @near
	and #<~LINK_SAME_HALF
	cmp #<LINK_LEVEL
	bcs @far			; a word that stands there for one moment only
	lda a:REC + r_link,x		; into another window, or to the end: the same from everywhere
	bra :+
@near:	eor <t_2
:	sta a:REC + r_link,y
	lda a:REC + r_go,x
	sta a:REC + r_go,y
	jsr set_link			; and from the one before it to X
	plx
	rts
@far:	bra link_far
.assert LINK_SAME_HALF = $8080 && LINK_WINDOW & $7F && LINK_END & $7F && <LINK_END < <LINK_LEVEL && <LINK_LEVEL < <LINK_WALLS && <LINK_WALLS < $80 && RECORD_SIZE = $80, error, "link_known"

; awake_before: X = the last object before X that is awake; 0 = none. D and DB as in LISTS. Keeps Y. Changes A
awake_before:
	lda a:REC + r_prev,x
	tax
	lda a:REC + r_place,x
	bmi awake_before
	rts
; awake_behind: X = the first object behind X that is awake; 0 = none. D and DB as in LISTS. Changes A, Y
awake_behind:				; X and Y in turn: 19 cycles for one that rests
	ldy a:REC + r_next,x
	lda a:REC + r_place,y
	bpl @odd
	ldx a:REC + r_next,y
	lda a:REC + r_place,x
	bmi awake_behind
	rts
@odd:	tyx
	rts

; relink: link_around for others, after X changed its type by hand. Keeps X. Changes A, Y, t_1, t_2.
relink:
	ENTER_LISTS
	jsr link_around
	LEAVE_LISTS
	rts

; create_object: A = type, Y = the place of the original's list from which on it looks for a free one; new_x, new_y, new_xspeed,
; new_yspeed, new_dir, new_parent. Returns X = the handle and C = 0. X = 0 and C = 1: all places are taken, nothing was made.
; Like the original's: the fields of npc.tbl, everything else 0. Any D. Changes A, Y, t_*, new_type, new_place.
; In the game types 4, 73, 199, 265, 270, 286, 287 and 295 become small things of the pool: X = 0 and C = 0, and nothing to write to. For them DB = 0.
create_object:
	.ifdef POOLS			; a small thing goes to the pool (src/pools) and has no record: X = 0
	tax
	lda f:pool_kind_of,x
	and #$00FF
	beq :+
	jmp pool_new
:	txa
	.endif
; X = 0 always comes with C = 1
	phb
	phd
	pea .loword(^RECORDS * $0101)
	plb
	plb
	tax
	lda #LISTS
	tcd
	stx <new_type
	cpy #LATE_PLACES
	bne @early_place
	; The first free place from Y on. What is made during play starts at 256: there none below places_free is free, and what this search passes
	; is taken, too, so the next one begins behind it. The byte in front of a place says who is in front of it, usually.
	; With a record left there is a place: 256 of them stand from 256 on
	.assert ALL_PLACES - LATE_PLACES > MOST_OBJECTS, error
	ldy <places_free
@from_256:
	ldx <free_first			; a record: the one that is free for the longest time
	beq @full
@late:	lda a:PLACES - 1,y
	cmp #$0100
	bcs @taken
	sty <new_place
	iny
	sty <places_free
	xba				; number of the record -> handle
	lsr a
	beq @late_gap
	bra @known
@taken:	lda a:PLACES + 1,y		; the next two
	bit #$00FF
	beq @next_one
	iny
	iny
	cmp #$0100
	bcs @taken
	bra @late
@next_one:
	iny
	bra @late
@full:
	ldx #0
	LEAVE_LISTS
	sec
	rts
@late_gap:				; nobody in the place before it
	dey
	dey
@gap:	; Y = the place before new_place, with nobody in it
	cpy #LATE_PLACES - 1
	beq @early
	bcs @down
	ldy <last_early
	lda a:REC + r_place,y
	and #.loword(~OBJECT_RESTS)
	cmp <new_place
	bcc @early
	beq @early
	ldy <new_place			; seldom: he comes between others
@down:
	dey
	bmi @first
	cpy #LATE_PLACES - 1		; nobody from 256 on: behind the last one below, though it may be gone since this step and nobody in PLACES. In
	beq @early			; front of it, the next one at 256 would come behind this one
	lda a:PLACES,y
	and #$00FF
	beq @down
	xba
	lsr a
	bra @known
@early:
	lda <last_early
	bra @known
@first:	lda #0				; it becomes the first one
	bra @known
@early_place:				; from another place on: the first objects of a room and the few that ask for a lower one
	cpy #ALL_PLACES
	bcs @full
	lda a:PLACES,y
	and #$00FF
	beq @free
	iny
	bra @early_place
@free:
	ldx <free_first			; a place is free; is a record, too?
	beq @full
	sty <new_place
	cpy <places_free
	bne :+
	inc <places_free
:	dey
	bmi @first
	lda a:PLACES,y
	and #$00FF
	beq @gap
	xba
	lsr a
	; X = its record, A = who is in front of it
@known:
	sta <t_3
	lda a:REC + r_next,x
	sta <free_first
	dec <free_count
	txa
	asl a
	xba
	ldy <new_place
	sep #$20
	.a8
	sta a:PLACES,y
	rep #$20
	.a16
	jsr copy_template
	; What the caller gave
	lda <new_x
	sta a:REC + r_x,x
	lda <new_x + 2
	sta a:REC + r_x + 2,x
	lda <new_y
	sta a:REC + r_y,x
	lda <new_y + 2
	sta a:REC + r_y + 2,x
	lda <new_xspeed
	sta a:REC + r_xspeed,x
	lda <new_yspeed
	sta a:REC + r_yspeed,x
	lda <new_dir
	sta a:REC + r_dir,x
	lda <new_parent
	sta a:REC + r_parent,x
	lda <new_pic
	sta a:REC + r_pic,x
	beq :+
	jsr unborn
:	lda <new_place
	sta a:REC + r_place,x
	; Into the list, behind t_3
	cmp #LATE_PLACES
	lda <t_3
	sta a:REC + r_prev,x
	bcs :+
	cmp <last_early
	bne :+
	stx <last_early
:	tay
	lda a:REC + r_next,y
	sta <t_4
	sta a:REC + r_next,x
	txa
	sta a:REC + r_next,y
	ldy <t_4
	sta a:REC + r_prev,y
	; Into the walks. Usually both beside it are awake, and the one in front is in the same 8 KB: then its way on is the way of the new one, and the
	; ways of set_link need no call
	lda a:REC + r_place,y
	bmi @around
	ldy <t_3
	lda a:REC + r_place,y
	bmi @around
	tya
	stx <t_1
	eor <t_1
	sta <t_2			; what is different in the two handles
	and #$6000
	bne @around
	lda <t_4
	beq @last			; nobody awake behind it: its way is the end's
	lda <t_2
	and #RECORD_SIZE
	bne @other_half
	lda a:REC + r_page,y		; in the same half: its way on is the one that y had
	sta a:REC + r_page,x
	lda a:REC + r_link,y
	sta a:REC + r_link,x
	lda a:REC + r_go,y
	sta a:REC + r_go,x
	bra @to_it
@around:
	jsr link_known
	bra @linked
@other_half:
	ldy <t_4
	jsr set_link
	lda <t_3
	tay
	txa				; set_link has changed t_2
	eor <t_3
	sta <t_2
	bra @to_it
@last:	lda #WINDOW
	sta a:REC + r_page,x
	ora #LINK_END
	sta a:REC + r_link,x
	lda #ACT_END
	sta a:REC + r_go,x
@to_it:	txa				; from Y = t_3 to it
	and #$1F00
	ora #WINDOW
	sta a:REC + r_page,y
	sta <t_1
	lda <t_2
	and #RECORD_SIZE
	eor #RECORD_SIZE
	beq :+
	lda #LINK_SAME_HALF
:	ora <t_1
	sta a:REC + r_link,y
	lda a:REC + r_act,x
	sta a:REC + r_go,y
@linked:
	; Into the drawing: find_pictures and show_behind, in line
	ldy a:REC + r_pics,x
	beq @done
	lda [<room_pictures],y
	sta a:REC + r_pics,x
	beq @done
	ldy <t_3
@behind:
	lda a:REC + r_behind,y		; back to the nearest object before it that is in the chain
	cmp #NOT_DRAWN
	bne @here
	lda a:REC + r_prev,y
	tay
	bra @behind
@here:	lda a:REC + r_draw,y		; and it comes right behind that one
	sta a:REC + r_draw,x
	and #CHAIN_HANDLE
	sta <t_1
	txa
	sta a:REC + r_draw,y
	tya
	sta a:REC + r_behind,x
	ldy <t_1
	txa
	sta a:REC + r_behind,y
@done:	LEAVE_LISTS
	clc
	rts
create_from_256 = @from_256

; create_many: X objects of type A one after the other, all with the same new_*, as so many MAKE would make them (make_object in objects.s). No type of
; the pool. Y = e_place of the maker: what gets a place in front of it is not drawn before the next step. For a type's routine in another bank: one way
; through its gate for all. Any D, any DB. Changes A, X, Y, t_*, h_count, h_1, new_type,
; new_place
create_many:
	phb
	phd
	pea .loword(^RECORDS * $0101)
	plb
	plb
	pha
	lda #LISTS
	tcd
	pla
	sta <new_type
	stx <h_count
	sty <h_1
@one:	pea .loword(@made - 1)		; as if create_object had been called and had saved what it gives back
	phb
	phd
	ldy <places_free
	jmp create_from_256
@made:	bcs @full			; and so would all others be
	lda <h_1
	cmp a:REC + r_place,x
	bcc :+
	lda #UNBORN_ROW
	sta a:REC + r_pic,x
	jsr unborn
:	dec <h_count
	bne @behind
@full:	LEAVE_LISTS
	rts
; The next ones stand in a row behind the one that was made last, X, as long as the places there are free: 770 cycles for each instead of 970. Nobody
; looks for a place, for who is awake or for who is drawn there, and what leads to the one behind them all is written once, at the end. All of one
; type, so all of them are drawn, or none
@behind:
	stx <t_3			; who is in front of the next one
	ldy <places_free
	lda a:PLACES,y
	and #$00FF
	bne @one
	lda <free_first
	beq @one			; it says so to nobody, like create_object
	lda a:REC + r_next,x
	sta <t_4			; who is behind them all
	lda a:REC + r_behind,x
	sta <t_6			; NOT_DRAWN: none of them is
	lda a:REC + r_draw,x
	sta <t_5			; and who is drawn behind them all, with its flags
@next:	ldx <free_first
	lda a:REC + r_next,x
	sta <free_first
	dec <free_count
	sty <new_place
	txa
	asl a
	xba				; handle -> number of the record
	sep #$20
	.a8
	sta a:PLACES,y
	rep #$20
	.a16
	iny
	sty <places_free
	jsr copy_template
	; what the caller gave
	.repeat 2, W
	lda <new_x + 2 * W
	sta a:REC + r_x + 2 * W,x
	lda <new_y + 2 * W
	sta a:REC + r_y + 2 * W,x
	.endrepeat
	lda <new_xspeed
	sta a:REC + r_xspeed,x
	lda <new_yspeed
	sta a:REC + r_yspeed,x
	lda <new_dir
	sta a:REC + r_dir,x
	lda <new_parent
	sta a:REC + r_parent,x
	lda <new_pic
	sta a:REC + r_pic,x
	bne @unborn
	lda <h_1			; in front of its maker?
	cmp <new_place
	bcc @born
	lda #UNBORN_ROW
	sta a:REC + r_pic,x
@unborn:
	jsr unborn
@born:	lda <new_place
	sta a:REC + r_place,x
	ldy <t_3
	tya
	sta a:REC + r_prev,x
	stx <t_1
	eor <t_1
	sta <t_2			; the way to it, as in set_link
	txa				; the list's way from the one before it
	sta a:REC + r_next,y
	lda <t_2			; and the walks', as set_link makes it
	and #$6000
	beq :+
	jmp @far
:	txa
	and #$1F00
	ora #WINDOW
	sta a:REC + r_page,y
	sta <t_1
	lda <t_2
	and #RECORD_SIZE
	eor #RECORD_SIZE
	beq :+
	lda #LINK_SAME_HALF
:	ora <t_1
	sta a:REC + r_link,y
	lda a:REC + r_act,x
	sta a:REC + r_go,y
@there:	lda <t_6			; into the drawing's chain, behind the one that was made last
	cmp #NOT_DRAWN
	beq @hidden
	tya
	sta a:REC + r_behind,x
	txa
	sta a:REC + r_draw,y
	ldy a:REC + r_pics,x		; as find_pictures
	lda [<room_pictures],y
@pics:	sta a:REC + r_pics,x
	stx <t_3
	dec <h_count
	beq @last
	ldy <places_free
	lda a:PLACES,y
	and #$00FF
	bne @last
	lda <free_first
	beq @last
	jmp @next
@last:	lda <t_4			; X = the last one
	sta a:REC + r_next,x
	tay
	txa
	sta a:REC + r_prev,y
	lda <t_6
	cmp #NOT_DRAWN
	beq :+
	lda <t_5
	sta a:REC + r_draw,x
	and #CHAIN_HANDLE
	tay
	txa
	sta a:REC + r_behind,y
:	ldy <t_4
:	lda a:REC + r_place,y		; its way on: to the first one behind it that is awake
	bpl :+
	lda a:REC + r_next,y
	tay
	bra :-
:	jsr set_link
	lda <h_count
	beq @end
	jmp @one
@end:	LEAVE_LISTS
	rts
@hidden:
	ldy a:REC + r_pics,x		; nobody is drawn there: only which pictures it has
	beq @pics_0
	lda [<room_pictures],y
	bra @pics
@pics_0:
	tya
	bra @pics
@far:	phx
	phy
	txy
	plx
	jsr set_link			; keeps X, Y
	txy
	plx
	bra @there

; unborn: object X has UNBORN_ROW, for it was made in front of the one that acts, or outside of the first walk: it is not drawn before it has had its
; first turn. It goes into the chain of those that walk_act shows (born_first, on through their field tile); BORN_ALL there says that the
; chain is broken and all have to be looked at. D and DB as in LISTS. Keeps X, Y. Changes A
unborn:
	lda a:.loword(born_first)
	bmi @all
	sta a:REC + r_tile,x
	stx a:.loword(born_first)
	rts
@all:	lda #BORN_ALL
	sta a:.loword(born_first)
	rts

; obj_unborn: a script has stopped the game. When that is the first thing in a room, before any object had its turn, the original draws none of them
; until the game goes on (rooms 67, 80 and 87). Far. Any D, any DB. Keeps Y. Changes A, X
.export obj_unborn
obj_unborn:
	ENTER_LISTS
	lda a:.loword(born_first)
	cmp #BORN_NONE
	bne @done
	ldx a:REC + r_next
	beq @done
@one:	lda #UNBORN_ROW
	sta a:REC + r_pic,x
	lda a:REC + r_next,x
	tax
	bne @one
	lda #BORN_ALL
	sta a:.loword(born_first)
@done:	LEAVE_LISTS
	rtl

; ---- A room's list, for the loader alone: list_open, then one after the other in the order of their places, then list_linked. As create_object
; and object_rest would leave everything, in less than half of their time: nobody has to look for a place, for the one in front or for who is awake.
; The records come in a row from RECORD_SIZE on, and nothing behind free_first is touched before list_linked: the loader's pictures may lie there.
; D and DB as ENTER_LISTS leaves them all the time.
listed_awake	= t_6			; the last one that does not rest
listed_place	= t_7			; the caller's: the place of the next one
listed_last	= t_8			; the last one
listed_drawn	= new_place		; the last one with pictures

; list_open: an empty list, ready for object_listed: all places free, record 0 as the nobody at both ends, and every counter and chain of the engine
; at its beginning. What rested in the old room is forgotten with it. Keeps Y (rest_start does, too). Changes A, X
list_open:
	lda #0
	ldx #ALL_PLACES - 2
@places:
	sta a:PLACES,x
	dex
	dex
	bpl @places
	; Record 0: nobody, far away from everything
	ldx #RECORD_SIZE - 2
@nobody:
	sta a:REC,x
	dex
	dex
	bpl @nobody
	stz <dead_first
	stz <ends_first
	.ifdef SWEEPS_LATER
	lda #0
	sta f:rewards_top		; what beaten objects of the old room still had to leave
	.endif
	stz <shake_first
	stz <last_early
	stz <resting
	stz <rest_hits
	lda #BORN_NONE
	sta a:.loword(born_first)
	.ifdef RESTING
	jsr rest_start
	.endif
	stz <wide_objects
	stx <reach_class		; negative: walk_after sets them anew
	stx <way_now
	stz <listed_awake
	stz <listed_last
	stz <listed_drawn
	lda #LATE_PLACES
	sta <places_free
	lda #RECORD_SIZE
	sta <free_first
	lda #MOST_OBJECTS
	sta <free_count
	rts

; object_listed: an object of type new_type, place listed_place, new_x, new_y, new_dir; no speed, no parent. Out: X = its handle, C = 0; C = 1: all
; records are taken. It is awake, and it is drawn if its sprite has pictures in this room. Changes A, Y, t_1, t_2. About 580 cycles
object_listed:
	jsr record_listed
	bcs @full
	lda <new_x
	sta a:REC + r_x,x
	lda <new_x + 2
	sta a:REC + r_x + 2,x
	lda <new_y
	sta a:REC + r_y,x
	lda <new_y + 2
	sta a:REC + r_y + 2,x
	lda <new_dir
	sta a:REC + r_dir,x
	lda <listed_place
	sta a:REC + r_place,x
	txy				; the walks go from the last one to it
	ldx <listed_awake
	jsr set_link
	tyx
	stx <listed_awake
	ldy a:REC + r_pics,x		; and so does the drawing, if it has pictures here (find_pictures, show_behind)
	beq @done
	lda [<room_pictures],y
	sta a:REC + r_pics,x
	beq @done
	txa
	ldy <listed_drawn
	sta a:REC + r_draw,y
	tya
	sta a:REC + r_behind,x
	stx <listed_drawn
@done:	clc
@full:	rts
; nobody_listed: a place where the original has an object of type 0 that never does anything: it rests from the start. In: listed_place. Out: C = 1:
; all records are taken. Changes A, X, Y, new_type
nobody_listed:
	stz <new_type
	jsr record_listed
	bcs @full
	stz a:REC + r_x,x
	stz a:REC + r_x + 2,x
	stz a:REC + r_y,x
	stz a:REC + r_y + 2,x
	lda #DIR_LEFT
	sta a:REC + r_dir,x
	lda <listed_place
	ora #OBJECT_RESTS
	sta a:REC + r_place,x
	stz a:REC + r_link,x		; as object_rest: not in rest_hits, and no row of rest.s. The template has neither, and the last room or the
	stz a:REC + r_go,x		; loader's pictures lay here
	inc <resting
@full:	rts

; record_listed: what both have in common: the next record in the row for the type new_type at the place listed_place, behind all that were listed
; before it. It has no way of the walks and no place in the drawing yet, and x, y, dir and place are the caller's to write.
; Out:     X = the handle, C = 0. C = 1: all records are taken
; Changes: A, Y
record_listed:
	ldx <free_first
	bmi @full
	txa
	asl a
	xba
	ldy <listed_place
	sep #$20
	.a8
	sta a:PLACES,y
	rep #$20
	.a16
	cpy <places_free
	bne :+
	inc <places_free
:	cpy #LATE_PLACES
	bcs :+
	stx <last_early
:	jsr copy_template
	stz a:REC + r_xspeed,x
	stz a:REC + r_yspeed,x
	stz a:REC + r_parent,x
	dec <free_count
	ldy <listed_last
	tya
	sta a:REC + r_prev,x
	stx <listed_last
	txa
	sta a:REC + r_next,y
	clc
	adc #RECORD_SIZE		; C = 0: at most $8000, and that is none
	.assert MOST_OBJECTS * RECORD_SIZE + RECORD_SIZE = $8000, error
	sta <free_first
	rts
@full:	sec
	rts

; list_linked: the room's list is complete. Its last object gets its ends, for the list, the walks and the drawing, and all records behind it become
; the queue of free ones. Changes A, X, Y (Y = 0), t_1, t_2
list_linked:
	ldx <listed_last
	stz a:REC + r_next,x
	stx a:REC + r_prev
	ldx <listed_drawn
	lda #CHAIN_END
	sta a:REC + r_draw,x
	stx a:REC + r_behind
	ldx <listed_awake
	ldy #0
	jsr set_link
	; All others are free, in a row. Their type says so too: the loader's pictures may lie there, and who looks at every record without the
	; list (the near sprites) would take them for objects
	lda <free_first
	bmi @none
@free:	tax
	lda #$8000
	sta a:REC + r_type,x
	txa
	clc
	adc #RECORD_SIZE
	sta a:REC + r_next,x
	bpl @free
	stz a:REC + r_next,x
	stx <free_last
	rts
@none:	stz <free_first
nobody:
	rts

; object_delete: object X is gone, at once for everybody who asks, for the walks and for the drawing. Keeps X. Changes A, Y, t_*.
; X = 0, what create_object gives when the list is full: nothing is done. The same for object_become and object_shake.
object_delete:
	cpx #0
	beq nobody
	ENTER_LISTS
	lda a:REC + r_type,x
	bmi @was_gone
	ora #$8000
	sta a:REC + r_type,x
	stz a:REC + r_bits,x		; no contact
	stz a:REC + r_damage,x
	stz a:REC + r_shape,x
	stz a:REC + r_mode,x
	stz a:REC + r_touch,x		; not MODE_RESTS: e_floor holds something else soon
	stz a:REC + r_shaking,x
	lda #$8000			; no walls: all places but one, far outside every room. With 0 that one would be the topmost half pixel, and
	sta a:REC + r_box_x,x		; the walls' answer for a dead one there would go into e_floor, the chain of the dead
	sta a:REC + r_box_y,x
	lda #$FFFF
	sta a:REC + r_box_w,x
	sta a:REC + r_box_h,x
	jsr free_place
	jsr hide_here
	; Its record is one of those that list_sweep takes
	lda <dead_first
	sta a:REC + r_floor,x
	stx <dead_first
	; No routine
	txa
	and #RECORD_SIZE
	beq :+
	lda #2
:	clc
	adc #ACT_GONE
	sta a:REC + r_act,x
	sta <t_1
	lda a:REC + r_place,x
	bmi @was_gone
	phx
	jsr awake_before
	lda a:REC + r_go,x
	cmp #ACT_WINDOW			; a step into another window reads e_act itself
	bcs :+
	lda <t_1
	sta a:REC + r_go,x
:	plx
@was_gone:
	LEAVE_LISTS
	rts

; object_ends: the same for the object that acts, as the last thing its routine does (OBJECT_ENDS): its record is free at once. Its way to
; the next one stays in it, and the walk goes on with that. Changes A, X, Y, t_*.
object_ends:
	ENTER_LISTS
	lda a:REC + r_type,x
	bmi @was_gone
	ora #$8000
	sta a:REC + r_type,x
	lda a:REC + r_shaking,x
	beq :+
	stz a:REC + r_shaking,x
	phx
	jsr shake_clean
	plx
:	jsr free_place
	jsr hide_here
	jsr take_out
@was_gone:
	LEAVE_LISTS
	rts

; free_place: another object may have the place of object X from now on. D and DB as in LISTS. Keeps X. Changes A, Y.
free_place:
	lda a:REC + r_place,x
	and #.loword(~OBJECT_RESTS)
	tay
	sep #$20
	.a8
	lda #0
	sta a:PLACES,y
	rep #$20
	.a16
	cpy #LATE_PLACES
	bcc :+
	cpy <places_free
	bcs :+
	sty <places_free
:	rts

; copy_template: record X as it is in a new object of type new_type, from the field box_x on, and e_act. 112 bytes by the SA-1's DMA.
; It also tells wide_objects when the type has a hit box that the quick search does not cover. D and DB as in LISTS. Keeps X, Y. Changes A.
TEMPLATE_FROM	= r_box_x
.assert TEMPLATE_FROM < $80, error, "one byte"
.assert TEMPLATE_FROM .mod 2 = 0, error, "the SA-1's DMA out of the ROM begins at an even address"
copy_template:
	sep #$20
	.a8
	lda #$84			; on, from ROM to cartridge RAM. First of all: it clears the parameters
	sta f:DCNT
	rep #$20
	.a16
	lda <new_type
	xba
	lsr a				; type * 128, with bit 8 of the type in C
	bcc :+
	ora #$8000
:	ora #TEMPLATE_FROM
	sta f:SDA			; kind_data begins at the start of a bank
	txa
	and #$0080
	ora #TEMPLATE_FROM
	xba
	ora #^kind_data
	sta f:SDA + 2			; the bank, and the lowest byte of where to
	lda #RECORD_SIZE - TEMPLATE_FROM
	sta f:DTC
	txa
	clc
	adc #REC
	xba
	and #$00FF
	ora #^RECORDS << 8
	sta f:DDA + 1			; the last byte starts it
	; wait for the end of the copy
	sep #$20
	.a8
@copy:
	lda f:CFR
	and #$20
	beq @copy
	sta f:CIC
	lda #0
	sta f:DCNT
	rep #$20
	.a16
	txa				; its routine: the copy for its half of the page
	and #RECORD_SIZE
	beq :+
	lda #ACT_HALF
:	clc
	adc <new_type
	adc <new_type
	sta a:REC + r_act,x
	lda a:REC + r_shape,x
	and #SHAPE_VAST | SHAPE_BROAD
	beq :+
	tsb <wide_objects
:	rts

; find_pictures: e_pics of object X, which has 2 * the number of its sprite there. Out: A = e_pics, and Z = 1
; when it has no pictures in this room. D and DB as in LISTS. Keeps X. Changes Y. 24 cycles
find_pictures:
	ldy a:REC + r_pics,x
	beq :+
	lda [<room_pictures],y
	sta a:REC + r_pics,x
	rts
:	tya
	rts

; object_hit_box: object X gets another hit box: t_1 to t_4 = front, top, back, bottom in whole pixels. The same rules as in
; make_kinds.py, which explains them. For a new size alone: call it as well. DB = 0; any D. Keeps X.
; Changes A, Y, t_1 to t_5; t_1 to t_4 are the same distances in units afterwards, in half pixels with SHAPE_VAST. A box that is not narrow
; also leaves its bits, SHAPE_BROAD and perhaps SHAPE_VAST, in wide_objects.
object_hit_box:
	stz t_5
	lda t_2				; too large for 16 bits, or for the quick contact?
	clc
	adc t_4
	cmp #64
	bcs @vast
	lda t_2
	cmp #49
	bcs @vast
	lda t_4
	cmp #49
	bcs @vast
	lda t_1
	cmp #33
	bcs @vast
	lda t_3
	cmp #33
	bcc @contact
@vast:
	lda #SHAPE_VAST | SHAPE_BROAD
	bra @wide
@contact:
	lda t_1				; the same border as in make_kinds.py
	cmp #NARROW_X + 1
	bcs @broad
	lda t_3
	cmp #NARROW_X + 1
	bcs @broad
	lda t_2
	cmp #NARROW_Y + 1
	bcs @broad
	lda t_4
	cmp #NARROW_Y + 1
	bcc @narrow
@broad:	lda #SHAPE_BROAD
@wide:	sta t_5
	tsb wide_objects
@narrow:
	lda f:RECORDS + r_size,x
	cmp #3
	lda t_4				; bottom: up to 8, for size 3 from 3 to 16
	bcs @big
	cmp #9
	bcs @no_floor
	bra @floor
@big:	pha
	lda #SHAPE_BIG
	tsb t_5
	pla
	cmp #3
	bcc @no_floor
	cmp #17
	bcs @no_floor
@floor:
	lda t_3				; and the back from 4 on
	cmp #4
	bcs @water
@no_floor:
	lda #SHAPE_NO_FLOOR
	tsb t_5
@water:
	lda t_3				; none of the three below 3
	cmp #3
	bcc @no_water
	lda t_2
	cmp #3
	bcc @no_water
	lda t_4
	cmp #3
	bcs @known
@no_water:
	lda #SHAPE_NO_WATER
	tsb t_5
@known:
	lda t_5				; top, back and bottom up to 8; for size 3 each from 4 on, back and bottom up to 16
	and #SHAPE_BIG
	bne @big_too
	lda t_2
	cmp #9
	bcs @long
	lda t_3
	cmp #9
	bcs @long
	lda t_4
	cmp #9
	bcc @short
	bra @long
@big_too:
	lda t_2
	cmp #4
	bcc @long
	lda t_3
	cmp #4
	bcc @long
	cmp #17
	bcs @long
	lda t_4
	cmp #4
	bcc @long
	cmp #17
	bcc @short
@long:	lda #SHAPE_LONG
	tsb t_5
@short:
	lda t_5
	sta f:RECORDS + r_shape,x
	; Pixels to units: * 256 by xba, or only to half pixels
	ldy #0
@side:
	lda t_5
	and #SHAPE_VAST
	bne @in_pixels
	lda t_1,y
	xba
	bra @in_units
@in_pixels:
	lda t_1,y
@in_units:
	.repeat UNIT_SHIFT - 8
	asl a
	.endrepeat
	sta t_1,y
	iny
	iny
	cpy #8
	bne @side
	lda t_1				; into the record; the spans are both sides together with what Quote's middle reaches
	sta f:RECORDS + r_hit_front,x
	clc
	adc t_3
	adc #2 * PLAYER_POINT - 1
	sta f:RECORDS + r_span_x,x
	lda t_2
	sta f:RECORDS + r_hit_top,x
	clc
	adc t_4
	adc #2 * PLAYER_POINT - 1
	sta f:RECORDS + r_span_y,x
	lda t_3
	sta f:RECORDS + r_hit_back,x
	lda t_4
	sta f:RECORDS + r_hit_bottom,x
	lda #0
	sta f:RECORDS + r_box_w,x	; test the walls anew
nobody_becomes:
	rts

; object_become: object X is a new one of type A in the same place of the list and of the room; everything else as npc.tbl has it.
; The original's way to let something vanish (type 3) and, with some fields kept by the caller, of the script command <CNP.
; Any D, any DB. Keeps X. Changes A, Y, t_*, new_type.
object_become:
	cpx #0
	beq nobody_becomes
	phb
	phd
	pea .loword(^RECORDS * $0101)
	plb
	plb
	tay
	lda #LISTS
	tcd
	sty <new_type
	lda a:REC + r_shaking,x
	beq :+
	stz a:REC + r_shaking,x		; the new one shakes when it is hit itself, and is then not in the list a second time
	phx
	jsr shake_clean
	plx
:	lda a:REC + r_pic,x
	cmp #UNBORN_ROW
	bne :+
	lda #BORN_ALL			; its link in the chain goes with its old record
	sta a:.loword(born_first)
:	jsr hide_here
	lda a:REC + r_place,x
	bpl :+
	jsr unhit
	lda a:REC + r_go,x		; the row of the type that it was, an odd number, is not its row any more: it is the one with which rest_wake wakes it
	lsr a
	bcc :+				; ACT_BACK: it is out because it acts just now (object_acts)
	lda #1
	sta a:REC + r_go,x
:	lda a:REC + r_next,x		; what the list knows of it
	pha
	lda a:REC + r_prev,x
	pha
	lda a:REC + r_place,x
	pha
	jsr copy_template
	pla
	sta a:REC + r_place,x
	bpl :+
	jsr hit_resting
:	pla
	sta a:REC + r_prev,x
	pla
	sta a:REC + r_next,x
	; The walks' ways go past it as before; only the routine at the end of the one to it is another
	lda a:REC + r_place,x
	bmi @resting
	txy
	jsr awake_before
	lda a:REC + r_go,x
	cmp #ACT_WINDOW			; a step into another window reads e_act itself
	bcs :+
	lda a:REC + r_act,y
	sta a:REC + r_go,x
:	tyx
@resting:
	jsr find_pictures
	beq :+
	lda a:REC + r_prev,x
	tay
	jsr show_behind
:	LEAVE_LISTS
	rts

; step_sweep: the end of a step. In the game (SWEEPS_LATER, src/join/build.sh) many at once stay until the frame has been handed over: ends_due
; (src/weapons/drops.s) sweeps them before the next step. Who looks at the list until then sees that they are gone, as within the step. Leaves D = 0.
; Changes A, X, Y, t_1 to t_4.
	.ifdef SWEEPS_LATER
step_sweep:
	ldx dead_first
	beq list_sweep
	ldy #SWEEP_MANY
@dead_too:
	lda f:RECORDS + r_floor,x
	tax
	beq list_sweep
	dey
	bne @dead_too
	tya
	tcd
	rts
	.else
step_sweep	= list_sweep
	.endif

; list_sweep: takes the objects that are gone out of the list; only then others can have their records. Leaves D = 0. Changes A, X, Y, t_1 to t_4.
list_sweep:
	ldx dead_first
	bne @some
	lda #0
	tcd
	rts
@some:
	ENTER_LISTS
	jsr shake_clean
	ldx <dead_first
	lda <resting
	beq @one
	; Some rest, and each of those that go looks for its neighbours past them: 280 cycles and 17 for each that rests between. All links anew are 110 for
	; each that is awake. So a third of those may go one by one, the last one first: then only the first of a row has to look past anybody
	lda #MOST_OBJECTS
	sec
	sbc <free_count
	sbc <resting			; C = 1: there are never more
	sta <t_1
	pea 0
	ldy #SWEEP_MOST
@count:	phx
	dec <t_1
	dec <t_1
	dec <t_1
	bmi @many
	lda a:REC + r_floor,x
	tax
	beq @last
	dey
	bne @count
@many:	pla
	bne @many
	ldx <dead_first
@each:	lda a:REC + r_floor,x
	pha
	jsr leave_list
	plx
	bne @each
	jsr link_all
	bra @clean
@last:	plx				; from the last one to the first
	beq @clean
	jsr take_out
	bra @last
@one:
	lda a:REC + r_floor,x
	pha
	jsr take_out
	plx
	bne @one
@clean:	stz <dead_first
	pld
	plb
	lda #0
	tcd
	rts

SWEEP_MANY	= 6			; so many are 1,700 cycles: from there on the sweep waits until the frame has been handed over
SWEEP_MOST	= 24			; so many stand on the stack at most
; take_out: object X leaves the list and the walks, its record goes to the free ones. D and DB as in LISTS. Changes A, X, Y, t_1 to t_4.
take_out:
	jsr leave_list
	; The walks
	ldx <t_3
	ldy <t_4
	lda <resting
	bne @some_rest
	jmp set_link
@some_rest:
	lda a:REC + r_place,x
	bpl :+
	jsr awake_before
:	phx
	tyx
	lda a:REC + r_place,x
	bpl :+
	jsr awake_behind
:	txy
	plx
	jmp set_link
; leave_list: the same without the walks: their ways still lead through X, and the caller makes them anew. D and DB as in LISTS.
; Out: t_3, t_4 = who stood before it and behind it. Keeps X. Changes A, Y
leave_list:
	lda a:REC + r_place,x
	bpl :+
	dec <resting
	jsr unhit
:	lda a:REC + r_prev,x
	sta <t_3
	cpx <last_early
	bne :+
	sta <last_early
:	lda a:REC + r_next,x
	sta <t_4
	tay
	lda <t_3
	sta a:REC + r_prev,y
	tay
	lda <t_4
	sta a:REC + r_next,y
	; Free
	stz a:REC + r_next,x
	txa
	ldy <free_first
	bne @others_free
	sta <free_first
	bra @freed
@others_free:
	ldy <free_last
	sta a:REC + r_next,y
@freed:	sta <free_last
	inc <free_count
	rts
; link_all: the ways of the walks, all anew: 20 cycles for one that rests, 110 for one that is awake. D and DB as in LISTS. Changes A, X, Y, t_1, t_2
link_all:
	ldx #0				; X = the last one that is awake
	ldy a:REC + r_next
	beq @end
@one:	lda a:REC + r_place,y
	bmi @rests
	jsr set_link
	tyx
@rests:	lda a:REC + r_next,y
	tay
	bne @one
@end:	jmp set_link			; Y = 0

; object_of_event: X = handle of the first living object with event A, C = 0; none: X = 0, C = 1. This is how a script finds the object that it speaks
; of. Any D, any DB. Changes nothing else. 18 cycles for each one that is looked at.
object_of_event:
	phb
	phy
	pea .loword(^RECORDS * $0101)
	plb
	plb
	ldx #0
@next:	ldy a:REC + r_next,x		; X and Y in turn
	beq @none
	cmp a:REC + r_event,y
	beq @odd
	ldx a:REC + r_next,y
	beq @out
	cmp a:REC + r_event,x
	bne @next
@found:	ldy a:REC + r_type,x		; gone in this step, but still in the list
	bmi @next
	ply
	plb
	clc
	rts
@odd:	tyx
	bra @found
@none:	ldx #0
@out:	ply
	plb
	sec
	rts

; object_rest, object_wake: the walks leave object X out, or take it in again; its place in the order stays, and so does its picture
; (object_hide takes that away). Who rests and when is not decided here. Change A, Y, t_*, keep X.
object_rest:
	ENTER_LISTS
	lda a:REC + r_place,x
	bmi out_done
	jsr hit_resting
	bra out_of_ways
; The same for object_acts, for as long as its routine runs: no shot looks for it meanwhile, so its box and its field low stay as they are. With
; hit_resting its walls would be tested anew behind each step, and it could never come to rest on its floor (MODE_RESTS). Keeps X. Changes A, Y, t_1,
; t_2
.export object_out
object_out:
	ENTER_LISTS
	lda a:REC + r_place,x
	bmi out_known			; object_acts needs its field go
	stz a:REC + r_link,x		; not in rest_hits
out_of_ways:
	lda a:REC + r_place,x
	ora #OBJECT_RESTS
	sta a:REC + r_place,x
	inc <resting
	phx
	jsr awake_behind
	txy
	lda 1,s
	tax
	jsr awake_before
	jsr set_link
	plx
	stz a:REC + r_go,x		; free while it is out: rest.s keeps its row there, an odd number
out_done:
	LEAVE_LISTS
	rts
out_known:
	jsr seen
	bra out_done
object_wake:
	ENTER_LISTS
	lda a:REC + r_place,x
	bpl @done
	and #.loword(~OBJECT_RESTS)
	sta a:REC + r_place,x
	dec <resting
	jsr seen
	jsr unhit
	jsr link_known
@done:
	LEAVE_LISTS
	rts

; object_woken: the same for many in one step (rest.s): X is awake, but the walks' ways still lead past it. Behind all of them comes relink_woken, or
; link_woken for each. DB, D as in LISTS. Keeps X. Changes A, Y.
.export object_woken, relink_woken, link_woken, wake_all, unhit
object_woken:
	lda a:REC + r_place,x
	and #.loword(~OBJECT_RESTS)
	sta a:REC + r_place,x
	dec <resting
	jsr seen
	jsr unhit
	stz a:REC + r_page,x		; relink_woken knows it by that: no way leads to a page 0
	rts

; relink_woken: the walks' ways to and from all that object_woken has woken, in one pass through the list: 26 cycles for each object, and 90 for each
; way that is made anew. link_woken looks for the one before it past all that rest between them, and costs as much for each one. DB, D as in LISTS.
; Changes A, X, Y, t_1, t_2.
relink_woken:
	ldx #0				; X = the last one that is awake
	ldy a:REC + r_next
	beq @end
@one:	lda a:REC + r_place,y
	bmi @rests
	lda a:REC + r_page,x
	beq @way
	lda a:REC + r_page,y
	bne @there
@way:	jsr set_link
@there:	tyx
@rests:	lda a:REC + r_next,y
	tay
	bne @one
@end:	lda a:REC + r_page,x
	bne :+
	ldy #0
	jsr set_link
:	rts

; wake_all: every object that rests by the table (rest.s: its go is odd) is awake again. In one pass through the list: 165 cycles for each of them, 26
; for each other object. DB, D as in LISTS. Changes A, X, Y, t_1 to t_3.
wake_all:
	ldx #0				; X = the last one that is awake
	stz <t_3			; not 0: it was woken here, so its way on is not there yet
	ldy a:REC + r_next
	beq @end
@one:	lda a:REC + r_place,y
	bmi @rests
	lda <t_3
	beq @there
	stz <t_3
	jsr set_link
@there:	tyx
@next:	lda a:REC + r_next,y
	tay
	bne @one
@end:	lda <t_3			; the last one's way leads to the end
	beq :+
	ldy #0
	jsr set_link
:	; Who still rests, and can be hit
	ldx <rest_hits
	beq @done
	stz <rest_hits
	lda <resting
	beq @done
@hit:	lda a:REC + r_low,x		; rest_hits goes on in r_low of each
	pha
	lda a:REC + r_place,x
	bpl :+
	jsr hit_resting
:	plx
	bne @hit
@done:	rts
@rests:	lda a:REC + r_go,y
	bpl :+
	phx
	tyx
	jsr seen
	txy
	plx
	lda a:REC + r_go,y
:	lsr a
	bcc @next			; for another reason
	lda a:REC + r_place,y
	and #.loword(~OBJECT_RESTS)
	sta a:REC + r_place,y
	dec <resting
	jsr set_link
	sty <t_3
	bra @there

; hit_resting: object X rests now. If a shot can hit it, the weapons have to find it: it comes into the chain rest_hits, which leads on through its
; field low. That is free, but its box may count on what stood there. Back leads its field page, and link says that it is in the chain: no walk uses
; them while it rests. DB, D as in LISTS. Keeps X. Changes A, Y.
hit_resting:
	stz a:REC + r_link,x
	lda a:REC + r_bits,x
	and #BIT_SHOOTABLE | BIT_STOPS_SHOTS
	beq @done
	inc a:REC + r_link,x
	stz a:REC + r_page,x		; the first one
	ldy <rest_hits
	tya
	sta a:REC + r_low,x
	beq :+
	txa
	sta a:REC + r_page,y
:	stx <rest_hits
	lda a:REC + r_mode,x
	beq @done
	stz a:REC + r_box_w,x		; test again
@done:	rts
; unhit: object X is not in rest_hits any more; it need not have been, but it rested. DB, D as in LISTS. Keeps X. Changes A, Y.
unhit:
	lda a:REC + r_link,x
	beq @done
	lda a:REC + r_low,x
	ldy a:REC + r_page,x
	beq @first
	sta a:REC + r_low,y
	bra :+
@first:	sta <rest_hits
:	tay
	beq @done
	lda a:REC + r_page,x
	sta a:REC + r_page,y
@done:	rts

; ---- The chain of what is drawn: every object whose sprite has pictures in this room, in the order of the list, what comes later in front.
; Record 0 is its beginning. The drawing goes along e_draw; e_behind leads back, so that an object finds the link that holds its own flags.
; show.inc has what an object's routine says to it. ----

; show_behind: object X comes into the chain, behind the last one that is in it from object Y backwards. Only one that is not in it yet; DB, D
; as in LISTS. Keeps X. Changes A, Y. 77 cycles when Y is in it.
show_behind:
	lda a:REC + r_behind,y
	cmp #NOT_DRAWN
	bne @here
	lda a:REC + r_prev,y
	tay
	bra show_behind
@here:
	lda a:REC + r_draw,y		; the link to the next one keeps that one's flags
	sta a:REC + r_draw,x
	txa
	sta a:REC + r_draw,y
	tya
	sta a:REC + r_behind,x
	lda a:REC + r_draw,x
	and #CHAIN_HANDLE
	tay
	txa
	sta a:REC + r_behind,y
	rts

; seen: object X comes back into the chain if it is one of those that rest.s has taken out because they rest far from the screen. Whoever wakes one,
; or asks whether it is drawn, comes here first. 13 cycles with the call when it is not. Keeps X. Changes A, Y.
; For all that are awake the field go is a row of acts, below REST_UNSEEN.
.assert ACT_BACK < REST_UNSEEN .and 2 * ACT_HALF + 2 * ACT_WINDOW < REST_UNSEEN, error, "REST_UNSEEN is a row of acts, too"
seen:
	lda a:REC + r_go,x
	bpl :+
	and #.loword(~REST_UNSEEN)
	sta a:REC + r_go,x
	lda a:REC + r_prev,x
	tay
	jmp show_behind
:	rts

; hide_here: object X leaves it, if it is there. Keeps X. Changes A, Y, t_1. 72 cycles.
hide_here:
	lda a:REC + r_go,x
	bmi @unseen
	lda a:REC + r_behind,x
	cmp #NOT_DRAWN
	beq @done
	tay
	sta <t_1
	lda #NOT_DRAWN
	sta a:REC + r_behind,x
	lda a:REC + r_draw,x
	sta a:REC + r_draw,y
	and #CHAIN_HANDLE
	tay
	lda <t_1
	sta a:REC + r_behind,y
@done:	rts
@unseen:				; it is out already, and now for good
	and #.loword(~REST_UNSEEN)
	sta a:REC + r_go,x
	rts

; object_hide, object_show: X = an object that nobody sees from now on, or that is seen again. Hidden it costs the drawing nothing. For objects
; without a sprite here nothing happens. Keep X. Change A, Y, t_1.
object_hide:
	ENTER_LISTS
	jsr hide_here
	LEAVE_LISTS
	rts
object_show:
	ENTER_LISTS
	jsr seen
	lda a:REC + r_behind,x
	cmp #NOT_DRAWN
	bne @done
	lda a:REC + r_pics,x
	beq @done
	lda a:REC + r_prev,x
	tay
	jsr show_behind
@done:	LEAVE_LISTS
	rts

; shake_shows: object X shakes, A steps are left: 1 pixel to the left or to the right, 2 steps each; 0: no more. DB, D as in LISTS. Keeps X.
; Changes A, Y, t_1.
shake_shows:
	lsr a
	beq @still			; 1 is left too, as in the original
	lsr a
	lda #CHAIN_CLOSER | HIT_LEFT
	bcc @set
	lda #CHAIN_CLOSER | HIT_RIGHT
	bra @set
@still:	bcc @set			; A = 0
	lda #CHAIN_CLOSER | HIT_LEFT
@set:	sta <t_1
	ldy a:REC + r_behind,x
	lda a:REC + r_draw,y
	and #.loword(~HIT)
	ora <t_1
	bit #HOLD_ACROSS | HOLD_DOWN | HIT | IS_BEHIND
	bne :+
	and #CHAIN_HANDLE		; an ordinary object again
:	sta a:REC + r_draw,y
	rts

; void_boxes: tiles have changed, so objects have to test their walls again. An object asks for tiles from 24 pixels before its middle to 24 behind
; it, so a box knows those within that distance and no others.
; In:      DB = 0; any D. boxes_void: 0 nothing has changed (allowed only while the room's water moves; the callers ask first),
;          BOXES_ALL all boxes are void, BOXES_TOLD rest_wake has told them already; else void_left, void_right, void_top and
;          void_bottom say where the changed tiles are, in the units of the boxes. The water counts as well: moved too far, it voids all
; Out:     boxes_void = 0
; Changes: A, X, Y, t_1 to t_8, h_count (with RESTING); level_near and level_was when all boxes are void
KNOWS_BEFORE	= 24 * MID
KNOWS_BEHIND	= 40 * MID		; a tile's place is its number * 16 pixels, and it is 16 wide
WAKES_NEAR	= 48 * MID		; an object that rests with its middle so near to a changed tile's place wakes: its walls may be others now
void_boxes:
	lda water_moves
	beq @which
	lda water_y + 1			; the boxes hold while the level is near to where it was when they were made
	sec
	sbc level_was
	clc
	adc #LEVEL_HOLDS
	cmp #2 * LEVEL_HOLDS + 1
	bcs @all
	lda boxes_void
	bne @which
	rts
@told:	stz boxes_void			; rest_wake has told them, and nothing has changed since
	rts
@all:	lda #BOXES_ALL
	sta boxes_void
@which:	lda boxes_void
	cmp #BOXES_TOLD
	beq @told
	cmp #BOXES_ALL
	bne @near_only
	; all of them
	stz level_near
	lda water_y + 1
	sta level_was
	ENTER_LISTS
	ldx #0
	bra @more
@forget:
	lda a:REC + r_type,x
	bmi @more
	stz a:REC + r_box_w,x
@more:	lda a:REC + r_next,x
	tax
	bne @forget
	jmp @clean
@near_only:
	ENTER_LISTS
	; A box is one of them when its first x is no more than t_1 = the changed tiles' last x that it knows of, and its last one not before their first:
	; box_w > t_1 - box_x - t_2 - 1. The same for y. 45 cycles for an object that is elsewhere in x: there t_1 is less by t_2 + 1 from the beginning
	lda <void_right
	sec
	sbc <void_left
	clc
	adc #KNOWS_BEFORE - 1 + KNOWS_BEHIND
	sta <t_2
	lda <void_left
	sec
	sbc #KNOWS_BEHIND + 1
	sta <t_1
	lda <void_bottom
	clc
	adc #KNOWS_BEFORE - 1
	sta <t_3
	sec
	sbc <void_top
	clc
	adc #KNOWS_BEHIND
	sta <t_4
	.ifdef RESTING
	; Who rests near them is awake again: middle of the object within t_5 + t_6 across, t_7 + t_8 down
	lda <void_left
	sec
	sbc #WAKES_NEAR
	sta <t_5
	lda <void_right
	clc
	adc #WAKES_NEAR
	sec
	sbc <t_5
	sta <t_6
	lda <void_top
	sec
	sbc #WAKES_NEAR
	sta <t_7
	lda <void_bottom
	clc
	adc #WAKES_NEAR
	sec
	sbc <t_7
	sta <t_8
	stz <h_count			; how many woke
	.endif
	ldx #0
@next:	sec
@again:	lda a:REC + r_next,x		; C = 1
	tax
	beq @done
	lda <t_1
	sbc a:REC + r_box_x,x
	bmi @begins
	cmp a:REC + r_box_w,x
	bcs @elsewhere
	bra @down_too
@begins:	sec
	adc <t_2
	bmi @next
@down_too:
	lda a:REC + r_mode,x		; with a mode the height is another one: such boxes are few, and testing again is never wrong
	bne @box_off
	lda <t_3			; the same in y
	sec
	sbc a:REC + r_box_y,x
	bmi @next
	clc
	sbc <t_4
	bmi @box_off
	cmp a:REC + r_box_h,x
	bcs @next
@box_off:
	lda a:REC + r_type,x
	bmi @next
	stz a:REC + r_box_w,x
	.ifndef RESTING
	bra @next
@elsewhere = @again
	.else
@rests:	lda a:REC + r_place,x
	bpl @next
	lda a:REC + r_x + 1,x		; does it rest where a tile beside it has changed?
	sec
	sbc <t_5
	cmp <t_6
	bcs @next
	lda a:REC + r_y + 1,x
	sec
	sbc <t_7
	cmp <t_8
	bcs @next
	lda a:REC + r_go,x
	lsr a
	bcc @next			; it rests for another reason than the table's (wake_all)
	jsr object_woken
	inc <h_count
	bra @next
@elsewhere:				; an object that rests with a mode has no box (hit_resting)
	lda a:REC + r_box_w,x
	bne @again
	lda a:REC + r_type,x
	bpl @rests
	bra @again
	.endif
@done:	.ifdef RESTING
	lda <h_count
	beq :+
	jsr relink_woken
:	.endif
@clean:	LEAVE_LISTS
	stz boxes_void
	rts
