; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The loader: sends the pictures that come and go in the rooms whose pictures do not all fit into sprite memory at once.
;
; Everything has its own place (places.py), so nothing is ever looked for in sprite memory. Two kinds of things come and go:
;   near sprites	all pictures of a sprite, loaded before an object that needs it comes near the screen. `scan` looks at an eighth of the objects in each
;			frame, and sprites_look sends what is missing with what is left of the vertical blank. In the game (SPARE_WORK) the look runs behind the finished
;			frame (sprites_scan) and the next frame sends what it found; in the build with 50 steps, to compare with the original, sprites_look does both.
;   slots		room for one picture of one object. The drawing calls sprite_service when such an object has another picture and is on the screen: the
;			new picture goes into the same packet as the sprite table, so it is not late at all when there is room. Else the object keeps the old one
;			and waits in a row; sprites_send serves the row first, the oldest wish before all others.
; An object without a change costs nothing here. A slot is only taken away when its place is needed and its owner cannot be seen. A near sprite goes when
; a look at all objects found nobody who needs it: in the next 4 frames they let go of it, a quarter each (drop, let_go). More objects of a kind than slots:
; all pictures of the kind are loaded instead, as a near sprite. When there are fewer again, those that can be seen let go together, behind the last quarter:
; in the next frame they all get their slots, so none of them is missing in a picture.
;
; What a packet sends is there for the sprites of the same packet. So nothing may be sent over a picture that was drawn before in this frame: when somebody
; who can be seen loses its place, the loading begins in the next frame, before the objects are drawn (load_later).
;
; The parts of a boss (src/bosses) are not in the list of the objects. Their drawing asks sprites_part itself, in each frame until the part has what it wants:
; their handles begin at PARTS, the word of theirs that is r_pics in an object says what they look like, so nothing here writes to it, and in place of r_behind and
; r_parent they have part_shows and part_row.
;
; How a call goes: an object that has another picture lands at a door (loop.inc, `asleep`) -> sprite_service -> serve: is its near sprite there? Else: has it a slot, or
; can it have one (clear_way)? -> mine: is the picture in the slot? Else send_picture; and when the packet is full, wait.
;
; SA-1, A16, X16. The far routines: D = DRAW_D, any DB unless it says something else; they leave both as they were. Inside: D = $3000, DB = $40, and
; the scratch page (M_VAR, below) is lost in every call but for what a head says. A, X, Y are lost unless a line says otherwise.
;
; The drawing's working page: the part of $3000 that everybody may use inside one call, $30C0 to $30FF. It is full. The names are given below (M_VAR);
; turns.s and weapon.s give the same places names of their own. What one file calls in another in the middle of its work leaves them alone: turn_way,
; turn_hold, turn_clear and turn_lose change nothing here, send_first and send_list only m_end; cells.s sets m_list and m_place for send_first.
; Whoever wants a word looks here whether it is free. The words with nothing beside them belong to this file alone. cuts.s has names of its own for the
; whole part (C_VAR) while cuts_after runs, which the frame calls and nothing here does.
;	$30..	here		turns.s			weapon.s
;	C0	m_sprite
;	C2	m_object	m_object
;	C4	m_row					w_last, w_star, fly_cells
;	C6	m_uses		m_key			w_found, fly_cells + 2
;	C8	m_slot		m_group			w_lack, fly_cells + 4
;	CA	m_list		m_list			w_its, fly_index_4
;	CC	m_place		m_place			w_at, fly_last
;	CE	m_end					w_own
;	D0	m_way		m_best			w_from, fly_high
;	D2	m_word		m_part			w_source, w_none, fly_high + 2
;	D4	m_bits		m_old			w_size, w_bursts, fly_high + 4
;	D6	m_drop		m_drop
;	DA	m_door
;	DE	m_needs
;	E2	m_queue_at
;	E4	m_queue_end
;	E6	m_count		m_count			w_add, fly_low
;	E8	m_base		m_base			w_missing, fly_low + 2
;	EA	m_line		m_line			w_rest, w_shown, fly_low + 4
;	EC	m_x		m_cell			w_code, fly_index_0
;	EE	m_y		m_end_cell		w_picture, fly_index_2
;	F0	m_todo
;	F4	m_patient
;	F6	m_spare
;	F8	m_first		m_force
;	FA	m_same		m_lines
;	FC	m_any		m_oldest
;	FE	m_twin		m_ways
.include "draw.inc"
.include "slots.inc"
.p816
.import ROOM_LOADS : far, ROOM_TURNS : far, ROOM_NEEDS : far
.import up_left, up_next, pkt_base
.import cells_begin, cells_room, cuts_room
.ifdef SPARE_WORK
.import turn_early
.endif
.import turn_begin, turn_room, turn_clear, turn_way, turn_hold
.import boss_there, boss_comes : far	; 2 * the number of the room's boss; his sprites that come and go (src/bosses/make_looks.py)
.export send_list, send_first, loads_now : far, load_later : far, slots_used : far
.exportzp m_object, m_list, m_place, m_slot, m_count, m_base, m_line, m_row, m_uses, m_end, m_way, m_word, m_bits, m_x, m_y, m_same, m_any, m_twin, m_first, m_drop
.export leave : far
.ifdef SPARE_WORK
.export sprites_scan : far
.import scan_camera : far			; src/join/draw.s
.endif
.export sprites_kept : far, sprite_service : far, sprites_part : far, sprites_spare : far, sprites_room : far, sprites_send, sprites_look, sprites_busy, room_waits : far
.export sprites_next : far, sprites_ready : far, sprites_there : far

PAGE		= $3000			; D of everything inside
OBJ		= .loword(RECORDS)
LOADS		= ^ROOM_LOADS << 16	; bank of all tables but those of turns.s
JOB_COST	= 88			; as in platform.inc
JOB_BYTES	= 8
JOBS_LEFT	= 3			; jobs that those get who come after the sprites
LIST_END	= $0300 - JOBS_LEFT * JOB_BYTES
r_type		= 80			; as in record.inc
r_behind	= 102
r_state		= 42
NOT_DRAWN	= 2
PARTS		= $F000			; the boss's part 0, as a handle: $41:3000
LAST_PART	= PARTS + 19 * $80	; BOSS_PARTS of src/bosses/bosses.inc is 20
part_shows	= r_behind		; SD_* of the sprite for which it has a slot, 0 = none
COMES_BANK	= ^boss_comes << 16
part_row	= 88			; r_parent: its row of COMES_* (src/bosses/drawing.inc) that is in the slot, 0 = it has to ask
ROW_LENT	= 1			; ... or this: the picture is in another part's slot. picture.s takes the answer from that part as long as it has the same (src/bosses/drawing.inc has the same number)
WAYS_BITS	= 14			; only slots 1 to 13 give way
WAYS_ASKED	= $8000			; in ways_served: every owner of such a slot asks in this frame, so a slot without its bit may get another picture
WAYS_LENT	= $4000			; ... somebody showed the picture of another one's slot
AHEAD		= 120			; a near sprite is loaded when its object's middle is so close to the screen. tools/art/fit.py counts with 128
DARK_MOST	= 40			; no room has to wait longer than 11 frames
AHEAD_MANY	= 16			; so close to the screen the copies of a kind are counted, for LOADS_MANY
ROUND		= 4			; 8 * so many objects are looked at in each frame
STILL_SHOWN	= $8000			; in load_later
LET_SEEN	= 8			; so many that can be seen let go together: more than any `many` of places.txt
CLOCK_GOES	= 3			; the third mark of sh_clock (src/main/clock.inc): 115,400 cycles
GOES_BUSY	= 145000 / 16		; the same limit for the frame before (clear_way)
sh_clock	= $003136		; as in platform.inc: how many marks of its time this frame has passed
sh_busy		= $003120		; ... and what the last frame took, in units of 16 cycles
; src/join/agree.s and agree_platform.s hold these numbers against their owners': the build stops when they differ
.export slots_say_job : far = JOB_COST * 256 + JOB_BYTES, slots_say_list : far = LIST_END + JOBS_LEFT * JOB_BYTES, slots_say_left : far = JOBS_LEFT
.export slots_say_clock : far = sh_clock, slots_say_busy : far = sh_busy
.export slots_say_fields : far = r_type * 65536 + r_behind * 256 + r_state, slots_say_row : far = part_row, slots_say_parts : far = PARTS, slots_say_last : far = LAST_PART
.export slots_say_lent : far = ROW_LENT
LET_GO		= 8			; ... and 8 * so many let go of a sprite that is not needed any more: 4 frames for all. With 8 frames a sprite of Hell3 comes 4 frames late

; ---- Kept from frame to frame, bank $40
.segment "SPRITEKEPT" : far
sprites_kept:	.res SLOTS_KEPT		; slot_owner, slot_shown, slot_row, slot_sprite
queue:		.res 2 * SLOTS_MOST	; objects that wait for a picture, the oldest first
sprites_waiting: .res 2			; 2 * how many
slots_used:
used:		.res 6			; slots with an owner: a bit each. The two highest are no slots: LENT_LOW, LENT_HIGH (slots.inc)
sprites_there:	.res 4			; near sprites whose place is theirs
sprites_ready:	.res 4			; ... and that are complete
sprites_wanted:	.res 4			; ... that the last look at all objects found necessary
dropping:	.res 4			; ... that are complete and not necessary: object after object lets them go, then their places are free
let_at:		.res 2			; next object that lets go; $8000 = all have done it
let_seen:	.res 2			; 2 * how many can be seen and have slots: they go last
let_list:	.res 2 * LET_SEEN
room_waits:	.res 2			; so many times in a row sprites_busy said yes
sprites_next:
next:		.res 4			; the same for the look that goes on. The pool's things say here what they need (src/pools/draw.s)
sprites_asked:	.res 4			; an object on the screen has none of its pictures: these come first
many_count:	.res 16			; how many of each kind in LOADS_MANY this look has found near so far. Eight kinds have room. A ninth, the gunfish of room 56, counts in scan_at:
					; that does no harm, because `scan` writes scan_at anew and never more than three of them are near. A tenth would destroy load_item
