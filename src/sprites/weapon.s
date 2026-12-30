; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The slot of the shots, cells 5 to 18 of sprite memory: pictures of up to three weapons (or levels of one).
;
; Each weapon lies at the lower or at the upper end, one with few cells also in the middle: there is code for each. When they are too large together, they lie
; over each other, and weapon_there says for each which of its cells are really there. Whoever fires gets what he lacks, but no cell that a shot of another weapon
; still shows while it flies: that one follows when the last of them is gone. A shot whose picture is not whole shows another one of those that it shows in turns,
; and only when it has none of them the small star (star_tile).
;
; A "weapon" here is a weapon with its level: weapon * 4 + level + 1, 0 = none. Its number among the three is always 2 * that number: 0, 2 or 4, in Y.
; Cells are counted in two ways, a bit each: of the slot (bit 0 = cell 5), or of the weapon (bit 0 = its own first one). to_slot and from_slot lead from one to the other.
;
; SA-1, A16, X16. Everything here is called with jsl. Inside: D = $3000, DB = $40. A, X, Y are lost unless a line says otherwise, and so is the scratch page
; (slots.s), whose words have the names w_ and fly_ here.
.include "draw.inc"
.include "slots.inc"
.include "small_records.inc"
.p816
.import WEAPON_OF : far, SHOT_CODES : far, SHOTS_EMPTY : far, SHOT_USES : far, WEAPON_COLOURS : far
.import WEAPON_COLOUR : abs
.import up_left, up_next, up_end, pkt_base, farena_take : far
.import cells_wanted : far
.import menu_on : far, CREDITS_SCREEN : abs		; src/ui: the open screen, and its number when the credits run
.import leave : far, small_star : far, small_usual : far, small_glyphs : far, cells_lent : far, pool_smoke_up : far
.importzp m_list, m_place, m_slot, m_count, m_base, m_line, m_row, m_uses, m_end, m_way, m_word, m_bits, m_x, m_y
.import turn_lent : far, turn_lose : far
.import room_waits : far			; slots.s: not 0 while a new room is dark because sprites_busy said so
.import step50 : far			; the platform's: 0 in the one frame of six that has no step of the original's
.export weapon_lend : far
.export weapon_turn : far, weapon_room : far, weapon_shots : far, sprites_weapon : far
.export shots_now : far, star_tile : far, burst_tiles : far, ring_tiles : far, weapon_wanted : far, weapon_short : far
.export weapon_now : far, weapon_colours : far

LISTS		= ^WEAPON_OF << 16	; bank of small_shots.s's tables
SMALL		= ^SHOT_USES << 16	; bank of small_rooms.s
SHOT_RECORDS	= $410000 + FAR_BASE
VRAM_OBJ	= $4000
HER_SHOT	= 43
JOB_COST	= 88			; as in platform.inc
JOB_BYTES	= 8
JOBS_LEFT	= 3			; as in slots.s
LIST_END	= $0300 - JOBS_LEFT * JOB_BYTES
EFFECT_AT	= 183			; shots_now: 0 = nothing, the shots, then the trails
TRAIL_COUNT	= 44
FIRST_CELL	= 5
CELLS		= 14
LENT_PICTURE	= 1			; cells_lent, src/ui/ui.inc: cells 12 to 14 ...
LENT_FACE	= 2			; ... and 15 to 18
COLOURS		= 5			; that each weapon has for itself
PLACES		= 3			; weapons and levels whose pictures can be there at once
SMOKE_FIRST	= 17			; weapon * 4 + level + 1 of the first missiles
SMOKE_WEAPONS	= 7			; ... up to the last super missiles
sh_busy		= $003120		; as in platform.inc: what the last frame took, in units of 16 cycles
; src/join/agree_platform.s holds these numbers against their owners': the build stops when they differ
.export weapon_says_job : far = JOB_COST * 256 + JOB_BYTES, weapon_says_list : far = LIST_END + JOBS_LEFT * JOB_BYTES, weapon_says_left : far = JOBS_LEFT
.export weapon_says_vram : far = VRAM_OBJ, weapon_says_busy : far = sh_busy, weapon_says_lent : far = LENT_PICTURE * 256 + LENT_FACE
TURN_BUSY	= 138000 / 16		; behind such a one a new weapon waits, too: it seldom comes alone
TURN_WAITS	= 4			; ... so many frames at the most

; WEAPON_OF: for each weapon * 4 + level + 1 (small.py, weapon_lines). Cells count from its own first one
O_END		= 0			; behind its last picture
O_CELLS		= 2
O_ALL		= 4			; a bit for each
O_FIRST		= 6			; its first cell in the slot when it lies at the upper end, and in the middle, 0 = never there
O_MIDDLE	= 8
O_SOURCE	= 10			; the upper halves of all cells, 64 bytes each ...
O_BANK		= 12
O_LOWER		= 14			; ... and so far behind them the lower ones
O_BURST		= 16			; cells of the bubbles that burst and of their rings, 0 = it has none
O_BURSTS	= 18			; the bubbles' tiles at the lower end, at the upper one and in the middle
O_RINGS		= 42			; ... and the rings'
O_LOW		= 66			; 2 * the lowest number of a picture that its shots show, and behind the highest one
O_HIGH		= 68
O_INDEX		= 70			; from 2 * number to where the word stands that says its P_*, 0 = it has none
O_SMOKE		= 72			; cells of a missile's burst, 0 = it has none
O_TAIL		= 74			; cells of the tail that its shots leave behind (effects from TRAIL_FIRST on), 0 = none
O_PICTURES	= 76
; a picture
P_NUMBER	= 0			; 2 * its place in shots_now
P_CELLS		= 2
P_TURN		= 4			; cells of all pictures that such a shot shows in turns
P_NEXT		= 6			; the next one of them; the last leads to the first
P_CODE		= 8			; for rooms with sprites of 16 pixels at the lower end, at the upper end, in the middle, then for those of 8
P_BYTES		= 20
ENDS		= 6			; 2 * so many places

; What the routines here hand to each other
w_its		= m_list		; O_* of the weapon in question
w_at		= m_place		; 2 * the number of the one that fires, among the three
w_lack		= m_slot		; cells of the weapon in question that are not there
w_add		= m_count		; cells that are sent, of the slot
w_missing	= m_base		; cells that the one that fires lacks, of the slot
w_rest		= m_line		; the least so far (choose); what is left (complete, send_cells); behind the last line of a list (lines_of)
w_last		= m_row
w_found		= m_uses
w_from		= m_way			; choose: the place that is best. send_cells: 2 * the first cell of a piece. one_weapon: where in a picture's line its code stands
w_source	= m_word
w_size		= m_bits
w_code		= m_x			; codes_begin: where in a picture's line the codes for the room's usual size begin
w_picture	= m_y
w_own		= m_end			; fly_all: cells of the weapon that fired last which its shots show now
w_shown		= m_line		; for `complete`, with w_rest: its cells that its shots show now or in turns, as if it lay at the lower end
w_bursts	= m_bits		; for tail_of: O_BURST of the weapon that comes
w_star		= m_row			; shots_build
w_none		= m_word
; For one pass over all shots: of each of the three, O_LOW, O_HIGH, O_INDEX and the cells that they show
fly_low		= m_count		; and m_base, m_line
fly_high	= m_way			; and m_word, m_bits
fly_index_0	= m_x
fly_index_2	= m_y
fly_index_4	= m_list
fly_cells	= m_row			; and m_uses, m_slot
fly_last	= m_place
.assert fly_low + 4 = m_line && fly_high + 4 = m_bits && fly_cells + 4 = m_slot, error, "three words side by side"

.segment "BWREST1" : far
shots_now:	.res 2 * (EFFECT_AT + TRAIL_COUNT)	; place of the picture of each number, in the bank of the segment PICTURES7
star_tile:	.res 2			; for a shot whose weapon is not in memory any more
ring_tiles:	.res 8			; the ring that a bubble leaves (effect 2), where the room has no cell for it; 0 = its weapon is not there

.segment "SPRITEKEPT" : far
burst_tiles:	.res 8			; a bubble that bursts
weapon_wanted:	.res 2			; weapon * 4 + level + 1 of a shot that was fired and is not of weapon_now; 0 = none
weapon_now:	.res 2			; the one that fired last
weapon_at:	.res 2 * PLACES		; those whose pictures are there
weapon_end:	.res 2 * PLACES		; ... 0 = at the lower end of the slot, 2 = at the upper one, 4 = in the middle
weapon_there:	.res 2 * PLACES		; ... which of the slot's cells have its pictures: bit 0 = cell 5. No cell has two
weapon_fly:	.res 2 * PLACES		; ... and which of these its shots show now or in turns, in this frame
weapon_drawn:	.res 2 * PLACES		; ... shots_now has the pictures of this one from there ...
weapon_drew:	.res 2 * PLACES		; ... and these cells were there then
weapon_age:	.res 2 * PLACES		; ... weapon_clock when it was taken in hand
weapon_clock:	.res 2
weapon_waited:	.res 2			; not 0: this frame was too full for a new weapon
weapon_short:	.res 2			; not 0: weapon_now lacks cells or its colours
weapon_colours:	.res 2 * COLOURS	; as they are in CGRAM from WEAPON_COLOUR on; $8000 = not known

.segment "WEAPONSLOT"		; not beside the rest of the sprites' code: that bank is full. Everything goes in and out with jsl
.a16
.i16
; weapon_turn: in a frame in which cells_wanted is not 0, or the interface has borrowed cells or given them back: what a new weapon
; lacks is sent (new_ones). Changes A, X, Y, the scratch page
weapon_turn:
	jsr new_ones
	rtl
; weapon_room: a room begins (new_room). Changes A, X
weapon_room:
	jsr new_room
	rtl
; weapon_shots: shots_now anew (shots_build). Changes A, X, Y, the scratch page
weapon_shots:
	jsr shots_build
	rtl

; ITS: X, w_its = O_* of the weapon Y (2 * its number among the three). Changes A
.macro ITS
	lda a:.loword(weapon_at),y
	asl
	tax
	lda f:LISTS + .loword(WEAPON_OF),x
	sta <w_its
	tax
.endmacro

; weapon_lend: turning pictures look for a place (turns.s, borrow), and the shots lend them one of two runs of three cells: one that the weapon that fired last does not
; need and that shots in flight do not show, nor any picture that they show in turns. Whoever had pictures there has none any more. Nothing is lent while the interface
; has borrowed cells, or a weapon waits for its colours or has just been fired.
; In:      A = LENT_*: the runs that they do not have yet. D = $3000, any DB.
; Out:     A = the one that they get now, 0 = none; Z = A is 0.
; Changes: A, X, Y, the scratch page.
; Cost:    100 cycles when that weapon needs both; else about 1,000 and 40 for each shot, and 2,500 when somebody loses his.
weapon_lend:
	phb
	pea ^weapon_there * $0101
	plb
	plb
	pha
	lda a:.loword(weapon_wanted)
	ora a:.loword(cells_lent)
	bne @none
	lda a:.loword(weapon_short)	; its colours have not been sent yet. (Cells that it waits for are not lent: it needs them)
	bmi @none
	lda a:.loword(weapon_now)
	beq @its_cells				; nothing has been fired yet
	jsr place_of
	lda #0
	bcs @its_cells
	ITS
	lda f:LISTS + O_ALL,x
	jsr to_slot