scan_at:	.res 2			; next object to look at; bit 15: the room has just begun
load_item:	.res 2			; near sprite that is on its way: 2 * number, $FFFF = none
load_at:	.res 2			; ... its next job (in LOADS)
load_end:	.res 2			; ... and the end of its jobs
load_later:	.res 2			; not 0: not in this frame. STILL_SHOWN: nor may a slot be given away
part_of:	.res 2			; a picture that takes several frames: its list, its slot, the next part
part_slot:	.res 2			; 2 * number
part_next:	.res 2
shared_at:	.res 2			; where sprites_send is in LOADS_SHARED: it looks at one of these slots in each frame
leave:		.res 2			; bytes of the vertical blank for those who come later
sprites_drops:	.res 2			; counts: calls of `drop`,
sprites_lost:	.res 2			; ... and how often a type asked that places.txt does not name for the sprite
hides:		.res 4			; near sprites that may not come now: LOADS_HIDES while the boss is near the screen, else 0
ways_served:	.res 2			; the slots that give way (GIVES_WAY), when more objects want one than there are. Bits 1 to 13: this slot has been shown or sent
					; in this frame, so its picture stays. WAYS_ASKED, WAYS_LENT. 0 = each has its own
ways_count:	.res 2			; 2 * so many objects in the list: in the next frame all of them ask again
ways_list:	.res 2 * WAYS_MOST
ways_twin:	.res 2			; the next frame begins with giving this slot (2 * number)
ways_to:	.res 2			; ... to this object, because another slot has the same sprite and none has this one's
urgent:		.res 2			; not 0: load sends only what somebody on the screen asks for; NOW: in the middle of the drawing
loads_now:	.res LOADS_BYTES	; LOADS_*; LOADS_LINES is 0 in a room without traffic
KEPT_END:

; ---- Direct page: the part of $3000 that everybody may use inside one call. The table at the head of this file says who else has a name for each word
M_AT .set $C0
; M_VAR: the next bytes of the scratch page get this name
.macro M_VAR name, size
	name = M_AT
	M_AT .set M_AT + size
.endmacro
M_VAR m_sprite, 2			; SD_* of the object
M_VAR m_object, 2			; its handle. From $8000 on it is no object: a part of a boss (PARTS), or $FFFF = nobody, a near sprite is to be loaded (start_one)
M_VAR m_row, 2				; its row in the table, + 2 to the left
M_VAR m_uses, 2				; where the search is in the list of the slots that it may take (SD_USES)
M_VAR m_slot, 2				; 2 * number
M_VAR m_list, 2				; LIST_* of the picture that it wants
M_VAR m_place, 2			; VRAM: what send_first and send_list add to the places in a list
M_VAR m_end, 2				; send_these: up_next behind the list's jobs
M_VAR m_way, 2				; clear_way: IN_WAY_* of what is wanted
M_VAR m_word, 2				; ... which word of the slots' bits, * 2. Elsewhere: a word for a moment
M_VAR m_bits, 2				; ... what is left of that word
M_VAR m_drop, 4				; near sprites that are going, a bit each (drop, let_go)
M_VAR m_door, 4				; pointer to the words in front of a table, with the bank of the room's pictures
M_VAR m_needs, 4			; pointer to LOADS_NEEDS, a byte for each type of object (scan)
M_VAR m_queue_at, 2			; sprites_send: where it is in the row of those that wait, and its end
M_VAR m_queue_end, 2
M_VAR m_count, 2			; how many are still to come, in several loops
M_VAR m_base, 2				; X while the eight objects from there on are looked at
M_VAR m_line, 2				; `needs`: the line of LOADS_LINES. let_go: a type of object
M_VAR m_x, 2				; IS_NEAR: the object's place, + AHEAD
M_VAR m_y, 2
M_VAR m_todo, 4				; near sprites from which start_one chooses, a bit each
M_VAR m_patient, 2			; not 0: nobody on the screen waits for the place
M_VAR m_spare, 2			; not 0: sprites_spare asks
M_VAR m_first, 2			; where the list begins of the slots that it may take
M_VAR m_same, 2				; ways_share: 2 * the number of a slot with a picture of the same sprite; 0 = none, no slot like that has the number 0
M_VAR m_any, 2				; ... with any picture
M_VAR m_twin, 2				; ... with a sprite that another one has, too
.assert LET_GO > ROUND, error, "a sprite has to be gone before the round ends in which the next ones may follow"
.assert M_AT <= $100, error, "the scratch page"

; From half (quarter) pixels to pixels, with the sign
.macro TO_PIXELS
	.repeat UNIT_SHIFT - 8
	cmp #$8000
	ror
	.endrepeat
.endmacro
; X = 2 * a slot's number -> X = the place of its SLOT_* in LOADS. Carry is clear afterwards. Changes A
.macro SLOT_LINE
	txa
	asl
	asl
	asl
	adc a:.loword(loads_now) + LOADS_SLOTS	; carry is clear
	tax
.endmacro
; Is object Y so close to the screen that its near sprites are loaded? Then m_x, m_y = its place on the screen + AHEAD; else on to `far`. Keeps X, Y
.macro IS_NEAR far
	lda a:OBJ + r_x + 1,y
	sec
	sbc f:DRAW_D + draw_cam_x
	TO_PIXELS
	clc
	adc #AHEAD - LEFT
	cmp #SCREEN_W + 2 * AHEAD
	bcs far
	sta <m_x
	lda a:OBJ + r_y + 1,y
	sbc f:DRAW_D + draw_cam_y
	TO_PIXELS
	clc
	adc #AHEAD - UP
	cmp #SCREEN_H + 2 * AHEAD
	bcs far
	sta <m_y
.endmacro
; A = SD_* of object Y's sprite, and Z: 0 = it is always there and the loader has nothing to do with it. m_door + 2 has to be the bank of the pictures
.macro SPRITE_OF
	lda a:OBJ + r_pics,y
	sec
	sbc #4
	sta <m_door
	lda [<m_door]
.endmacro

.segment "SPRITECODE"
.a16
.i16

; ================================================================ an object needs a picture