@its_cells:
	pha
	jsr @open
	beq @needed
	jsr fly_all
	pla
	ora a:.loword(weapon_fly)
	ora a:.loword(weapon_fly) + 2
	ora a:.loword(weapon_fly) + 4
	pha
	jsr @open
	beq @needed
	plx				; what is in the way: no longer wanted
	sta 1,s
	stz <w_found
	ldx #2 * (PLACES - 1)
@each:
	tya
	and a:.loword(weapon_there),x
	beq @not_in_it
	eor a:.loword(weapon_there),x
	sta a:.loword(weapon_there),x
	inc <w_found
@not_in_it:
	dex
	dex
	bpl @each
	lda <w_found
	beq @lent_run
	jsr shots_change
@lent_run:
	pla
	plb
	ora #0
	rtl
@needed:
	pla
@none:
	pla
	plb
	lda #0
	rtl
@open:	; on the stack: the return address, what is in the way, the runs that are asked for. Out: A = the first run that is free, Y = its cells; Z = there is none
	lda 5,s
	and #LENT_LOW
	beq :+
	lda 3,s
	and #LOW_CELLS
	bne :+
	ldy #LOW_CELLS
	lda #LENT_LOW
	rts
:
	lda 3,s
	and #HIGH_CELLS
	bne @no_run
	ldy #HIGH_CELLS
	lda 5,s
	and #LENT_HIGH
	rts
@no_run:
	lda #0
	rts

; lent_away: A = the cells of the slot that turning pictures have now (turn_lent), a bit each. Keeps X, Y
lent_away:
	lda f:turn_lent
	beq @out
	asl
	bcs @high
	lda #LOW_CELLS
@out:	rts
@high:	bne :+
	lda #HIGH_CELLS
	rts
:
	lda #LOW_CELLS | HIGH_CELLS
	rts

; new_ones: once in each frame, when a weapon has been fired that is not weapon_now, or weapon_now is not complete: it gets what it lacks, if this frame has time for it.
; The interface has its own pictures in some of the cells: then it has to wait. In a room where nobody plays (the credits, the first film, the island) all cells
; of the weapons belong to the room's own sprites: it waits for the next room. And as long as the credits run no weapon is seen in any room: the figures beside the
; list have its cells and its colours, and they came with the room (menu_credits_cells)
; Changes A, X, Y, the scratch page
new_ones:
	lda f:menu_on
	cmp #CREDITS_SCREEN
	beq @not_here
	lda a:.loword(cells_lent)
	bne @not_here
	lda a:.loword(small_glyphs)
	bne @somebody_plays
@not_here:
	rts
@somebody_plays:
	UNLESS_FULL 3, @full		; a new weapon takes 10,000 cycles: not in a full frame, but at the latest in the fourth one behind it
	.if .not STANDS
	lda f:sh_busy
	cmp #TURN_BUSY
	bcc @now
	lda f:step50			; Without a step a frame takes 30,000 less than those around it: that is the place, whatever the last one took.
	ora f:room_waits		; But not in the dark while a new room waits for its own pictures (modes.s, waits): those come first, else it opens a frame later
	bne @full
	.endif
@now:
	stz a:.loword(weapon_waited)
	jsr turn
	ldy #2 * (PLACES - 1)
@same:	; one has lost its cells, and there was no room in this packet for what comes instead: shots_now has to know all the same
	lda a:.loword(weapon_there),y
	cmp a:.loword(weapon_drew),y
	beq :+
	jmp shots_change
:
	dey
	dey
	bpl @same
	rts
@full:
	lda f:room_waits
	cmp #1
	lda a:.loword(weapon_waited)
	adc #0				; there one frame less
	cmp #TURN_WAITS
	bcs @now
	inc a:.loword(weapon_waited)
	rts
; turn: the weapon that was fired (weapon_wanted) becomes weapon_now: it gets a place among the three, its colours and its cells. When none was fired: has weapon_now
; still to wait for cells or colours? Changes A, X, Y, the scratch page
turn:
	jsr fly_all
	lda a:.loword(weapon_wanted)
	bne @fired
	lda a:.loword(weapon_now)	; have the others' shots gone?
	beq @out			; nothing has been fired yet: only the interface has given its cells back
	jsr place_of
	sty <w_at
	lda a:.loword(weapon_short)
	bpl @coloured
	jsr send_colours
	bcs @out
@coloured:
	ldx <w_at
	lda <fly_cells,x		; what its shots show now and in turns
	sta <w_shown
	jmp complete
@out:
	rts
@fired:
	jsr place_of
	bcc @here
	jsr choose
	lda a:.loword(weapon_wanted)
	sta a:.loword(weapon_at),y
	lda #0
	sta a:.loword(weapon_there),y
@here:
	sty <w_at
	stz <w_shown			; not known yet: its shots get one picture now (own_shots), the others that they show in turns in the next frame
	lda #$FFFF
	sta <w_own
	lda a:.loword(weapon_wanted)
	sta a:.loword(weapon_now)
	stz a:.loword(weapon_wanted)
	inc a:.loword(weapon_clock)
	lda a:.loword(weapon_clock)
	sta a:.loword(weapon_age),y
	lda a:.loword(weapon_now)
	; Has it colours that are not there?
	asl
	asl
	adc a:.loword(weapon_now)	; carry is clear
	asl
	tax
	ldy #0
	.repeat COLOURS, k
	lda f:SMALL + .loword(WEAPON_COLOURS) + 2 * k,x
	bmi :+				; it does not use this one
	cmp a:.loword(weapon_colours) + 2 * k
	beq :+
	sta a:.loword(weapon_colours) + 2 * k
	iny
:
	.endrepeat
	ldx a:.loword(weapon_short)
	bmi @its_colours				; the last ones have not been sent yet
	tya
	bne @its_colours
	jmp complete
@its_colours:
	jsr send_colours
	bcs :+
	jmp complete
:
	rts

; place_of: A = a weapon -> Y = 2 * its number among the three, carry clear; carry set = it is not there, and Y is below 0. Keeps A and X
place_of:
	ldy #2 * (PLACES - 1)
@one_of_three:
	cmp a:.loword(weapon_at),y
	beq @found
	dey
	dey
	bpl @one_of_three
	sec
	rts
@found:
	clc
	rts

; fly_all: which cells do the shots in flight show, now or in turns? Out: weapon_fly for each of the three, of the slot, and only those that are there; fly_cells, the same
; counted from the weapon's own first cell, all of them; w_own = the cells of the weapon that fired last, counted in that way, of the pictures that its shots show now.
; Changes A, X, Y, the scratch page. About 1,000 cycles, and 40 for each shot, 85 more when it looks different from the one before it
; OF_THIS: what the pass asks of weapon k. SHOWS_THIS: does the picture belong to weapon k? Then its cells are noted
.macro OF_THIS k
	lda a:.loword(weapon_at) + k
	bne :+
	dec				; no number is as high
	sta <fly_low + k
	bra :++
:
	asl
	tax
	lda f:LISTS + .loword(WEAPON_OF),x
	tax
	lda f:LISTS + O_LOW,x
	sta <fly_low + k
	lda f:LISTS + O_HIGH,x
	sta <fly_high + k
	lda f:LISTS + O_INDEX,x
	sta <.ident(.sprintf("fly_index_%d", k))
:
	stz <fly_cells + k
.endmacro
.macro SHOWS_THIS k			; A = 2 * the number of the picture, and it stays so
	.local @no, @other
	cmp <fly_low + k
	bcc @no
	cmp <fly_high + k
	bcs @no
	phx
	pha
	adc <.ident(.sprintf("fly_index_%d", k))
	tax
	lda f:LISTS,x
	beq @other
	tax
	lda f:LISTS + P_TURN,x
	tsb <fly_cells + k
	cpy #k
	bne @other
	lda f:LISTS + P_CELLS,x
	tsb <w_own
@other:
	pla
	plx
@no:
.endmacro
fly_all:
	OF_THIS 0
	OF_THIS 2
	OF_THIS 4
	stz <w_own
	stz <fly_last
	lda a:.loword(weapon_now)
	jsr place_of
	ldx #SHOT_HEAD_AT
	bra @shot
@all:
	.assert PLACES = 3, error, "fly_all is written for three"
	ldy #2 * (PLACES - 1)
@each:
	lda a:.loword(weapon_at),y
	beq @none
	ITS
	tyx
	lda <fly_cells,x
	jsr to_slot
	and a:.loword(weapon_there),y
@none:
	sta a:.loword(weapon_fly),y
	dey
	dey
	bpl @each
	rts
@shot:
	lda f:SHOT_RECORDS + SH_NEXT,x
	cmp #SHOT_HEAD_AT
	beq @all
	tax
	lda f:SHOT_RECORDS + SH_PICTURE,x
	cmp <fly_last
	beq @shot
	sta <fly_last
	asl
	SHOWS_THIS 0
	SHOWS_THIS 2
	SHOWS_THIS 4
	jmp @shot

; choose: which of the three goes for the weapon weapon_wanted, which is not there, and at which place will that lie? An empty place among the three; else one without a
; shot in flight before one with shots, the last one that fired behind the other, and of two alike the one that fired longer ago.
; In:      fly_all has run. Out: Y, w_at = 2 * the number of the one that goes, w_its = the new one; weapon_end is written, weapon_at not yet.
; Changes: A, X, Y, w_rest, w_last, w_missing, w_add, w_bursts, w_found, w_from.
choose:
	lda #$FFFF
	sta <w_rest
	ldy #2 * (PLACES - 1)
@one:
	lda a:.loword(weapon_at),y
	beq @end
	ldx #0
	lda a:.loword(weapon_fly),y
	beq @no_shots
	ldx #2
@no_shots:
	lda a:.loword(weapon_at),y
	cmp a:.loword(weapon_now)
	bne @not_last
	inx
@not_last:
	cpx <w_rest
	bcc @better
	bne @next
	lda a:.loword(weapon_age),y
	cmp <w_last
	bcs @next
@better:
	stx <w_rest
	lda a:.loword(weapon_age),y
	sta <w_last
	sty <w_at
@next:
	dey
	dey
	bpl @one
	ldy <w_at
@end:	; It gets the place where fewer cells of shots in flight lie; or where fewer cells of others lie; or the end that is not the last one's
	sty <w_at
	stz <w_missing
	stz <w_add
	lda a:.loword(weapon_wanted)
	asl
	tax
	lda f:LISTS + .loword(WEAPON_OF),x
	tax
	lda f:LISTS + O_BURST,x
	sta <w_bursts
	ldy #2 * (PLACES - 1)
@other:
	cpy <w_at
	beq @same_one
	jsr tail_of
	ora a:.loword(weapon_fly),y
	tsb <w_missing
	lda a:.loword(weapon_there),y
	tsb <w_add
@same_one:
	dey
	dey
	bpl @other
	lda a:.loword(weapon_wanted)
	asl
	tax
	lda f:LISTS + .loword(WEAPON_OF),x
	sta <w_its
	jsr lent_away
	tsb <w_add
	lda #$FFFF
	sta <w_rest
	lda a:.loword(weapon_now)
	beq @first_end
	jsr place_of
	lda a:.loword(weapon_end),y
	eor #2
	cmp #4
	bcc @first_end
	lda #0				; the last one lies in the middle