; sprite_service: an object that is on the screen or near it wants a picture that comes and goes: it stands at a door (loop.inc, `asleep`).
; In:      Y = the object, A = SD_* of its sprite (it stands 4 bytes in front of the sprite's table). DB = $40.
; Out:     carry clear: r_pic (and r_tile) is what can be drawn now, the new picture or the one before; r_pics too when all pictures of the sprite are there.
;          Carry set: there is nothing to draw in this frame.
; Changes: A, X, the scratch page. What is sent goes into the packet of this frame.
; Keeps:   Y. D is DRAW_D afterwards.
sprite_service:
	tax
	lda #PAGE
	tcd
	jsr serve
	ldy <m_object
	lda #DRAW_D
	tcd
	rtl

; sprites_part: a part of a boss is on the screen and wants a picture that comes and goes (src/bosses/picture.s).
; In:      Y = its handle, r_pic = its COMES_* in the bosses' tables. D = $3000, any DB.
; Out:     carry clear: r_pic and r_tile are what can be drawn; set: nothing. part_shows = its sprite when it draws from a slot.
;          part_row = the COMES_* when its slot has the picture: then it need not ask again before it wants another one; ROW_LENT when another part's slot has it:
;          then that part's answer is this one's, too. 0: it asks again in the next frame, as a near sprite's part does each time, because let_go does not see it.
; Changes: A, X, Y, the scratch page.
sprites_part:
	stz <m_spare
; part_asks: the same for sprites_spare, which has set m_spare: in, out and changes as there
part_asks:
	phb
	pea $4040
	plb
	plb
	sty <m_object
	ldx a:OBJ + r_pic,y
	phx
	lda f:COMES_BANK + COMES_ROW,x
	sta <m_row
	lda f:COMES_BANK + COMES_SPRITE,x
	sta <m_sprite
	tax
	lda a:.loword(loads_now) + LOADS_BANK
	sta <m_door + 2
	lda #0
	sta a:OBJ + part_shows,y
	sta a:OBJ + part_row,y
	jsr serve_row
	ldy <m_object
	bcs @no
	lda a:OBJ + r_tile,y
	bmi @drawn			; a near sprite
	lda <m_sprite			; also for one that shows the picture of another one: takes_over
	sta a:OBJ + part_shows,y
	ldx <m_slot
	tya
	cmp a:.loword(slot_owner),x
	bne @lent			; all copies show the picture of another one
	lda a:.loword(slot_shown),x
	cmp <m_list
	bne @drawn			; it waits
	lda 1,s
	sta a:OBJ + part_row,y
@drawn:
	clc
@no:
	plx
	plb
	rtl
@lent:	lda #ROW_LENT
	sta a:OBJ + part_row,y
	bra @drawn

; serve_nothing: a frame beyond the end of its table: a row that draws nothing
serve_nothing:
	lda #NO_ROW
	sta a:OBJ + r_pic,y
	sec
	rts

; serve: the same as sprite_service, from inside: a new picture for an object, also for one of those that wait (sprites_send).
; In:      X = SD_*, Y = the object. Out: the carry as there. Changes: A, X, Y, all but m_object of the scratch page.
serve:
	stx <m_sprite
	sty <m_object
	lda a:OBJ + r_frame,y
	cmp f:LOADS + SD_FRAMES,x
	bcs serve_nothing
	asl
	asl
	ldx a:OBJ + r_dir,y
	dex				; 1 is left, everything else right, as in the original
	bne :+
	inc
	inc
:
	sta <m_row
	ldx <m_sprite
; serve_row: the same with m_sprite, m_object and m_row already there (a boss's part, whose frame needs no look). In: X = m_sprite, Y = m_object
serve_row:
	lda f:LOADS + SD_NEAR,x
	and a:.loword(sprites_ready)
	bne @whole
	lda f:LOADS + SD_NEAR + 2,x
	and a:.loword(sprites_ready) + 2
	bne @whole
	lda f:LOADS + SD_SLOT,x
	bne @slot
@ask:	; A near sprite that is not there yet: now it comes before the others
	lda f:LOADS + SD_NEAR,x
	and a:.loword(hides)
	bne @nothing			; not beside the boss
	lda f:LOADS + SD_NEAR + 2,x
	and a:.loword(hides) + 2
	bne @nothing
	lda f:LOADS + SD_NEAR,x
	and a:.loword(dropping)
	bne @stay
	lda f:LOADS + SD_NEAR + 2,x
	and a:.loword(dropping) + 2
	bne @stay_2
	lda f:LOADS + SD_NEAR,x
	beq :+
	tsb a:.loword(sprites_asked)
	bne @nothing
	bra @now
:
	lda f:LOADS + SD_NEAR + 2,x
	beq @nothing
	tsb a:.loword(sprites_asked) + 2
	bne @nothing
@now:	; the first one that asks: perhaps it comes in this very frame
	jsr load_now
	bcs @nothing
	bra @whole
@stay:	; it was about to go
	trb a:.loword(dropping)
	tsb a:.loword(sprites_ready)
	bra @whole
@stay_2:
	trb a:.loword(dropping) + 2
	tsb a:.loword(sprites_ready) + 2
@whole:	; from now on the object finds its pictures by itself
	lda f:LOADS + SD_WHOLE,x
	cpy #PARTS
	bcs :+
	sta a:OBJ + r_pics,y
:
	clc
	adc <m_row
	sta a:OBJ + r_pic,y
	lda #WHOLE			; so that drop finds it
	sta a:OBJ + r_tile,y
	rts				; carry is clear
@nothing:
	sec
	rts
@slot:
	cpy #PARTS
	bcs @stranger			; it is on the screen, and no list knows it
	jsr is_visible
	bcs @nothing
	lda a:.loword(dropping)
	ora a:.loword(dropping) + 2
	bne @going
@type:	; the slots that an object of this type may take
	lda f:LOADS + SD_USES,x
	bmi @lost
	cmp a:OBJ + r_type,y
	beq @slots
	inx
	inx
	inx
	inx
	bra @type
@slots:
	lda f:LOADS + SD_USES + 2,x
	sta <m_uses
	sta <m_first
	tax
@own:	; has it one already?
	lda f:LOADS,x
	bmi @try
	phx
	tax
	tya
	cmp a:.loword(slot_owner),x
	beq @found
	plx
	inx
	inx
	bra @own
@going:	; Others can still be seen with its near sprite, which is about to go: it stays, for this one too
	lda f:LOADS + SD_NEAR,x
	and a:.loword(dropping)
	bne @stay
	lda f:LOADS + SD_NEAR + 2,x
	and a:.loword(dropping) + 2
	bne @stay_2
	bra @type
@lost:	; nobody said that a type like this shows the sprite: all slots that anyone may take for it, which stand behind the mark
	inc a:.loword(sprites_lost)
	bra @slots
@stranger:
	lda f:LOADS + SD_USES,x
	bmi @slots
	inx
	inx
	inx
	inx
	bra @stranger
@found:
	pla
	stx <m_slot
	jmp its_own

@none:	; A turning picture lies in its place and is shown in this frame, and in the next one it would be drawn first again: so the place is kept for him
	jsr turn_hold
	; Too many of them: all its pictures, if it is a kind for which that is planned. Not when the slots are only refused in this frame (clear_way)
	ldx <m_first
	lda f:LOADS,x
	tax
	SLOT_LINE
	lda f:LOADS + SLOT_SHARED,x
	ldx <m_sprite
	ldy <m_object			; is_needed has changed it
	cmp #GIVES_WAY
	beq @gives_way
	lda a:.loword(load_later)
	bmi :+
	jmp @ask
:
	sec
	rts
@gives_way:
	lda a:.loword(load_later)
	bmi @to_ways
	jsr @ask
	bcs @to_ways
	rts
@to_ways:
	jmp ways_share
@try:	; no: take the first one of the list that can be had: free, or its owner cannot be seen, and nothing that is still shown lies in its place
	ldx <m_uses
	lda f:LOADS,x
	bmi @none
	inx
	inx
	stx <m_uses
	tax
	stx <m_slot
	lda a:.loword(slot_owner),x
	beq @free
	jsr is_needed
	bcc @free
	SLOT_LINE
	lda f:LOADS + SLOT_SHARED,x
	dec				; 1: all copies show the same
	bne @try
	cpy <m_object			; Y = its owner. Parts of a boss may take it from each other: from one that is still to be drawn, or that has it as a spare
	bcc @takes
	lda a:OBJ + part_row,y
	lsr a
	bcs @takes
@shares:
	; All copies show the picture of the first one
	ldx <m_slot
	lda a:.loword(slot_shown),x
	beq @nothing_yet
	lda a:.loword(slot_row),x
	ldy <m_object
	sta a:OBJ + r_pic,y
	jmp set_tile
@nothing_yet:
	sec
	rts
@takes:	jsr takes_over
	bcs @shares
	bra mine
@free:
	ldx <m_slot
	SLOT_LINE
	txa
	clc
	adc #SLOT_WAY
	stz <m_patient
	jsr clear_way
	bcs @try_y
	; A turning picture may lie there
	lda a:.loword(loads_now) + LOADS_TURN_SLOTS
	beq @its_now
	clc
	adc <m_slot
	tax
	lda f:^ROOM_TURNS << 16,x
	beq @its_now
	jsr turn_way
	bcs @try_y
@its_now:
	ldy <m_object
	ldx <m_slot
	lda f:slot_word,x
	tay
	lda f:slot_bit,x
	ora a:.loword(used),y
	sta a:.loword(used),y
	ldy <m_object
	tya
	sta a:.loword(slot_owner),x
	stz a:.loword(slot_shown),x
	bra its_own
@try_y:
	ldy <m_object
	jmp @try


; its_own: m_slot is the object's, X = m_slot. Does it share its picture with others in this frame (GIVES_WAY)? Out as serve
its_own:
	lda a:.loword(ways_served)
	beq mine
	jmp ways_own

; mine: m_slot belongs to the object. Is the picture of its row m_row there, and else can it be sent in this frame?
; In:      m_sprite, m_row, m_slot, m_object.
; Out:     carry clear: r_pic, r_tile, and m_list = the picture, slot_shown and slot_row of the slot. When there was no room in the packet: as `wait`.
; Changes: A, X, Y, m_place, m_end.
mine:
	ldx <m_sprite
	lda f:LOADS + SD_ROWS,x
	clc
	adc <m_row
	tax
	lda f:LOADS,x
	sta <m_list
	ldx <m_slot
	lda <m_sprite
	cmp a:.loword(slot_sprite),x
	bne @comes
	lda a:.loword(slot_shown),x
	beq @comes
	cmp <m_list
	beq @there
@sends:
	jsr send_picture
	bcs @wait
	ldx <m_slot
	lda <m_list
	sta a:.loword(slot_shown),x
	bra @there
@comes:	; This sprite has not been in the slot. In ten rooms two sprites that are never seen together share places in a palette: its colours come first
	lda <m_sprite
	sta a:.loword(slot_sprite),x
	tax
	lda f:LOADS + SD_COLOURS,x
	beq @known
	tax
	stz <m_place
	jsr send_list
	bcc @known
	ldx <m_slot
	stz a:.loword(slot_shown),x	; so that they are asked for again
@wait:
	jmp wait
@known:
	ldx <m_slot
	lda <m_list
	cmp a:.loword(slot_shown),x
	bne @sends
@there:
	ldx <m_sprite
	lda f:LOADS + SD_SLOT,x
	clc
	adc <m_row
	ldy <m_object
	sta a:OBJ + r_pic,y
	ldx <m_slot
	sta a:.loword(slot_row),x
; set_tile: r_tile of object Y = the first tile of m_slot, with the palette and priority of m_sprite. Out: carry clear. Changes A, X
set_tile:
	ldx <m_slot
	SLOT_LINE
	lda f:LOADS + SLOT_TILE,x
	ldx <m_sprite
	ora f:LOADS + SD_WORD,x
	sta a:OBJ + r_tile,y
	clc
	rts
; wait: there is no room in this frame: the object goes into the row (`queue`) that sprites_send serves first in the next one, and shows the picture that it had.
; In:      m_object, m_slot. A part of a boss does not go into the row.
; Out:     carry clear: r_pic = the picture before, which is still in its slot; set: nothing, for that slot is empty or the object's tiles were others.
; Changes: A, X, Y.
wait:
	ldy <m_object
	cpy #PARTS
	bcs @waits			; it asks again itself
	tya
	ldx a:.loword(sprites_waiting)
	beq @add
@each_waiting:
	cmp a:.loword(queue) - 2,x
	beq @waits
	dex
	dex
	bne @each_waiting
@add:
	ldx a:.loword(sprites_waiting)
	sta a:.loword(queue),x
	inx
	inx
	stx a:.loword(sprites_waiting)
@waits:
	ldx <m_slot
	lda a:.loword(slot_shown),x
	beq @nothing
	SLOT_LINE			; was it this object that showed what is there? It may have the record of one that is gone, or come from a near sprite
	lda f:LOADS + SLOT_TILE,x
	eor a:OBJ + r_tile,y
	and #WHOLE | $01FF
	bne @nothing
	ldx <m_slot
	lda a:.loword(slot_row),x
	sta a:OBJ + r_pic,y
	clc
	rts
@nothing:
	sec
	rts

; ---- More gaudis than slots (GIVES_WAY)
; Beside a boss only one or two of the four slots have a place, and there are up to seven gaudis on the screen. All of them have to be seen: they hurt. So several
; show one picture: that of a slot with the same sprite, else any. A slot's picture changes once in a frame at most, by the first one of them that is drawn, and
; before anybody has shown it; the others show what is there. For that all of them ask in each frame (ways_begin), as long as there are too many.

; ways_own: m_slot is the object's own, or was free, in a frame in which others may show its picture, too. Only the first one that is drawn may change it, and
; only as long as nobody has shown it (its bit in ways_served). In: X = m_slot. Out: as mine. Changes A, X, Y, the scratch page
ways_own:
	SLOT_LINE
	lda f:LOADS + SLOT_SHARED,x
	cmp #GIVES_WAY
	beq :+
	jmp mine
:
	ldy <m_object
	jsr ways_note
	ldx <m_slot
	lda f:slot_bit,x
	and a:.loword(ways_served)
	bne @led
	jsr mine
	bcs ways_share			; nothing yet
	ldx <m_slot
	lda f:slot_bit,x
	tsb a:.loword(ways_served)
	clc
	rts
@led:	lda a:.loword(slot_shown),x
	beq ways_share
	jmp ways_show

; ways_share: the object has no slot, or there is nothing in it yet: it shows the picture of another one's.
; In:      m_object, m_sprite, m_row, m_first = the list of the slots that it may take.
; Out:     carry clear: r_pic and r_tile; set: there is nothing to see in any slot, or ways_list is full.
; Changes: A, X, Y, m_list, m_slot, m_uses, m_same, m_any, m_twin and what ways_show and send_picture change; ways_twin and ways_to when it wants one of its own.
ways_share:
	lda a:.loword(ways_served)
	bne @noted
	ldx <m_first			; the first one: from the next frame on the owners ask, too
@owner:
	lda f:LOADS,x
	bmi @noted
	phx
	tax
	ldy a:.loword(slot_owner),x
	beq :+
	jsr ways_note
:
	plx
	inx
	inx
	bra @owner
@noted:
	lda #WAYS_LENT
	tsb a:.loword(ways_served)
	ldy <m_object
	jsr ways_note
	bcs @nothing
	ldx <m_sprite
	lda f:LOADS + SD_ROWS,x
	adc <m_row			; carry is clear
	tax
	lda f:LOADS,x
	sta <m_list
	stz <m_same
	stz <m_any
	stz <m_twin
	ldx <m_first
@look:
	lda f:LOADS,x
	bmi @chosen
	inx
	inx
	stx <m_uses
	tax
	lda a:.loword(slot_shown),x
	beq @next
	cmp <m_list
	beq ways_show			; the very picture
	lda a:.loword(slot_sprite),x
	cmp <m_sprite
	beq @same
	ldy <m_any
	beq @any_other
	cmp a:.loword(slot_sprite),y
	bne @any_other
	stx <m_twin
@any_other:
	stx <m_any
@next:
	ldx <m_uses
	bra @look
@same:
	lda f:slot_bit,x		; rather one whose picture may still change
	and a:.loword(ways_served)
	beq @rather
	lda <m_same
	bne @next
@rather:
	stx <m_same
	bra @next
@nothing:
	sec
	rts
@chosen:
	ldx <m_same
	beq @other
	lda a:.loword(ways_served)
	bpl ways_show			; its owner may have been drawn already
	and f:slot_bit,x
	bne ways_show
	stx <m_slot
	jsr send_picture
	ldx <m_slot
	bcs ways_show
	lda <m_list
	sta a:.loword(slot_shown),x
	ldx <m_sprite
	lda f:LOADS + SD_SLOT,x
	clc
	adc <m_row
	ldx <m_slot
	sta a:.loword(slot_row),x
	bra ways_show
@other:
	ldx <m_twin
	beq @no_twin
	stx a:.loword(ways_twin)
	ldy <m_object
	sty a:.loword(ways_to)
@no_twin:
	ldx <m_any
	beq @nothing
	; falls into ways_show

; ways_show: the object shows what is in slot X, to its own side when that takes the same tiles. From now on nobody changes that slot in this frame.
; In:      X = 2 * the slot's number, m_object, m_row. Out: carry clear, r_pic, r_tile. Changes A, X, Y, m_slot, m_sprite, m_row, m_word
ways_show:
	stx <m_slot
	lda f:slot_bit,x
	tsb a:.loword(ways_served)
	lda a:.loword(slot_sprite),x
	sta <m_sprite
	lda <m_row
	and #2
	sta <m_row
	lda a:.loword(slot_row),x
	sta <m_word
	ldx <m_sprite
	sec
	sbc f:LOADS + SD_SLOT,x
	and #.loword(~2)
	ora <m_row
	sta <m_row
	clc
	adc f:LOADS + SD_ROWS,x
	tax
	lda f:LOADS,x
	ldx <m_slot
	cmp a:.loword(slot_shown),x
	bne @as_there
	ldx <m_sprite
	lda f:LOADS + SD_SLOT,x
	clc
	adc <m_row
	sta <m_word
@as_there:
	ldy <m_object
	lda <m_word
	sta a:OBJ + r_pic,y
	jmp set_tile

; ways_note: object Y asks again in the next frame, although its picture may stay the same (ways_begin). Carry set = the list is full. Keeps Y. Changes A, X
ways_note:
	tya
	ldx a:.loword(ways_count)
	beq @new
@each:
	cmp a:.loword(ways_list) - 2,x
	beq @known
	dex
	dex
	bne @each
@new:
	ldx a:.loword(ways_count)
	cpx #2 * WAYS_MOST
	bcs @full
	sta a:.loword(ways_list),x
	inx
	inx
	stx a:.loword(ways_count)
@known:
	clc
@full:
	rts

; ways_begin: before anything is drawn. When somebody showed another one's slot in the last frame, all objects of the list forget their picture, so that each asks again,
; and a slot goes to the one that found none of its kind (ways_twin, ways_to). Else each has its own again, and nobody has to ask.
; In:      A = ways_served of the frame before, not 0. m_door + 2 = the bank of the pictures. Changes A, X, Y, m_door
ways_begin:
	stz a:.loword(ways_served)
	and #WAYS_LENT
	beq @own			; each of them had its own slot
	lda #WAYS_ASKED
	sta a:.loword(ways_served)
	ldx a:.loword(ways_count)
	beq @own
@each:
	ldy a:.loword(ways_list) - 2,x
	lda #0
	sta a:OBJ + r_pic,y
	dex
	dex
	bne @each
	ldx a:.loword(ways_twin)
	beq @own
	ldy a:.loword(ways_to)
	lda a:OBJ + r_type,y
	bmi @own
	lda a:OBJ + r_pics,y
	beq @own
	SPRITE_OF
	beq @own
	ldx a:.loword(ways_twin)
	sta a:.loword(slot_sprite),x
	tya
	sta a:.loword(slot_owner),x
	stz a:.loword(slot_shown),x
	lda f:slot_word,x
	tay
	lda f:slot_bit,x
	ora a:.loword(used),y
	sta a:.loword(used),y
@own:
	stz a:.loword(ways_count)
	stz a:.loword(ways_twin)
	rts

; is_visible: can object Y be seen, with any picture of sprite X (SD_*)? Carry set = no. Keeps X, Y. 50 cycles.
is_visible:
	lda a:OBJ + r_x + 1,y
	sec
	sbc f:DRAW_D + draw_cam_x
	TO_PIXELS
	clc
	adc f:LOADS + SD_LEFT,x
	cmp f:LOADS + SD_WIDE,x
	bcs @judged
	lda a:OBJ + r_y + 1,y
	sbc f:DRAW_D + draw_cam_y	; one half pixel less: no matter
	TO_PIXELS
	clc
	adc f:LOADS + SD_UP,x
	cmp f:LOADS + SD_HIGH,x
@judged:
	rts

; is_needed: does the owner of slot X still show it?
; In:      X = 2 * the slot's number; it has an owner.
; Out:     carry set = yes, and Y = the owner. Clear = no, and the slot is free now (free_slot); an owner that is only out of sight has to ask again (r_pic = 0).
; Changes: A, Y. Keeps X.
is_needed:
	ldy a:.loword(slot_owner),x
	cpy #PARTS
	bcs @part
	lda a:OBJ + r_type,y
	bmi @gone
	phx
	lda a:.loword(slot_sprite),x
	tax
	lda a:OBJ + r_pics,y
	cmp f:LOADS + SD_DOOR,x
	bne @other			; another object has the record now, or it found all its pictures
	lda a:OBJ + r_behind,y
	cmp #NOT_DRAWN
	beq @hidden
	jsr is_visible
	bcs @hidden
	; A puppy that is carried away has become another type with other slots: this one is still in its name, but it no longer shows it
@type:
	lda f:LOADS + SD_USES,x
	bmi @its_own			; nobody said that this type shows the sprite
	cmp a:OBJ + r_type,y
	beq @its_slots
	inx
	inx
	inx
	inx
	bra @type
@its_slots:
	lda f:LOADS + SD_USES + 2,x
	tax
@next:
	lda f:LOADS,x
	bmi @other
	inx
	inx
	cmp 1,s				; the slot
	bne @next
@its_own:
	plx
	sec
	rts
@hidden:				; it has to ask again when it can be seen
	lda #0
	sta a:OBJ + r_pic,y
@other:
	plx
@gone:
	bra free_slot
@part:	; Its drawing takes part_shows away when it is not on the screen; one that is dead or has no picture is not drawn at all
	lda a:OBJ + r_type,y
	beq @not_shown
	lda a:OBJ + r_pics,y
	beq @not_shown
	lda a:OBJ + part_shows,y
	cmp a:.loword(slot_sprite),x
	beq @shown
@not_shown:
	lda #0
	sta a:OBJ + part_row,y
	bra free_slot
@shown:	; carry is set
	rts

; takes_over: all copies share m_slot, and the part m_object of a boss finds it with another part. Does it become this one's? Yes when its owner does not need it
; (SPARE). Parts are drawn from the last to the first, so an owner in front of this one comes later in this frame, and it may well be on layer 2 by then: yes, too.
; But not when a part that was drawn earlier in this frame shows what is there and this one wants another picture.
; In:      Y = the owner, m_object, m_slot, m_sprite, m_row.
; Out:     carry clear = it is this part's now, X = the slot; the picture of before stays in it, and the owner's part_row is 0. Carry set = no.
; Changes: A, X, Y.
takes_over:
	lda <m_object
	bpl @no				; not a part
	lda <m_spare
	bne @no
	tya
	bpl @no				; its owner is no part
	phy
	ldx <m_sprite
	lda f:LOADS + SD_ROWS,x
	clc
	adc <m_row
	tax
	lda f:LOADS,x
	ldx <m_slot
	cmp a:.loword(slot_shown),x
	beq @mine
	ldy <m_object
@part:
	cpy #LAST_PART
	bcs @mine
	tya
	adc #$80			; carry is clear
	tay
	lda a:OBJ + r_type,y
	beq @part
	lda a:OBJ + r_pics,y
	beq @part
	lda a:OBJ + part_shows,y
	cmp <m_sprite
	bne @part			; none, or another sprite
	lda a:OBJ + part_row,y
	cmp #ROW_LENT
	beq :+				; it shows what is there
	lsr a
	bcs @part			; it has the slot and does not need it
:
	ply
@no:
	sec
	rts
@mine:
	ply
	lda #0
	sta a:OBJ + part_row,y
	lda <m_object
	sta a:.loword(slot_owner),x
	clc
	rts

; free_slot: slot X has no owner and no picture any more, and its bit in `used` goes. Carry is clear afterwards. Keeps X. Changes A, Y.
free_slot:
	stz a:.loword(slot_owner),x
	stz a:.loword(slot_shown),x
	lda #ASLEEP_ROW
	sta a:.loword(slot_row),x
	lda f:slot_word,x
	tay
	lda f:slot_bit,x
	eor #$FFFF
	and a:.loword(used),y
	sta a:.loword(used),y
	clc
	rts

; sprites_spare: as sprites_part, for a part that layer 2 shows whole. It needs no sprites now, but it will when it comes to the edge of the screen, and then its
; tiles are there already. It takes nothing from another part, and it writes 1 more into part_row (SPARE): a slot like that is given to any part that needs it.
; In: as sprites_part. Out: nothing, the carry means nothing. Changes A, X, the scratch page; Y = the part
sprites_spare:
	lda #SPARE
	sta <m_spare
	jsl part_asks
	phb
	pea $4040
	plb
	plb
	ldy <m_object
	lda a:OBJ + part_row,y
	cmp #ROW_LENT + 1
	bcc @has_none
	ora #SPARE
	sta a:OBJ + part_row,y
	bra @spared
@has_none:	lda #0				; none, or it is another part's
	sta a:OBJ + part_row,y
	sta a:OBJ + part_shows,y
@spared:	plb
	rtl

; can_have: could somebody have slot X when the near sprites of m_drop are gone? Carry set = no: it, or what shares a place with it, is shown by somebody who
; can be seen, or belongs to a near sprite that stays. A slot whose owner cannot be seen is free afterwards (is_needed). Changes A, X, Y, m_count.
can_have:
	lda a:.loword(slot_owner),x
	beq @no_owner
	jsr is_needed
	bcc @no_owner
	rts
@no_owner:
	SLOT_LINE
	.repeat 2, k
	lda <m_drop + 2 * k
	eor #$FFFF
	and a:.loword(sprites_there) + 2 * k
	and f:LOADS + SLOT_WAY + IN_WAY_NEAR + 2 * k,x
	bne @no
	.endrepeat
	bra @slots
@no:
	sec
	rts
@slots:
	.repeat 3, k
	lda f:LOADS + SLOT_WAY + IN_WAY_SLOTS + 2 * k,x
	and a:.loword(used) + 2 * k
	beq :+
	phx
	ldx #32 * k			; 2 * the first slot of this word
	jsr @in_use
	plx
	bcc :+
	rts
:
	.endrepeat
	clc
	rts
@in_use:
	sta <m_count
@bit:
	lsr <m_count
	bcc :+
	jsr is_needed
	bcs @yes
:
	inx
	inx
	lda <m_count
	bne @bit
	clc
@yes:
	rts

; clear_way: the place of a slot or of a near sprite is wanted: whatever lies there and nobody can see goes.
; In:      A = IN_WAY_* of it: the near sprites and slots that may not be in memory at the same time. m_object = who asks, $FFFF = a near sprite. m_patient, urgent.
; Out:     carry clear = the place is free now. Set = something there is still needed, load_later says that nothing may come in this frame,
;          or only a part of the objects could let go of it in this one.
; Changes: A, X, Y and the scratch page. Keeps m_object, m_slot, m_sprite, m_row, m_uses, m_first, and m_way = what A was when the carry is clear: start_one reads it.
; Cost:    up to 9,000 cycles when all objects have to let go of a near sprite (@near).
clear_way:
	ldy a:.loword(load_later)
	bmi @no_1			; a near sprite went whose tiles are still shown in this frame, and nobody knows any more where they lie
	sta <m_way
	stz <m_word
@word:
	lda <m_way
	clc
	adc <m_word
	tax
	ldy <m_word
	lda f:LOADS + IN_WAY_SLOTS,x
	and a:.loword(used),y
	beq @next
	sta <m_bits
	tya				; 2 * the first slot of this word
	asl
	asl
	asl
	asl
	tax
@bit:	; first the slots that lie there, one after the other
	lsr <m_bits
	bcc @seen
	cpx #2 * WAYS_BITS
	bcs @ask_owner
	lda f:slot_bit,x		; one that gives way, and another object than its owner may have been drawn with it in this frame: the owner need not be on the screen
	and a:.loword(ways_served)
	bne @needed
@ask_owner:
	jsr is_needed
	bcs @needed
@seen:
	inx
	inx
	lda <m_bits
	bne @bit
@next:
	lda <m_word
	inc
	inc
	sta <m_word
	cmp #6
	bne @word
	bra @near_ones
@no_1:
	sec
	rts
@near_ones:
	ldx <m_way
	lda f:LOADS + IN_WAY_NEAR,x
	and a:.loword(sprites_there)
	bne @near
	lda f:LOADS + IN_WAY_NEAR + 2,x
	and a:.loword(sprites_there) + 2
	bne @near
	clc
	rts
@needed:	; Somebody on the screen shows it. A slot beside a boss gives way all the same when no other object asks, but not in the middle of the drawing
	lda <m_object
	bmi @no_object
@needed_no:
	jmp @no
@no_object:
	inc
	bne @may_give				; a part of the boss: nobody has been drawn with it in this frame
	lda a:.loword(urgent)
	cmp #NOW
	beq @needed_no
@may_give:
	phx
	SLOT_LINE
	lda f:LOADS + SLOT_SHARED,x
	plx
	cmp #GIVES_WAY
	bne @needed_no
	ldy a:.loword(slot_owner),x
	lda #0
	sta a:OBJ + r_pic,y		; its owner asks again
	jsr free_slot
	lda <m_object
	inc
	bne :+
	inc a:.loword(load_later)
:
	jmp @seen
@near:	; Only sprites that are about to go? For an object on the screen they go at once
	lda <m_patient
	bne @no
	lda a:.loword(dropping)
	eor #$FFFF
	and a:.loword(sprites_there)
	and f:LOADS + IN_WAY_NEAR,x
	bne @no
	lda a:.loword(dropping) + 2
	eor #$FFFF
	and a:.loword(sprites_there) + 2
	and f:LOADS + IN_WAY_NEAR + 2,x
	bne @no
	lda a:.loword(loads_now) + LOADS_BANK
	sta <m_door + 2			; let_go wants it, and in this page nothing survives a call
	lda #$8000			; those in front of let_at have done it
	sec
	sbc a:.loword(let_at)
	xba				; / (8 * $80)
	lsr
	lsr
	beq @have			; all have
	cmp #LET_GO + 1			; 9,000 cycles for all of them: when 65 % of the frame are used or the last one was long, only so many as sprites_look lets go of in a frame; then it waits
	bcc @all_go
	tax
	lda f:sh_busy
	cmp #GOES_BUSY
	bcs @some
	lda f:sh_clock
	cmp #CLOCK_GOES
	txa
	bcc @all_go
@some:	lda #LET_GO
	jsr let_go
	sec
	rts
@all_go:	jsr let_go
@have:
	ldx <m_way			; one that somebody on the screen shows has stayed
	lda f:LOADS + IN_WAY_NEAR,x
	and a:.loword(sprites_there)
	bne @no
	lda f:LOADS + IN_WAY_NEAR + 2,x
	and a:.loword(sprites_there) + 2
	bne @no
	lda a:.loword(load_later)
	bne @no
	clc
	rts
@no:
	sec
	rts

; drop: nobody needs the near sprites of m_drop any more. From now on no object gets their pictures, and in the next 4 frames those that have them let go.
; All at once would take too long for one frame.
; In:      m_drop, 2 words: near sprites that have their place (sprites_there). Changes A, X; dropping, let_at, let_seen, sprites_ready, sprites_there; load_item
;          when that one goes, too.
drop:
	inc a:.loword(sprites_drops)
	stz a:.loword(let_at)		; the last ones may all have stayed, half way
	stz a:.loword(let_seen)
	.repeat 2, k
	lda <m_drop + 2 * k
	and a:.loword(sprites_ready) + 2 * k
	sta a:.loword(dropping) + 2 * k	; the round before is done with its own
	trb a:.loword(sprites_ready) + 2 * k
	eor <m_drop + 2 * k		; one that is on its way: nobody has it yet
	trb a:.loword(sprites_there) + 2 * k
	.endrepeat
	ldx a:.loword(load_item)
	bmi @no_item
	lda f:near_low,x
	and a:.loword(sprites_there)
	bne @no_item
	lda f:near_high,x
	and a:.loword(sprites_there) + 2
	bne @no_item
	lda #$FFFF
	sta a:.loword(load_item)
@no_item:
	rts

; let_go: the next 8 * A objects from let_at on: those that show a sprite of `dropping` go back to their doors, but those that can be seen and may have a slot
; are only noted in let_list. Behind the last object these go all together, or the sprite stays because there are too few slots for them; then the places are free.
; In:      A = how many times 8; no more than there are left. m_door + 2 = the bank of the pictures. DB = $40.
; Out:     m_drop = the sprites that go, without those that stay after all. When it is through, `dropping` is 0 and sprites_there does not have them any more.
; Changes: A, X, Y, m_count, m_base, m_word, m_line, m_bits, m_x, m_door; load_later = STILL_SHOWN when one was let go that can be seen.
let_go:
	sta <m_count
	lda a:.loword(dropping)
	sta <m_drop
	lda a:.loword(dropping) + 2
	sta <m_drop + 2
	ldx a:.loword(let_at)
@eight:
	.repeat 8, k			; 8 cycles for an object that has no near sprite
	lda a:OBJ + k * $80 + r_tile,x
	bpl :+
	ldy #k * $80
	jsr @comes_and_goes
:
	.endrepeat
	txa
	clc
	adc #8 * $80
	tax
	dec <m_count
	bne @eight
	stx a:.loword(let_at)
	txa
	bmi :+
	rts
:
	ldx a:.loword(let_seen)		; and now those that can be seen
	bne @kind
	jmp @free
@kind:	; Are they more than the slots that they can have now? Then one of them would have nothing to show until the whole sprite is there again: so it stays
	dex
	dex
	stx <m_word
	ldy a:.loword(let_list),x
	lda a:OBJ + r_type,y
	bmi @no_kind			; it is gone by now
	sta <m_line
	lda a:OBJ + r_pics,y
	beq @no_kind
	sta <m_bits
	stz <m_x			; so many show the same as this one
	ldx a:.loword(let_seen)
@same:	; all of the list with the same sprite are counted. One behind this one with the same type, too: this kind is done
	dex
	dex
	ldy a:.loword(let_list),x
	lda a:OBJ + r_pics,y
	eor <m_bits
	bne @other
	inc <m_x
	cpx <m_word
	beq @other
	bcc @other
	lda a:OBJ + r_type,y
	eor <m_line
	beq @no_kind			; this kind has been looked at
@other:
	txa
	bne @same
	ldx <m_word
	ldy a:.loword(let_list),x
	SPRITE_OF
	beq @no_kind
	tax
@type:
	lda f:LOADS + SD_USES,x
	bmi @no_kind			; nobody said that this type shows it
	cmp a:OBJ + r_type,y
	beq @slots
	inx
	inx
	inx
	inx
	bra @type
@no_kind:
	bra @enough
@slots:
	lda f:LOADS + SD_USES + 2,x
	tax
@slot:	; the slots of its type: one less to go for each that can be had
	lda f:LOADS,x
	bmi @too_many
	phx
	tax
	phx
	SLOT_LINE
	lda f:LOADS + SLOT_SHARED,x
	plx
	dec
	beq @one			; one slot for all of them
	jsr can_have
	plx
	inx
	inx
	bcs @slot
	dec <m_x
	bne @slot
	bra @enough
@one:
	plx
	bra @enough
@too_many:	; there are not enough: the sprite stays where it is
	ldx <m_word
	ldy a:.loword(let_list),x
	SPRITE_OF
	tax
	jsr @stays
@enough:
	ldx <m_word
	beq @last_ones
	jmp @kind
@last_ones:
	ldx a:.loword(let_seen)
@seen:
	dex
	dex
	stx a:.loword(let_seen)
	lda a:.loword(let_list),x
	tax
	ldy #0
	jsr @comes_and_goes
	ldx a:.loword(let_seen)
	bne @seen
@free:
	.repeat 2, k
	lda <m_drop + 2 * k
	trb a:.loword(sprites_there) + 2 * k
	stz a:.loword(dropping) + 2 * k
	.endrepeat
	rts
@comes_and_goes:	; Does object X + Y show one of them? Keeps X
	stx <m_base
	tya
	clc
	adc <m_base
	tay
	lda a:OBJ + r_type,y
	bmi @kept			; it is gone, or it shows something else by now
	lda a:OBJ + r_pics,y
	beq @kept
	SPRITE_OF
	beq @kept
	tax
	lda f:LOADS + SD_NEAR,x
	and <m_drop
	bne @shows_one
	lda f:LOADS + SD_NEAR + 2,x
	and <m_drop + 2
	beq @kept
@shows_one:
	lda f:LOADS + SD_DOOR,x
	cmp a:OBJ + r_pics,y
	beq @kept
	jsr is_visible
	bcs @goes
	lda f:LOADS + SD_SLOT,x
	beq @stays
	lda a:.loword(let_at)
	bmi @now
	lda a:.loword(let_seen)
	cmp #2 * LET_SEEN
	bcs @now
	tax
	adc #2				; carry is clear
	sta a:.loword(let_seen)
	tya
	sta a:.loword(let_list),x
	ldx <m_base
	rts
@now:
	lda #STILL_SHOWN		; it was drawn in this frame, so its tiles must stay as they are until the next one
	tsb a:.loword(load_later)
@goes:
	lda f:LOADS + SD_DOOR,x
	sta a:OBJ + r_pics,y
	lda #0
	sta a:OBJ + r_pic,y
	sta a:OBJ + r_tile,y
@kept:
	ldx <m_base
	rts
@stays:	; It can be seen and has nothing else to show: it came here at once, or nobody said that its type needs the sprite. So the sprite does not go
	.repeat 2, k
	lda f:LOADS + SD_NEAR + 2 * k,x
	and <m_drop + 2 * k
	trb <m_drop + 2 * k
	trb a:.loword(dropping) + 2 * k
	tsb a:.loword(sprites_ready) + 2 * k
	.endrepeat
	ldx <m_base
	rts

; ================================================================ jobs

; send_picture: the picture m_list into the place of m_slot. One that is too large for a frame goes in parts, a part a frame (LIST_MORE).
; Out:     carry clear = all of it is there with this packet. Set = not now, or not complete yet: ask again in the next frame.
;          slot_shown is the caller's to write when the carry is clear.
; Changes: A, X, Y, m_place, m_end. For a picture in parts also part_of, part_slot, part_next, and with the first part slot_shown = 0 and slot_row = ASLEEP_ROW.
send_picture:
	ldx <m_slot
	SLOT_LINE
	lda f:LOADS + SLOT_VRAM,x
	sta <m_place
	ldx <m_list
	lda f:LOADS + LIST_MORE,x
	beq send_list
	; It is too large for one frame: part after part. Meanwhile the slot shows nothing
	lda a:.loword(part_of)
	cmp <m_list
	bne @first_part
	lda a:.loword(part_slot)
	cmp <m_slot
	beq @part
@first_part:
	lda <m_list
	sta a:.loword(part_of)
	sta a:.loword(part_next)
	ldx <m_slot
	stx a:.loword(part_slot)
	stz a:.loword(slot_shown),x
	lda #ASLEEP_ROW
	sta a:.loword(slot_row),x
@part:
	ldx a:.loword(part_next)
	jsr send_list
	bcs @no
	ldx a:.loword(part_next)
	lda f:LOADS + LIST_MORE,x
	sta a:.loword(part_next)
	bne @no
	stz a:.loword(part_of)
	clc
	rts
@no:
	sec
	rts

; send_first: list X to m_place on, all of it or nothing. It may use up what those who come later need of the vertical blank.
; send_list: the same, but it leaves enough for those (`leave`).
; In:      X = LIST_* in the bank of ROOM_LOADS (turns.s and cells.s have their lists there, too), m_place = what is added to the place of each job. D = $3000, DB = $40.
; Out:     carry clear = its jobs are in the packet, up_next and up_left count them. Set = no room, and nothing has changed.
; Changes: A, X, Y, m_end.
send_first:
	lda <up_left
	bra send_these
send_list:
	lda <up_left
	sec
	sbc a:.loword(leave)
	bcc no_room
send_these:
	cmp f:LOADS + LIST_COST,x
	bcc no_room
	lda <up_next
	clc
	adc f:LOADS + LIST_BYTES,x
	sta <m_end
	sbc <pkt_base			; one less: carry is clear
	cmp #LIST_END
	bcs no_room
	lda <up_left
	sec
	sbc f:LOADS + LIST_COST,x
	sta <up_left
	ldy <up_next
	bra @test			; a picture without a part has no job
@job:
	lda f:LOADS + LIST_JOBS,x
	sta a:0,y
	lda f:LOADS + LIST_JOBS + 2,x
	sta a:2,y
	lda f:LOADS + LIST_JOBS + 4,x
	clc
	adc <m_place
	sta a:4,y
	lda f:LOADS + LIST_JOBS + 6,x
	sta a:6,y
	txa
	adc #JOB_BYTES
	tax
	tya
	adc #JOB_BYTES
	tay
@test:
	cpy <m_end
	bne @job
	sty <up_next
	clc
	rts
no_room:
	sec
	rts

; ================================================================ once in each frame

; BEGIN_FAR: a routine that is called from outside, between two drawings, gets what this file works with: DB = $40, D = the scratch page, and the bank of the room's
; pictures (LOADS_BANK) in m_door + 2. Changes A. END_FAR gives back the caller's DB and D = DRAW_D. Changes A, keeps the carry
.macro BEGIN_FAR
	phb
	pea $4040
	plb
	plb
	lda #PAGE
	tcd
	lda a:.loword(loads_now) + LOADS_BANK
	sta <m_door + 2
.endmacro
.macro END_FAR
	lda #DRAW_D
	tcd
	plb
.endmacro

; sprites_send: once in each frame, behind draw_camera and in front of draw_objects: Quote's, his gun's and a new weapon's pictures (cells_begin), what turning pictures
; still want (turn_begin), then what the room's objects did not get in the last frame. Nothing of this frame is drawn yet,
; so all of it may take the place of what was shown.
; In:      A = bytes of the vertical blank that the sprites have to leave for those who come later. D = DRAW_D, any DB.
; Changes: A, X, Y, the scratch page, `leave`.
sprites_send:
	sta f:leave
	BEGIN_FAR
	jsr cells_begin
	jsr turn_begin
	lda a:.loword(loads_now) + LOADS_LINES
	bne @has_traffic
	END_FAR
	rtl
@has_traffic:
	lda a:.loword(load_later)
	beq @late_ones
	stz a:.loword(load_later)
	jsr load
	jsr nothing_shown
	bra :+
@late_ones:	; Did somebody find no picture in the last frame, because the packet was full? It comes before all that this frame draws
	lda a:.loword(sprites_ready)
	eor #$FFFF
	and a:.loword(sprites_asked)
	sta <m_todo
	lda a:.loword(sprites_ready) + 2
	eor #$FFFF
	and a:.loword(sprites_asked) + 2
	ora <m_todo
	beq :+
	jsr load_asked
	jsr nothing_shown
:
	lda a:.loword(ways_served)
	beq :+
	jsr ways_begin
:
	lda a:.loword(sprites_waiting)
	beq @shared
	sta <m_queue_end
	stz a:.loword(sprites_waiting)
	ldx #0
@each:	; the row, the oldest first. An object that is gone by now, or has another sprite, is passed over. Who gets nothing again goes to the row's end
	stx <m_queue_at
	ldy a:.loword(queue),x
	lda a:OBJ + r_type,y
	bmi @next
	lda a:OBJ + r_pics,y
	beq @next
	SPRITE_OF
	beq @next
	tax
	lda a:OBJ + r_pics,y
	cmp f:LOADS + SD_DOOR,x
	bne @next
	jsr serve
@next:
	ldx <m_queue_at
	inx
	inx
	cpx <m_queue_end
	bne @each
	jsr nothing_shown
@shared:	; one of the slots that all copies share: is its owner still to be seen? If not, the next copy that is drawn takes it over
	ldx a:.loword(shared_at)
	lda f:LOADS,x
	bpl @this_one
	ldx a:.loword(loads_now) + LOADS_SHARED
	lda f:LOADS,x
	bmi @end			; the room has none
@this_one:
	inx
	inx
	stx a:.loword(shared_at)
	tax
	lda a:.loword(slot_owner),x
	beq @end
	jsr is_needed
@end:
	END_FAR
	rtl

; nothing_shown: so far this frame has drawn no object: what went shows nothing any more, so its tiles may be overwritten. Changes A
nothing_shown:
	lda #STILL_SHOWN
	trb a:.loword(load_later)
	rts

; sprites_look: once in each frame, when all sprites are drawn, before the packet's end: near sprites that are needed are sent with what is left. The look for them is
; done here only when a room has just begun, or without SPARE_WORK. D = DRAW_D, any DB. Changes A, X, Y, the scratch page
sprites_look:
	lda f:loads_now + LOADS_LINES
	bne :+
	rtl
:
	BEGIN_FAR
	lda a:.loword(loads_now) + LOADS_NEEDS
	sta <m_needs
	lda #^ROOM_NEEDS
	sta <m_needs + 2
	.ifdef SPARE_WORK
	lda a:.loword(scan_at)
	bmi @look_now
	ora #SCAN_DUE			; only the next frame needs what it finds: sprites_scan
	sta a:.loword(scan_at)
	bra @after_look
@look_now:	jsr scan			; the room has just begun and is still dark: at once, sprites_busy asks for it
@after_look:
	.else
	jsr scan
	.endif
	lda a:.loword(load_later)
	bne :+
	jsr load
:
	END_FAR
	rtl

.ifdef SPARE_WORK
; sprites_scan: the search of sprites_look, when the frame has been handed over (sa1_published): 500 to 4,000 cycles that no frame has to have. It writes
; nothing into a packet. What lets go of its sprite here was still drawn in this frame, and sprites_send begins the next one with that sprite's place. A sprite
; that is newly wanted is sent one frame later: it is wanted AHEAD pixels before it can be seen. In a pause nobody calls sprites_look, so nothing is due here.
; Any D, DB = 0. Keeps both. Changes A, X, Y, the scratch page, and the camera in the drawing's page (scan_camera)
SCAN_DUE	= 1			; in scan_at, which is a multiple of 8 records
sprites_scan:
	phd
	pea PAGE
	pld
	jsr turn_early			; and the turning pictures' search
	pld
	lda f:scan_at
	bmi @out
	lsr a
	bcc @out
	asl a
	sta f:scan_at
	phd
	lda #DRAW_D			; the line manager has worked in the drawing's page (src/platform/lines.inc), and draw_cam_x is gone: without it the search sees the room's
	tcd				;	upper left corner. The camera is still where this frame had it
	jsl scan_camera
	BEGIN_FAR
	lda a:.loword(loads_now) + LOADS_NEEDS
	sta <m_needs
	lda #^ROOM_NEEDS
	sta <m_needs + 2
	jsr scan
	plb
	pld
@out:
	rtl
.endif

; scan: which near sprites do the next 32 objects need, or all when the room has just begun? Behind the last object sprites_wanted is what the whole look found,
; and what nobody needs begins to go (drop). What `drop` has begun goes on here.
; In:      m_needs, m_door + 2. D = $3000, DB = $40, the camera in the drawing's page. Changes A, X, Y, the scratch page
scan:
	lda a:.loword(dropping)
	ora a:.loword(dropping) + 2
	beq @round_on
	lda #LET_GO
	jsr let_go			; done before the next round ends
@round_on:
	ldx a:.loword(scan_at)
	bpl @a_round
	ldx #0				; the room has just begun: all at once
	lda #32
	bra @so_many
@a_round:
	lda #ROUND
@so_many:
	sta <m_count
@eight:
	.repeat 8, k
	ldy a:OBJ + k * $80 + r_type,x
	bmi :+
	lda [<m_needs],y
	and #$00FF
	beq :+
	ldy #k * $80
	jsr needs
:
	.endrepeat
	txa
	clc
	adc #8 * $80
	tax
	dec <m_count
	beq :+
	jmp @eight
:
	cpx #$8000
	beq @all_seen
	stx a:.loword(scan_at)
	rts
@all_seen:	; All have been looked at
	stz a:.loword(scan_at)
	jsr boss_needs
	ldx a:.loword(loads_now) + LOADS_MANY
	ldy #0
@many:	; so many of a kind are near that their slots are too few: the whole sprite is wanted
	lda f:LOADS,x
	beq @known
	dec
	cmp a:.loword(many_count),y
	bcs :+				; not so many
	lda f:LOADS + 2,x
	tsb a:.loword(next)
	lda f:LOADS + 4,x
	tsb a:.loword(next) + 2
:
	lda #0
	sta a:.loword(many_count),y
	iny
	iny
	txa
	clc
	adc #6
	tax
	bra @many
@known:	; what does not come beside the boss
	.repeat 2, k
	lda a:.loword(hides) + 2 * k
	trb a:.loword(next) + 2 * k
	trb a:.loword(sprites_asked) + 2 * k
	.endrepeat
	lda a:.loword(next)
	sta a:.loword(sprites_wanted)
	lda a:.loword(next) + 2
	sta a:.loword(sprites_wanted) + 2
	stz a:.loword(next)
	stz a:.loword(next) + 2
	; What nobody needs any more goes
	lda a:.loword(sprites_wanted)
	ora a:.loword(sprites_asked)
	eor #$FFFF
	and a:.loword(sprites_there)
	sta <m_drop
	lda a:.loword(sprites_wanted) + 2
	ora a:.loword(sprites_asked) + 2
	eor #$FFFF
	and a:.loword(sprites_there) + 2
	sta <m_drop + 2
	stz a:.loword(sprites_asked)
	stz a:.loword(sprites_asked) + 2
	ora <m_drop
	beq :+
	jmp drop
:
	rts

; boss_needs: the near sprites of the room's boss go into `next`, while his part 0 is alive and near the screen, and `hides` says what does not come beside him
; (LOADS_HIDES); 0 when he is not. Changes A, X, Y, m_x, m_y
boss_needs:
	stz a:.loword(hides)
	stz a:.loword(hides) + 2
	lda f:boss_there		; DB is not the bank of the inner memory here
	beq @out
	tax
	lda f:boss_comes,x
	beq @out
	tax
	ldy #PARTS
	lda a:OBJ + r_type,y
	beq @out
	IS_NEAR @out
	lda a:.loword(loads_now) + LOADS_HIDES
	sta a:.loword(hides)
	lda a:.loword(loads_now) + LOADS_HIDES + 2
	sta a:.loword(hides) + 2
@each:
	lda a:OBJ + r_state,y
	cmp f:COMES_BANK + 2,x
	bcc @not_yet			; he does not need it before this state, and others need its place
	phx
	lda f:COMES_BANK,x
	tax
	lda f:LOADS + SD_NEAR,x
	tsb a:.loword(next)
	lda f:LOADS + SD_NEAR + 2,x
	tsb a:.loword(next) + 2
	plx
@not_yet:
	inx
	inx
	inx
	inx
	lda f:COMES_BANK,x
	bne @each
@out:
	rts

; needs: the object X + Y needs line A of LOADS_LINES. Is it near the screen? Then its near sprites go into `next`, and it is counted when its kind may be too many
; for its slots (many_count). Keeps X. Changes A, Y, m_base, m_line, m_x, m_y
needs:
	stx <m_base
	sta <m_line
	tya
	clc
	adc <m_base
	tay
	IS_NEAR @far
	lda <m_line
	asl
	asl
	asl
	adc a:.loword(loads_now) + LOADS_LINES
	tax
	lda f:LOADS,x
	tsb a:.loword(next)
	lda f:LOADS + 2,x
	tsb a:.loword(next) + 2
	lda f:LOADS + 4,x
	bmi @far
	tax
	lda <m_x			; one of those that may be too many for their slots
	sec
	sbc #AHEAD - AHEAD_MANY
	cmp #SCREEN_W + 2 * AHEAD_MANY
	bcs @far
	lda <m_y
	sbc #AHEAD - AHEAD_MANY - 1
	cmp #SCREEN_H + 2 * AHEAD_MANY
	bcs @far
	inc a:.loword(many_count),x
@far:
	ldx <m_base
	rts

NOW		= 2			; in `urgent`
; load_now: a near sprite for the object that is being drawn. When its place is free and the packet has room it comes in this very frame, and the object is drawn with it.
; Only what objects on the screen ask for (sprites_asked). Not when more than 58 % of the frame are used.
; In:      m_object, m_sprite, m_row. Out: carry clear = it is there now. X = m_sprite, Y = m_object;
;          not when the frame is too full or load_later is not 0: then they stay as they were.
; Changes: A, X, Y, the scratch page but for m_object, m_sprite, m_row, m_first.
load_now:
	UNLESS_FULL 1, @no		; a full frame: in the next one
	lda a:.loword(load_later)
	bne @no
	lda <m_object
	pha
	lda <m_sprite
	pha
	lda <m_row
	pha
	lda #NOW
	jsr load_urgent
	pla
	sta <m_row
	pla
	sta <m_sprite
	tax
	pla
	sta <m_object
	tay
	lda f:LOADS + SD_NEAR,x
	and a:.loword(sprites_ready)
	bne @yes
	lda f:LOADS + SD_NEAR + 2,x
	and a:.loword(sprites_ready) + 2
	bne @yes
@no:	sec
	rts
@yes:	clc
	rts

; load_asked: load without those that nobody on the screen waits for: the pictures of slots that are still to come go before these
load_asked:
	lda #1
; load_urgent: the same with A = what `urgent` becomes: load_now, in the middle of the drawing, gives NOW
load_urgent:
	sta a:.loword(urgent)
	bra load_these

; load: sends near sprites as long as there is room in the packet: first those that an object on the screen waits for, then those that are only near.
; load_these: the same with `urgent` as it is: not 0 = only the first kind. Out: nothing; load_item, load_at say how far it came. Changes A, X, Y, the scratch page
load:
	stz a:.loword(urgent)
load_these:
	ldx a:.loword(load_item)
	bmi @which
	jmp @jobs
	; Which one? First those of objects that are on the screen without a picture
@which:
	lda a:.loword(sprites_ready)
	eor #$FFFF
	and a:.loword(sprites_asked)
	sta <m_todo
	lda a:.loword(sprites_ready) + 2
	eor #$FFFF
	and a:.loword(sprites_asked) + 2
	sta <m_todo + 2
	ora <m_todo
	beq @which_2
	stz <m_patient
	jsr start_one
	bcc @jobs
	ldx a:.loword(load_item)
	bmi @which_2
	rts				; it begins in the next frame
@which_2:
	lda a:.loword(urgent)
	bne @out
	lda a:.loword(sprites_ready)
	eor #$FFFF
	and a:.loword(sprites_wanted)
	sta <m_todo
	lda a:.loword(sprites_ready) + 2
	eor #$FFFF
	and a:.loword(sprites_wanted) + 2
	sta <m_todo + 2
	ora <m_todo
	beq @out
	sta <m_patient
	jsr start_one
	bcs @out
@jobs:
	ldx a:.loword(load_at)
	ldy <up_next
@job:
	cpx a:.loword(load_end)
	beq @done
	tya
	sec
	sbc <pkt_base
	cmp #LIST_END
	bcs @full
	lda <up_left
	sbc a:.loword(leave)		; one less
	bcc @full
	sbc f:LOADS + 6,x
	bcc @full
	cmp #JOB_COST
	bcc @full
	lda <up_left
	sbc f:LOADS + 6,x
	sbc #JOB_COST
	sta <up_left
	lda f:LOADS,x
	sta a:0,y
	lda f:LOADS + 2,x
	sta a:2,y
	lda f:LOADS + 4,x
	sta a:4,y
	lda f:LOADS + 6,x
	sta a:6,y
	txa
	clc
	adc #JOB_BYTES
	tax
	tya
	adc #JOB_BYTES
	tay
	bra @job
@full:
	stx a:.loword(load_at)
	sty <up_next
@out:
	rts
@done:
	sty <up_next
	ldx a:.loword(load_item)
	lda f:near_low,x
	tsb a:.loword(sprites_ready)
	lda f:near_high,x
	tsb a:.loword(sprites_ready) + 2
	lda #$FFFF
	sta a:.loword(load_item)
	jmp @which

; start_one: the first near sprite of m_todo whose place can be had is the next one to be loaded.
; In:      m_todo, 2 words of bits; m_patient, not 0 = nobody on the screen waits for it; urgent.
; Out:     carry clear = load_item, load_at and load_end say what to send, now. Set = none (load_item stays $FFFF), or it begins in the next frame, because this one
;          still shows something in its place: then load_item has it and load_later is not 0.
; Changes: A, X, Y, the scratch page; m_object = $FFFF.
start_one:
	lda #$FFFF
	sta <m_object			; no object asks
	ldx #0
@bit:
	lsr <m_todo + 2
	ror <m_todo
	bcs @try
	inx
	inx
	cpx #2 * NEAR_MOST
	bne @bit
	sec
	rts
@try:
	phx
	txa
	asl
	asl
	asl
	asl
	adc a:.loword(loads_now) + LOADS_NEAR	; carry is clear
	pha
	.assert NEAR_WAY = 0, error
	jsr clear_way
	bcs @no
	lda a:.loword(urgent)		; in the middle of the drawing the slots in its place may have been drawn already, and what is given back goes to somebody else in the same frame
	cmp #NOW
	bne @can_come
	ldx <m_way
	.repeat 3, k
	lda f:LOADS + NEAR_OWN + 2 * k,x
	and a:.loword(used) + 2 * k
	bne @no
	.endrepeat
	bra @can_come
@no:	jmp @not
@can_come:
	plx
	lda f:LOADS + NEAR_JOBS,x
	sta a:.loword(load_at)
	lda f:LOADS + NEAR_JOBS_END,x
	sta a:.loword(load_end)
	lda f:LOADS + NEAR_TURNS + 2,x
	tay
	lda f:LOADS + NEAR_TURNS,x
	jsr turn_clear
	bcc :+
	inc a:.loword(load_later)
:
	plx
	stx a:.loword(load_item)
	lda f:near_low,x
	tsb a:.loword(sprites_there)
	lda f:near_high,x
	tsb a:.loword(sprites_there) + 2
	; Do slots of the same objects lie in its place? They give way, and the objects show nothing until it is there: in the next frame, if all goes well
	stz <m_word
@word:
	lda <m_way
	clc
	adc <m_word
	tax
	ldy <m_word
	lda f:LOADS + NEAR_OWN,x
	and a:.loword(used),y
	beq @next
	sta <m_bits
	tya
	asl
	asl
	asl
	asl
	tax
@slot:
	lsr <m_bits
	bcc @next_slot
	ldy a:.loword(slot_owner),x
	lda #0
	sta a:OBJ + r_pic,y
	cpy #PARTS
	bcc :+
	sta a:OBJ + part_row,y
:
	jsr free_slot
	inc a:.loword(load_later)
@next_slot:
	inx
	inx
	lda <m_bits
	bne @slot
@next:
	lda <m_word
	inc
	inc
	sta <m_word
	cmp #6
	bne @word
	lda a:.loword(load_later)
	cmp #1				; carry set: not in this frame
	rts
@not:
	pla
	plx
	inx
	inx
	cpx #2 * NEAR_MOST
	beq :+
	jmp @bit
:
	sec
	rts

; ================================================================ a room begins

; sprites_room: a room begins: all slots are forgotten, all fixed cells are sent again. Before its first object is made; then dark frames until sprites_busy says that
; all is there.
; In:      A = the room's number. Any D and DB, and it leaves them so. Changes A, X, Y, the scratch page
sprites_room:
	phb
	pea $4040
	plb
	plb
	pha
	ldx #KEPT_END - sprites_kept - 2
@forget_all:
	stz a:.loword(sprites_kept),x
	dex
	dex
	bpl @forget_all
	lda #ASLEEP_ROW
	ldx #2 * SLOTS_MOST - 2
@no_row:
	sta a:.loword(slot_row),x
	dex
	dex
	bpl @no_row
	lda #$FFFF
	sta a:.loword(load_item)
	sta a:.loword(scan_at)
	phd
	lda #PAGE
	tcd
	lda 3,s
	jsr cells_room
	lda 3,s
	jsr cuts_room
	lda 3,s
	jsr turn_room
	pld
	pla
	asl
	tax
	lda f:ROOM_LOADS,x
	beq @none
	tax
	.repeat LOADS_BYTES / 2, k
	lda f:LOADS + 2 * k,x
	sta a:.loword(loads_now) + 2 * k
	.endrepeat
	lda a:.loword(loads_now) + LOADS_SHARED
	sta a:.loword(shared_at)
@none:
	plb
	rtl

; sprites_busy: carry set = something that is needed is not there yet, so nothing of the room should be shown. Only useful behind sprites_look:
; the first look at all objects is done there. After DARK_MOST frames in a row it says no whatever is missing. Any D and DB; changes A, room_waits.
sprites_busy:
	lda f:loads_now + LOADS_LINES
	beq @no
	lda f:scan_at
	bmi @yes
	lda f:sprites_waiting
	bne @yes
	lda f:sprites_ready
	eor #$FFFF
	and f:sprites_wanted
	bne @yes
	lda f:sprites_ready + 2
	eor #$FFFF
	and f:sprites_wanted + 2
	bne @yes
@no:
	lda #0
	sta f:room_waits
	clc
	rtl
@yes:
	lda f:room_waits
	inc
	sta f:room_waits
	cmp #DARK_MOST + 1
	bcs @no				; two that cannot be there at once: light, with one of them missing, is better than no light at all
	sec
	rtl

; Tables, by 2 * a number: the bit of a slot in its word of `used`, and which word that is (* 2); the bit of a near sprite in the lower and in the upper word
slot_bit:
	.repeat SLOTS_MOST, k
	.word 1 << (k .mod 16)
	.endrepeat
slot_word:
	.repeat SLOTS_MOST, k
	.word k / 16 * 2
	.endrepeat
near_low:
	.repeat NEAR_MOST, k
	.if k < 16
	.word 1 << k
	.else
	.word 0
	.endif
	.endrepeat
near_high:
	.repeat NEAR_MOST, k
	.if k < 16
	.word 0
	.else
	.word 1 << (k - 16)
	.endif
	.endrepeat