@first_end:
	pha
	jsr try
	pla
	eor #2
	jsr try
	ldx <w_its
	lda f:LISTS + O_MIDDLE,x
	beq :+
	lda #4
	jsr try
:
	ldy <w_at
	lda <w_from
	sta a:.loword(weapon_end),y
	rts

; tail_of: the cells of the tail that the shots of weapon Y leave behind them. 0 when none of its shots flies, or they have no tail; or when the
; weapon that comes has bubbles that burst, or rings (w_bursts): without cells the bubbles would be stars and the rings would not be
; seen, but a tail that has lost some of its cells goes on in the pictures that are left.
; In:      Y = 2 * its number among the three, w_bursts. Out: A = cells of the slot. Keeps Y. Changes X, w_its
tail_of:
	lda <w_bursts
	bne @gives_way
	lda a:.loword(weapon_fly),y
	beq @out
	ITS
	lda f:LISTS + O_TAIL,x
	beq @out
	jsr to_slot
	and a:.loword(weapon_there),y
@out:
	rts
@gives_way:
	lda #0
	rts

; try: is there less in the way of the weapon w_its at place A (weapon_end) than w_rest? Then that is the best one so far: w_from, w_rest. Cells that shots in flight show
; count before all others.
; In:      w_missing = the cells of the slot that shots in flight show, their tails too, w_add = all that others have; w_at.
; Changes A, X, Y, w_found, w_last, and weapon_end of w_at, which the caller sets to w_from at the end
try:
	sta <w_found
	ldy <w_at
	sta a:.loword(weapon_end),y
	ldx <w_its
	lda f:LISTS + O_ALL,x
	jsr to_slot
	pha
	and <w_missing
	jsr @count
	tya
	asl
	asl
	asl
	asl
	sta <w_last
	pla
	and <w_add
	jsr @count
	tya
	ora <w_last			; at most 14
	cmp <w_rest
	bcs :+
	sta <w_rest
	lda <w_found
	sta <w_from
:
	rts
@count:	; Y = how many bits of A are set
	ldy #0
@bit:
	lsr
	bcc :+
	iny
:
	cmp #0
	bne @bit
	rts

; send_colours: the colours of weapon_now (weapon_colours) go into the packet. Out: carry set = no room there, and weapon_short is $8000: they are still to be sent.
; Changes A, X
send_colours:
	lda <up_next			; a room's loader leaves the list full in its darkest packet: one job more would lie on the effects' part behind it
	cmp <up_end
	bcs @later
	lda <up_left
	sec
	sbc #JOB_COST + 2 * COLOURS
	bcc @later
	pha
	; What is sent goes into the packet: the main CPU may still be reading the colours of the weapon before (upload.s: nobody rewrites a job's source)
	lda #2 * COLOURS
	jsl farena_take
	pla
	bcs @later			; there is no room for them
	sta <up_left
	.repeat COLOURS, k
	lda a:.loword(weapon_colours) + 2 * k
	sta a:2 * k,x
	.endrepeat
	txa
	ldx <up_next
	sta a:0,x
	lda #^weapon_colours		; the packet's bank, too, and UP_CGRAM = 0 above it
	.assert ^weapon_colours = $40, error, "the packets lie in bank $40"
	sta a:2,x
	lda #WEAPON_COLOUR
	sta a:4,x
	lda #2 * COLOURS
	sta a:6,x
	txa
	clc
	adc #JOB_BYTES
	sta <up_next
	clc
	rts
@later:
	lda #$8000
	sta a:.loword(weapon_short)
	sec
	rts

; complete: the weapon w_at gets the cells that it lacks, but for those that shots of the others show. The tail behind them stays too,
; but it gives way to what the weapon's own shots show now or in turns (w_shown): so the flames behind fireballs do not vanish for a missile's burst, and a blade that has been thrown turns.
; When not all can be had, those cells come first that a shot of its own needs for a whole picture.
; In:      w_at, w_own (fly_all), w_shown. Out: weapon_short = the cells of the slot that it still lacks; weapon_there and shots_now, when something was sent.
; Changes: A, X, Y, the scratch page.
complete:
	ldy <w_at
	ITS
	lda f:LISTS + O_BURST,x
	sta <w_bursts
	lda f:LISTS + O_ALL,x
	jsr to_slot
	eor #$FFFF
	ora a:.loword(weapon_there),y
	eor #$FFFF
	sta <w_missing
	bne :+
	jmp @whole
:
	sta <w_add
	lda <w_shown
	jsr to_slot
	eor #$FFFF
	sta <w_shown
	ldy #2 * (PLACES - 1)
@other:
	cpy <w_at
	beq @same_one
	jsr tail_of
	and <w_shown
	ora a:.loword(weapon_fly),y
	trb <w_add
@same_one:
	dey
	dey
	bpl @other
	; A shot that has just been fired comes before those that fly already
	ldy <w_at
	ITS
	lda a:.loword(weapon_there),y
	ora <w_add
	jsr from_slot
	eor #$FFFF
	sta <w_lack
	and <w_own			; do all its shots have a whole picture?
	beq @new_cells
	jsr own_shots
	ldy <w_at
	jsr to_slot
@new_cells:
	ora <w_add
	and <w_missing
	beq @wait
	sta <w_add
	jsr send_cells
	bcs @wait
	lda f:turn_lent
	beq :+
	lda <w_add
	jsl turn_lose
:
	lda <w_add
	eor #$FFFF
	sta <w_rest
	ldx #2 * (PLACES - 1)
@takes_them:
	lda a:.loword(weapon_there),x
	and <w_rest
	sta a:.loword(weapon_there),x
	dex
	dex
	bpl @takes_them
	ldy <w_at
	lda a:.loword(weapon_there),y
	ora <w_add
	sta a:.loword(weapon_there),y
	lda <w_add
	eor #$FFFF
	and <w_missing
	sta a:.loword(weapon_short)
	jmp shots_change
@wait:
	lda <w_missing
	sta a:.loword(weapon_short)
	rts
@whole:
	stz a:.loword(weapon_short)
	rts

; to_slot: A = a bit for each cell of a weapon -> a bit for each cell of the slot, where that weapon lies (weapon_end). from_slot: the way back.
; In:      Y = 2 * its number among the three, w_its = the same weapon. Out: A, and Z = A is 0. Keeps Y. Change X
to_slot:
	ldx a:.loword(weapon_end),y
	beq @same
	pha
	txa				; 2 or 4
	clc
	adc <w_its
	tax
	lda f:LISTS + O_FIRST - 2,x
	cmp #8
	bcc @below_8
	sbc #8
	tax
	pla
	xba				; 8 at once
	and #$FF00
	bra @one_up
@below_8:
	tax
	pla
@one_up:
	dex
	bmi @same
	asl
	bra @one_up
@same:
	cmp #0
	rts
from_slot:
	ldx a:.loword(weapon_end),y
	beq @same
	pha
	txa				; 2 or 4
	clc
	adc <w_its
	tax
	lda f:LISTS + O_FIRST - 2,x
	cmp #8
	bcc @below_8
	sbc #8
	tax
	pla
	xba
	and #$00FF
	bra @one_down
@below_8:
	tax
	pla
@one_down:
	dex
	bmi @same
	lsr
	bra @one_down
@same:
	cmp #0
	rts

; find: A = 2 * the number of a picture -> X = P_* of the weapon w_its, carry clear; carry set = it has no such picture. Keeps Y. Changes A
find:
	ldx <w_its
	cmp f:LISTS + O_LOW,x
	bcc @none
	cmp f:LISTS + O_HIGH,x
	bcs @out
	adc f:LISTS + O_INDEX,x
	tax
	lda f:LISTS,x
	beq @none
	tax
	clc
@out:
	rts
@none:
	sec
	rts

; own_shots: which cells of w_lack does the weapon w_its need all the same, because one of its shots has no whole picture, not even one of those that it shows in turns?
; Out:     A, w_picture = cells of the weapon; w_lack without them. Changes A, X, w_last, w_found. Keeps Y
own_shots:
	stz <w_picture
	stz <w_last
	ldx #SHOT_HEAD_AT
@shot:
	lda f:SHOT_RECORDS + SH_NEXT,x
	cmp #SHOT_HEAD_AT
	beq @all
	tax
	lda f:SHOT_RECORDS + SH_PICTURE,x
	cmp <w_last
	beq @shot
	sta <w_last
	asl
	phx
	jsr find
	bcs @next
	stx <w_found
@turn:
	lda f:LISTS + P_CELLS,x
	and <w_lack
	beq @next
	lda f:LISTS + P_NEXT,x
	tax
	cpx <w_found
	bne @turn
	lda f:LISTS + P_CELLS,x
	tsb <w_picture
	trb <w_lack
@next:
	plx
	bra @shot
@all:
	lda <w_picture
	rts

; send_cells: the cells w_add of the slot for the weapon Y = w_at, w_its.
; Cells side by side in a row of sprite memory go in one piece of upper halves and one of lower halves.
; Out:     carry set = no room for all of them in this packet, and nothing was sent. Changes A, X, Y, w_rest, w_from, w_source, w_size
send_cells:
	lda <up_left
	pha
	lda <up_next
	pha
	lda a:.loword(weapon_end),y
	beq @from_first
	clc
	adc <w_its
	tax
	lda f:LISTS + O_FIRST - 2,x
@from_first:
	ldx <w_its
	xba
	lsr
	lsr
	eor #$FFFF
	sec
	adc f:LISTS + O_SOURCE,x	; as if it began with the slot's first cell: 64 bytes less for each before its own
	sta <w_source
	lda <w_add
	sta <w_rest
	ldx #0				; 2 * cell
@look:
	lda <w_rest
	bne :+
	jmp @sent
:
	lsr
	sta <w_rest
	bcs @run
	inx
	inx
	bra @look
@run:	; as many cells as lie side by side: up to one that is not wanted or the end of a row
	stx <w_from
@more:
	inx
	inx
	lda f:cell_place,x
	and #$01FF			; the first cell of a row, or behind the last one?
	beq @piece
	lda <w_rest
	lsr
	bcc @piece
	sta <w_rest
	bra @more
@piece:	; w_from to X: two jobs, for the upper and the lower halves
	txa
	sec
	sbc <w_from
	asl
	asl
	asl
	asl
	asl
	sta <w_size			; of one half
	asl
	adc #2 * JOB_COST		; carry is clear
	eor #$FFFF
	sec
	adc <up_left
	sta <up_left
	sec
	sbc a:.loword(leave)
	bmi @full
	ldy <up_next
	tya
	clc
	adc #2 * JOB_BYTES
	sta <up_next
	sbc <pkt_base			; one less: carry is clear
	cmp #LIST_END
	bcs @full
	phx
	ldx <w_its
	lda f:LISTS + O_BANK,x
	sta a:2,y
	sta a:JOB_BYTES + 2,y
	lda <w_from
	asl
	asl
	asl
	asl
	asl
	clc
	adc <w_source
	sta a:0,y
	clc
	adc f:LISTS + O_LOWER,x
	sta a:JOB_BYTES,y
	ldx <w_from
	lda f:cell_place,x
	sta a:4,y
	clc
	adc #16 * 16
	sta a:JOB_BYTES + 4,y
	lda <w_size
	sta a:6,y
	sta a:JOB_BYTES + 6,y
	plx
	jmp @look
@sent:
	pla
	pla
	clc
	rts
@full:
	pla
	sta <up_next
	pla
	sta <up_left
	sec
	rts
cell_place:	; in VRAM. The first cell of a row: a multiple of $0200. Behind the last cell stands one, too
	.repeat CELLS, k
	.word VRAM_OBJ + ((FIRST_CELL + k) >> 3) * 32 * 16 + ((FIRST_CELL + k) & 7) * 2 * 16
	.endrepeat
	.word 0

; shots_build: shots_now for the weapons that are there, all of it: about 5,000 cycles, for a new room and when the interface borrows cells or gives them back.
; shots_change: the same when only the weapons have changed since the last time: 1,300 to 2,500 cycles. What was not of one of them is a star already.
; Both also say where a missile's burst lies (smoke_rows). Change A, X, Y, the scratch page
shots_build:
	jsr codes_begin
	phb
	pea $4141
	plb
	plb
	lda <w_star			; the star for every shot ...
	ldy #(EFFECT_AT & ~7) * 2
	sec
@stars:
	.repeat 8, k
	sta a:.loword(shots_now) + 2 * k,y
	.endrepeat
	tya
	sbc #16				; carry is set as long as Y was not below 0
	tay
	lda <w_star
	bcs @stars
	lda <w_none			; ... nothing for a trail: the first ones have just got one star too many
	ldy #2 * (TRAIL_COUNT - 4)
@trails:
	.repeat 4, k
	sta a:.loword(shots_now) + 2 * (EFFECT_AT + k),y
	.endrepeat
	dey
	dey
	dey
	dey
	dey
	dey
	dey
	dey
	bpl @trails
	.assert (EFFECT_AT & 7) = 7 && (TRAIL_COUNT & 3) = 0, error, "shots_build: the loops write rows of 8 and of 4"
	lda f:LISTS + 2,x		; ... and nothing for number 0. X as codes_begin leaves it
	sta <w_found			; ... nor for the empty ones: the Snake's first level blinks. The list ends with number 0
	ldx #0
@empty_ones:
	lda f:SHOTS_EMPTY,x		; 2 * number
	tay
	lda <w_found
	sta a:.loword(shots_now),y
	inx
	inx
	tya
	bne @empty_ones
	plb
	bra shots_all
shots_change:
	jsr codes_begin
	; A star for what a weapon showed that is not there any more, or has lost or got cells
	ldy #2 * (PLACES - 1)
@old:
	lda a:.loword(weapon_drawn),y
	beq @kept
	cmp a:.loword(weapon_at),y
	bne @gone
	lda a:.loword(weapon_drew),y
	cmp a:.loword(weapon_there),y
	beq @kept
	lda a:.loword(weapon_drawn),y
@gone:
	phy
	jsr lines_of
	phb
	pea ^WEAPON_OF * $0101
	plb
	plb
	clc
@star:
	ldx a:P_NUMBER,y
	lda <w_star
	cpx #2 * EFFECT_AT
	bcc :+
	lda <w_none
	clc
:
	sta f:shots_now,x
	tya
	adc #P_BYTES
	tay
	cpy <w_rest
	bcc @star
	plb
	ply
@kept:
	dey
	dey
	bpl @old
shots_all:	; those that are there. The last one that fired comes behind the others: what both have shows its tiles
	ldy #2 * (PLACES - 1)
@each:
	lda a:.loword(weapon_there),y
	sta a:.loword(weapon_drew),y
	lda a:.loword(weapon_at),y
	sta a:.loword(weapon_drawn),y
	cmp a:.loword(weapon_now)
	beq @last_one
	phy
	jsr one_weapon
	ply
@last_one:
	dey
	dey
	bpl @each
	lda a:.loword(weapon_now)
	jsr place_of
	jsr one_weapon

; smoke_rows: a missile's burst is smoke of the pool (type 4 with the direction up) with pictures in the cells of its weapon: which ones, or none? pool_smoke_up gets 0 =
; none, else 1 + the weapon's number from the first missiles on, + SMOKE_WEAPONS at the upper end, + 2 * SMOKE_WEAPONS where sprites of 8 pixels are usual.
; Changes A, X, Y, w_its
smoke_rows:
	ldy #2 * (PLACES - 1)
@each:
	lda a:.loword(weapon_at),y
	sec
	sbc #SMOKE_FIRST
	cmp #SMOKE_WEAPONS
	bcs @next
	pha
	ITS
	jsr not_there
	jsr from_slot
	ldx <w_its
	and f:LISTS + O_SMOKE,x
	bne @lost
	pla
	ldx a:.loword(weapon_end),y	; no missile ever lies in the middle
	beq @lower_end
	clc
	adc #SMOKE_WEAPONS
@lower_end:
	ldx a:.loword(small_usual)
	beq @size_16
	clc
	adc #2 * SMOKE_WEAPONS
@size_16:
	inc
	bra @rows
@lost:
	pla
@next:
	dey
	dey
	bpl @each
	lda #0
@rows:
	jsl pool_smoke_up
	rts

; not_there: Y = 2 * the number of a weapon among the three -> A = the cells of the slot without a picture of it, those that the interface has borrowed among them.
; Keeps Y. Changes X
not_there:
	ldx #0
	lda a:.loword(cells_lent)
	lsr
	bcc :+
	ldx #$0380
:
	lsr
	txa
	bcc :+
	ora #$3C00
:
	eor #$FFFF
	and a:.loword(weapon_there),y
	eor #$FFFF
	rts

; one_weapon: where the pictures of one weapon are goes into shots_now, and those of its bubbles and rings into burst_tiles and ring_tiles. A picture that lacks a cell
; gets the next whole one of those that such a shot shows in turns; when there is none, what stands in shots_now stays: the star, or nothing for a trail.
; In:      Y = 2 * its number among the three, w_code (codes_begin). Changes A, X, Y, w_its, w_from, w_found, w_lack, w_rest
one_weapon:
	lda a:.loword(weapon_there),y
	bne @has_cells
	rts				; nothing of it is there
@has_cells:
	jsr not_there
	pha
	lda a:.loword(weapon_end),y
	clc
	adc <w_code
	sta <w_from			; where in a picture's line its code stands
	lda a:.loword(weapon_at),y
	phy
	jsr lines_of
	sty <w_found
	ply
	pla
	jsr from_slot
	ldx <w_its
	and f:LISTS + O_ALL,x
	sta <w_lack
	lda f:LISTS + O_BURST,x
	beq @pictures
	and <w_lack
	bne @pictures
	lda a:.loword(weapon_end),y	; 8 bytes for each place
	asl
	asl
	adc <w_its			; carry is clear
	tax
	lda f:LISTS + O_BURSTS,x
	beq @rings				; the Spur has a ring, but no bubbles
	.repeat 4, k
	lda f:LISTS + O_BURSTS + 2 * k,x
	sta a:.loword(burst_tiles) + 2 * k
	.endrepeat
@rings:
	.repeat 4, k
	lda f:LISTS + O_RINGS + 2 * k,x
	sta f:ring_tiles + 2 * k
	.endrepeat
@pictures:	; w_found = the first line of a picture, w_rest = behind the last one (lines_of)
	lda <w_found
	ldx <w_lack
	bne @picture
	tay
	phb
	pea ^WEAPON_OF * $0101
	plb
	plb
	clc
@whole:	; all of its cells are there: 30 cycles for each picture
	ldx a:P_NUMBER,y
	lda (<w_from),y
	sta f:shots_now,x
	tya
	adc #P_BYTES
	tay
	cpy <w_rest
	bcc @whole
	plb
	rts
@picture:
	tax
	stx <w_found
	lda f:LISTS + P_NUMBER,x
	tay
	bra @look
@turn:	; not whole: another one that such a shot shows
	lda f:LISTS + P_NEXT,x
	tax
	cpx <w_found
	beq @next			; there is none
@look:
	lda f:LISTS + P_CELLS,x
	and <w_lack
	bne @turn
	txa
	clc
	adc <w_from
	tax
	lda f:LISTS,x
	tyx
	sta f:shots_now,x
@next:
	lda <w_found
	clc
	adc #P_BYTES
	cmp <w_rest
	bne @picture
	rts

; codes_begin: before shots_now is written: no weapon has bubbles or rings yet. Out: w_star, w_none = the code of the star, and of nothing for a trail; w_code = where in a
; picture's line the codes stand; X = SHOT_CODES of the room's usual size. Changes A
codes_begin:
	lda a:.loword(small_star)
	sta f:star_tile
	ora #$3000			; an effect: in front of all, art.IN_FRONT
	ldx #6				; no weapon with bubbles that burst: they are stars, too
@bubbles:
	sta a:.loword(burst_tiles),x
	dex
	dex
	bpl @bubbles
	lda #0				; ... and their rings are not drawn
	.repeat 4, k
	sta f:ring_tiles + 2 * k
	.endrepeat
	lda a:.loword(small_usual)	; 1 = 8x8
	beq @size_known
	lda #ENDS
@size_known:
	clc
	adc #P_CODE
	sta <w_code
	lda a:.loword(small_usual)
	asl
	asl
	asl
	adc #.loword(SHOT_CODES)	; carry is clear
	tax
	lda f:LISTS,x
	sta <w_star
	lda f:LISTS + 4,x
	sta <w_none
	rts

; lines_of: A = a weapon -> w_its = O_*, Y = its first P_*, w_rest = behind the last one. Changes A, X
lines_of:
	asl
	tax
	lda f:LISTS + .loword(WEAPON_OF),x
	sta <w_its
	tax
	clc
	adc #O_PICTURES
	tay
	lda f:LISTS + O_END,x
	sta <w_rest
	rts

; sprites_weapon: a shot was made. Are its pictures there? When it is not of the weapon that fired last they are wanted:
; sprites_send of the same frame sends what is missing.
; In:      A = the shot's type. Any D, any DB. Changes A, X; weapon_wanted, cells_wanted.
; Cost:    36 cycles with the call, 8 more when they are wanted.
sprites_weapon:
	cmp #HER_SHOT
	beq @no_change				; Curly's: those are the room's (cells.s)
	tax
	lda f:SMALL + .loword(SHOT_USES),x
	and #$00FF
	beq @no_change				; it has no picture
	cmp f:weapon_now
	beq @no_change
	sta f:weapon_wanted
	sta f:cells_wanted
@no_change:
	rtl

; new_room: a room begins. Nothing is there any more, colours neither, and the weapon that fired last is wanted again. Changes A, X
new_room:
	ldx #2 * (PLACES - 1)
@weapons:
	stz a:.loword(weapon_at),x
	stz a:.loword(weapon_there),x
	dex
	dex
	bpl @weapons
	stz a:.loword(weapon_short)
	lda #$8000
	ldx #2 * (COLOURS - 1)
@no_colours:
	sta a:.loword(weapon_colours),x
	dex
	dex
	bpl @no_colours
	lda a:.loword(weapon_now)
	beq @none_fired
	sta a:.loword(weapon_wanted)
	stz a:.loword(weapon_now)
@none_fired:
	rts
