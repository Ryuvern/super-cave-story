; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Turning pictures: a kind of thing of which many are on the screen, each with a picture of its own: crystals, hearts, missiles, rings, rising words. The original
; draws each from its own clock. In the rooms where not all of their pictures fit at once they are kept as whoever shows them needs them.
;
; A key is one picture of such a kind in the room. turn_tile says where it is, and the code of the picture looks there, writes into turn_seen that it was shown, and asks
; for nothing else (TURN_PICTURE in loop.inc, TURN_EFFECT in small.inc), so a copy whose picture is there costs less than one with a slot. Only when it is not there
; `turn_ask` looks for a place: cells that nobody else has now. Those are the homes, which places.txt keeps free for them, and all that only near sprites and slots use, as
; long as those are away, and in some rooms cells that the shots lend (`borrow`).
; Two thirds of its work begin behind the frame before (turn_early): how long nobody has shown what is there, and the place for the key that comes first in the next frame.
;
; The room's tables are made by loads.py (turn_lines): TURN_*, TC_*, TK_*, TG_* in slots.inc.
; SA-1, A16, X16. What others call: any DB, and D = $3000 unless a line says that any D will do; both stay as they were. Inside: D = $3000, DB = $41.
; A, X, Y are lost unless a line says otherwise, and the scratch page (slots.s) in turn_begin, turn_early and turn_ask.
.include "draw.inc"
.include "slots.inc"
.p816
.import ROOM_TURNS : far, TURN_COLOURS : far, DARK_COLOUR : far
.import send_list, send_first
.import ROOM_SMALL : far, quote_shown : far
.import sprites_there : far, load_later : far, slots_used : far
.importzp m_list, m_place, m_base, m_line, m_count, m_uses, m_slot, m_way, m_word, m_bits, m_x, m_y, m_same, m_any, m_twin, m_drop, m_first, m_object
.import weapon_lend : far
.export turn_lent : far, turn_lose : far
.export turn_ask : far, turn_begin, turn_room, turn_clear, turn_way, turn_hold
.export turn_tile : far, turn_seen : far, turn_cells : far

PAGE		= $3000
LOADS		= ^ROOM_TURNS << 16
SMALL		= ^ROOM_SMALL << 16	; the bank of the effects' pictures
; Other names for the scratch page: nothing here is called in the middle of what uses them (slots.s)
m_key		= m_uses		; 2 * the key that is wanted
m_group		= m_slot		; TG_* of its kind
m_best		= m_way			; the place that would do: its cell line's number * 2, $FFFF = none
m_part		= m_word		; ... and which quarter of it, * 2
m_old		= m_bits		; how long nobody has shown what is there
m_cell		= m_x			; 2 * the number of the cell that is looked at
m_end_cell	= m_y			; 2 * how many the room has
m_lines		= m_same		; TC_* of the room's first cell
m_oldest	= m_any			; how long nobody has shown what lies at m_best, 0 = it is empty. When it is not 0, m_drop is the quarter there and not m_part
m_ways		= m_twin		; where a list of cells side by side goes on
m_force		= m_first		; not 0: also what was shown in the last frame

OBJ		= .loword(RECORDS)
VRAM_OBJ	= $4000			; where sprite memory begins in VRAM
LENT		= 1			; in turn_seen: shown in place of another picture
AWAKE		= 16			; so many frames after a question somebody looks what was shown
AWAKE_WORD	= 120			; ... after a word's: longer than it is there
WORD_GONE	= 6			; frames after which a word is over: it blinks, two frames each
NONE		= $FFFF
OLD_MOST	= $7FFF

; What is kept, in bank $41: the tables behind the end of the largest room (Oside) in WALL_MAP, which ends at $41:9551; in every other room nothing lies there either
TURN_KEPT	= $419552
turn_tile	= TURN_KEPT			; tile word, 0 = it is not there
turn_seen	= turn_tile + 2 * TURN_KEYS_MOST	; not 0: shown since turn_begin
turn_age	= turn_seen + 2 * TURN_KEYS_MOST	; frames since then
turn_where	= turn_age + 2 * TURN_KEYS_MOST		; 8 * its cell + 2 * its quarter; whole cells: $8000 + 8 * the first one, + 1 when there are several
turn_cells	= turn_where + 2 * TURN_KEYS_MOST	; 2 + 2 * the key in each quarter, 0 = none. A picture that takes whole cells stands in the first quarter of each
turn_at		= turn_cells + 8 * TURN_CELLS_MOST	; the room's TURN_*, 0 = it has none
turn_awake	= turn_at + 2
turn_full	= turn_awake + 2		; bits of TG_BIT: in this frame there is nothing more to be had for kinds of this size
turn_claim	= turn_full + 2			; 2 + 2 * the key that comes first in the next frame: its kind has nothing to show
turn_colour	= turn_claim + 2		; list of the colour of the last word that has one of its own
turn_plain	= turn_colour + 2		; 2 words, not 0: this picture of LEVEL DOWN does without its colour
turn_asks	= turn_plain + 4		; counts
turn_sent	= turn_asks + 2
turn_poor	= turn_sent + 2			; ... so many times another picture was shown, or none
TURN_BYTES	= turn_poor + 2 - TURN_KEPT
; ... and behind them what draw_fair keeps (draw.s, AGAIN), DARK_ASKED and this
turn_held	= DARK_ASKED + 2			; the cells that are kept for a slot, a bit each; 0 = none
turn_held_for	= turn_held + 2			; ... for so many frames
turn_wish	= turn_held + 4			; the cells that the last slot did not get ...
turn_wish_of	= turn_held + 6			; ... and whose it would have been
turn_lent	= turn_held + 8			; LENT_*: which of the shots' cells turning pictures have now
turn_want	= turn_held + 10		; not 0: somebody found no place in the last frame
LEND_BUSY	= 135000 / 16			; behind a frame that took so long the shots lend nothing: they are looked through for it
FRAME_BUSY_AT	= $003120			; sh_busy of the platform: what the last frame took, in 16 cycles
HELD_MOST	= 4				; so many frames: he asks in every frame in which he is seen
.assert TURN_KEPT >= $414C00 + 18769 && TURN_KEPT + TURN_BYTES = LAST_KEPT, error, "What turns.s keeps: behind Oside's walls and before what draw.s keeps"
KEPT_END	= turn_want + 2
.assert KEPT_END <= $4197CE, error, "The word behind it is the engine's (sight_near, step.s)"
; src/join/agree.s and agree_platform.s hold these numbers against their owners': the build stops when they differ
.export turns_say_vram : far = VRAM_OBJ, turns_say_busy : far = FRAME_BUSY_AT, turns_say_end : far = KEPT_END

; Here DB is their bank ($41: IN_41); what is called from here wants the loader's ($40: IN_40). Whoever uses one of them has put his own DB on the stack before
.macro IN_41
	pea $4141
	plb
	plb
.endmacro
.macro IN_40
	pea $4040
	plb
	plb
.endmacro

.ifdef SPARE_WORK
.export turn_early
.segment "BWREST2" : far
turn_ready:	.res 2			; what turn_early has done, 0 = nothing: READY_AGED, and for turn_claim READY_NONE, or READY_PLACE with m_best and m_part * READY_PART
READY_AGED	= 1
READY_PART	= $1000			; m_part is 0 to 6
READY_BEST	= $01FE
READY_NONE	= $0800
READY_PLACE	= $8000
.assert 2 * TURN_CELLS_MOST <= READY_BEST, error, "READY_BEST"
.endif

.segment "SPRITECODE"
.a16
.i16

; turn_room: a room begins: nothing that turns is anywhere, and what the shots could lend is theirs. Behind the clearing of the loader's own words (slots_used).
; In:      A = the room's number. Any D. Changes A, X, Y
turn_room:
	phb
	IN_41
	.ifdef SPARE_WORK
	stz a:.loword(turn_ready)
	.endif
	ldx #KEPT_END - TURN_KEPT - 2	; with what draw_fair keeps (draw.s)
@forget_all:
	stz a:.loword(TURN_KEPT),x
	dex
	dex
	bpl @forget_all
	asl
	tax
	lda f:LOADS + .loword(ROOM_TURNS),x
	sta a:.loword(turn_at)
	beq @out
	; Quarters that something else has for ever: a key that everybody sees at all times
	tax
	lda f:LOADS + TURN_TAKEN,x
	tax
	lda #LENT
	sta a:.loword(turn_seen) + 2 * (TURN_KEYS_MOST - 1)
@each:
	lda f:LOADS,x
	bmi @out
	inx
	inx
	tay
	lda #2 * TURN_KEYS_MOST
	sta a:.loword(turn_cells),y
	bra @each
@out:
	lda a:.loword(turn_at)
	beq @none
	tax
	lda f:LOADS + TURN_LENDS,x	; the shots' cells are theirs for now
	ora f:slots_used + 4
	sta f:slots_used + 4
@none:
	plb
	rts

; turn_lose: the shots need cells themselves that they had lent, or the interface does: what turns there is gone. Before anything is drawn in this frame.
; In:      A = LOW_CELLS, HIGH_CELLS or both. Any D. Changes A, X, Y
turn_lose:
	phb
	IN_41
	pha
	and #LOW_CELLS
	beq @not_low
	lda #LENT_LOW
	ldx #0
	jsr lose
@not_low:
	pla
	and #HIGH_CELLS
	beq @not_high
	lda #LENT_HIGH
	ldx #8 * LENT_CELLS / 2
	jsr lose
@not_high:
	plb
	rtl
lose:	; A = the run's bit (LENT_LOW, LENT_HIGH), X = 8 * its first cell, counted from the first of those that the shots lend
	bit a:.loword(turn_lent)
	beq @out
	trb a:.loword(turn_lent)
	ora f:slots_used + 4
	sta f:slots_used + 4
	phx
	ldx a:.loword(turn_at)
	lda f:LOADS + TURN_CELLS,x
	asl
	asl
	adc 1,s				; carry is clear
	sbc #8 * LENT_CELLS - 1
	plx
	tax
	.repeat LENT_CELLS / 2, k
	jsr empty_cell
	.if k < LENT_CELLS / 2 - 1
	txa
	clc
	adc #8
	tax
	.endif
	.endrepeat
@out:	rts


; turn_begin: once in each frame, before anything is sent or drawn: which keys did the last frame show? And the key that found no place there (turn_claim) gets one now,
; before the others ask. Also colours: the small core's dark blue (DARK_ASKED), and those of the rising words. 17 cycles as long as nobody asks.
; Changes: A, X, Y, the scratch page.
turn_begin:
	lda f:turn_awake
	ora f:DARK_ASKED
	bne :+
	rts
:
	phb
	IN_41
	lda a:.loword(DARK_ASKED)	; one of the small cores beside the Undead Core goes dark: a colour that Misery had
	beq @no_colour
	lda f:LOADS + .loword(DARK_COLOUR)
	tax
	stz <m_place
	IN_40
	jsr send_list
	IN_41
	bcs @no_colour				; not in this packet
	stz a:.loword(DARK_ASKED)
@no_colour:
	lda a:.loword(turn_awake)
	beq @out_1
	dec a:.loword(turn_awake)
	stz a:.loword(turn_full)
	lda a:.loword(turn_held)
	beq @not_held
	inc a:.loword(turn_held_for)
	lda a:.loword(turn_held_for)
	cmp #HELD_MOST
	bcc @not_held
	jsr let_held			; he does not ask any more
@not_held:
	.ifdef SPARE_WORK
	lda a:.loword(turn_ready)	; bit 0
	lsr
	bcs @aged
	.endif
	jsr turns_age
@aged:
	jsr plain_ends
	lda a:.loword(turn_awake)	; the colour of a word once more from time to time: a fade writes all palettes anew
	and #7
	bne @no_word
	lda a:.loword(turn_colour)
	beq @no_word
	tax
	stz <m_place
	IN_40
	jsr send_list
	IN_41
@no_word:
	lda a:.loword(turn_want)
	beq :+
	jsr borrow
:
	lda a:.loword(turn_claim)
@out_1:	bne :+
	jmp @out
:
	stz a:.loword(turn_claim)
	dec
	dec
	tax
	lda a:.loword(turn_tile),x
	beq :+
	jmp @out
:
	stx <m_key
	lda #1
	sta <m_force
	jsr find_line
	cpx #2 * KEY_WORDS_END
	bcs @place_too
	jsr word_colour
	bcs @out
@place_too:
	.ifdef SPARE_WORK
	lda a:.loword(turn_ready)
	bit #READY_PLACE | READY_NONE
	beq @search
	bpl @out			; there was none, and nothing has gone since
	and #READY_BEST
	sta <m_best
	sta <m_cell
	jsr is_free			; it still has to be so: nobody's but a turning picture's
	bcs @search
	lda a:.loword(turn_ready)
	and #7 * READY_PART
	xba
	lsr
	lsr
	lsr
	lsr
	sta <m_part
	stz <m_oldest
	bra @send
@search:
	.endif
	jsr find_place
	bcs @out
@send:
	jsr send_key
@out:
	.ifdef SPARE_WORK
	stz a:.loword(turn_ready)
	.endif
	plb
	rts

; turns_age: which keys have been shown since the last time? Those are 0 frames old, all others get a frame older.
; One that only stood in for another (LENT) gets older, too.
; DB = $41. Changes A, X
turns_age:
	ldx a:.loword(turn_at)
	lda f:LOADS + TURN_KEYS,x
	tax				; 2 * how many
@each:
	dex
	dex
	bmi @out
	lda a:.loword(turn_tile),x
	beq @each
	lda a:.loword(turn_seen),x
	stz a:.loword(turn_seen),x
	cmp #LENT + 1
	bcs @new
	lda a:.loword(turn_age),x
	inc
	bpl :+
	dec
:
	sta a:.loword(turn_age),x
	bra @each
@new:
	stz a:.loword(turn_age),x
	bra @each
@out:
	rts

.ifdef SPARE_WORK
; turn_early: behind the frame, from sprites_scan: what turn_begin would find at the head of the next one: the ages, and the place for turn_claim (turn_ready). Nothing is
; sent and no cell changes hands. When a frame comes without turn_begin (a screen, a door) this stays as it is and is not done twice. Changes A, X, Y and the scratch page
turn_early:
	lda f:turn_awake
	beq @none
	lda f:turn_ready
	beq @to_do
@none:	rts
@to_do:
	phb
	IN_41
	jsr turns_age
	lda #READY_AGED
	sta a:.loword(turn_ready)
	lda a:.loword(turn_claim)
	beq @out
	dec
	dec
	tax
	cpx #2 * KEY_WORDS_END		; a word has a colour to ask for first
	bcc @out
	lda a:.loword(turn_tile),x
	bne @out
	stx <m_key
	lda #1
	sta <m_force
	jsr find_line
	ldx <m_group
	lda f:LOADS + TG_CELLS,x	; the few that need several cells side by side
	bne @out
	jsr find_place
	lda #READY_NONE | READY_AGED
	bcs @found
	lda <m_oldest			; as send_key
	beq @its_quarter
	lda <m_drop
	sta <m_part
@its_quarter:
	lda <m_part
	asl
	asl
	asl
	asl
	xba
	ora <m_best
	ora #READY_PLACE | READY_AGED
@found:
	sta a:.loword(turn_ready)
@out:
	plb
	rts
.endif

; borrow: somebody found no place in the last frame (turn_want). Do the shots have three cells side by side that the weapon in his hand does not need, and that no shot in
; flight shows? Then they are lent: turn_lent has the run, and its bit in slots_used goes, so is_free finds them. Changes A, X, Y, the scratch page
borrow:
	stz a:.loword(turn_want)
	lda f:FRAME_BUSY_AT
	cmp #LEND_BUSY
	bcs @out
	lda f:slots_used + 4
	and #LENT_LOW | LENT_HIGH	; the runs that are still theirs. 0 = both are lent, or the room has places enough
	beq @out
	jsl weapon_lend
	beq @out
	.ifdef SPARE_WORK
	pha
	lda #READY_AGED			; now there is more than turn_early could see
	sta a:.loword(turn_ready)
	pla
	.endif
	tsb a:.loword(turn_lent)
	eor #$FFFF
	and f:slots_used + 4
	sta f:slots_used + 4
@out:	rts

; ask_quote: turn_ask for the effect of drowned Quote, whose picture is not in his cell (QUOTE_PICTURE, small.inc): it is sent now.
; In:      draw_at = where that picture's code goes on, D = DRAW_D: the list stands behind the number TURN_QUOTE there. Out: carry set: no room. Keeps Y
ask_quote:
	ldx <draw_at			; draw_ready
	lda f:SMALL - (TURN_READY - 2),x
	phy
	phd
	phb
	pea PAGE
	pld
	IN_40
	sta <m_list
	tax
	lda #VRAM_OBJ
	sta <m_place
	jsr send_first
	bcs @back_again
	lda <m_list
	sta a:.loword(quote_shown)	; his usual picture is gone
@back_again:	plb
	pld
	ply
	rtl

; turn_ask: object or effect Y wants to show a key, and it is not there. When this frame has time and room for it, it is sent now; else another one of its kind is shown.
; In:      X = 2 * the key (TURN_QUOTE: ask_quote), Y = the object or effect. Any D; DB = $40 for an object.
; Out:     carry clear: X = 2 * the key that can be shown now, the same one or another of its kind; for an object A = the row of that picture.
;          Set: there is nothing to show.
; Changes: A, X, the scratch page. Keeps Y.
turn_ask:
	cpx #TURN_QUOTE
	beq ask_quote
	phd
	phb
	phy
	IN_41
	pea PAGE
	pld
	inc a:.loword(turn_asks)
	stx <m_key
	stz <m_force
	lda #AWAKE
	sta a:.loword(turn_awake)
	jsr find_line
	cpx #2 * KEY_WORDS_END
	bcs :+
	lda #AWAKE_WORD
	sta a:.loword(turn_awake)
:
	UNLESS_FULL 1, @other		; a full frame: it shows what is there
	cpx #2 * KEY_WORDS_END
	bcs :+
	jsr word_colour
	bcs @other
:
	ldx <m_group
	lda f:LOADS + TG_BIT,x
	and a:.loword(turn_full)
	bne @other
	lda f:load_later
	bmi @other			; a near sprite went whose tiles are still shown in this frame
	jsr find_place
	bcs @claim
	jsr send_key
	bcs @other
	ldx <m_key
	txa
	inc
	inc
	sta a:.loword(turn_seen),x
	ply
	plb
	lda a:OBJ + r_pic,y
	pld
	clc
	rtl
@claim:	; no place: in this frame nobody of this size looks again, and perhaps the shots lend something in the next one (borrow)
	inc a:.loword(turn_want)
	ldx <m_group
	lda f:LOADS + TG_BIT,x
	tsb a:.loword(turn_full)
@other:	; the one before it that is there, round the kind's keys. One that nobody has shown yet must stay in this frame
	inc a:.loword(turn_poor)
	ldx <m_group
	lda f:LOADS + TG_LAST,x
	sta <m_count
	lda f:LOADS + TG_FIRST,x
	sta <m_line
	ldx <m_key
@back:
	cpx <m_line
	bne @one_back
	ldx <m_count
	inx
	inx
@one_back:
	dex
	dex
	cpx <m_key
	beq @nothing
	lda a:.loword(turn_tile),x
	beq @back
	lda a:.loword(turn_seen),x
	bne :+
	inc a:.loword(turn_seen),x	; LENT: it has to stay in this frame
:
	stx <m_key
	ldy a:.loword(turn_at)
	tyx
	lda <m_key
	asl
	asl
	adc f:LOADS + TURN_LISTS,x	; carry is clear
	tax
	lda f:LOADS + TK_ROW,x		; and now the row of that key's picture in the table of object Y
	ply
	plb
	lsr				; bit 0: this picture is the one of this row for one side only
	bcs @its_row
	pha
	lda a:OBJ + r_pic,y
	sec
	sbc a:OBJ + r_pics,y
	and #2
	lsr
	ora 1,s
	plx
@its_row:
	asl
	adc a:OBJ + r_pics,y		; carry is clear
	ldx <m_key
	pld
	clc
	rtl
@nothing:
	lda a:.loword(turn_claim)
	bne @has_claim
	ldx <m_key
	inx
	inx
	stx a:.loword(turn_claim)
@has_claim:
	ply
	plb
	pld
	sec
	rtl

; find_line: what the room's tables say of the key m_key: m_group, m_list, and m_lines = the cells' lines, m_end_cell = 2 * how many. Out: X = m_key. Changes A
find_line:
	ldx a:.loword(turn_at)
	lda f:LOADS + TURN_LINES,x
	sta <m_lines
	lda f:LOADS + TURN_CELLS,x
	sta <m_end_cell
	lda <m_key
	asl
	asl
	adc f:LOADS + TURN_LISTS,x	; carry is clear
	tax
	lda f:LOADS + TK_LIST,x
	sta <m_list
	lda f:LOADS + TK_GROUP,x
	sta <m_group
	ldx <m_key
	rts

; word_colour: LEVEL DOWN and EMPTY use one place in their palette for two colours. When both are on the screen, LEVEL DOWN shows its nearest other colour there: a
; second list of it (m_list). The colour itself is sent here, too.
; In:      X = m_key, a word's. Out: carry set = not in this frame: LEVEL DOWN has been shown in it with the colour that has to go now, or the packet is full.
; Changes: A, X, Y, m_place, m_end.
word_colour:
	cpx #2 * KEY_DOWN
	bcc @out			; LEVEL UP has neither
	cpx #2 * KEY_EMPTY
	bcs @empty
	; LEVEL DOWN. Is EMPTY there, and somebody shows it?
	.repeat 2, k
	lda a:.loword(turn_tile) + 2 * (KEY_EMPTY + k)
	beq :+
	lda a:.loword(turn_seen) + 2 * (KEY_EMPTY + k)
	bne @plain
	lda a:.loword(turn_age) + 2 * (KEY_EMPTY + k)
	cmp #WORD_GONE
	bcc @plain
	ldy #2 * (KEY_EMPTY + k)
	jsr forget
:
	.endrepeat
	ldx <m_key
	stz a:.loword(turn_plain) - 2 * KEY_DOWN,x
	lda f:LOADS + .loword(TURN_COLOURS)
	bra @colour
@plain:
	ldx <m_key
	txa				; not 0
	sta a:.loword(turn_plain) - 2 * KEY_DOWN,x
	lda f:LOADS + .loword(TURN_COLOURS) + 4 - 2 * KEY_DOWN,x
	sta <m_list
@out:
	clc
	rts
@empty:
	.repeat 2, k
	lda a:.loword(turn_tile) + 2 * (KEY_DOWN + k)
	beq :+
	lda a:.loword(turn_plain) + 2 * k
	bne :+
	lda a:.loword(turn_seen) + 2 * (KEY_DOWN + k)
	cmp #1
	bcs @no
	ldy #2 * (KEY_DOWN + k)
	jsr forget
:
	.endrepeat
	lda f:LOADS + .loword(TURN_COLOURS) + 2
@colour:
	pha
	stz <m_place
	tax
	IN_40
	jsr send_first
	IN_41
	pla
	bcs @no
	sta a:.loword(turn_colour)
	rts
@no:	sec
	rts

; plain_ends: EMPTY is gone: LEVEL DOWN, which did without its colour beside it, is forgotten, so that it is sent once more with its own. DB = $41. Changes A, Y
plain_ends:
	lda a:.loword(turn_plain)
	ora a:.loword(turn_plain) + 2
	beq @out
	.repeat 2, k
	lda a:.loword(turn_tile) + 2 * (KEY_EMPTY + k)
	beq :+
	lda a:.loword(turn_age) + 2 * (KEY_EMPTY + k)
	cmp #WORD_GONE
	bcc @out
:
	.endrepeat
	.repeat 2, k
	lda a:.loword(turn_plain) + 2 * k
	beq :+
	stz a:.loword(turn_plain) + 2 * k
	lda a:.loword(turn_tile) + 2 * (KEY_DOWN + k)
	beq :+
	ldy #2 * (KEY_DOWN + k)
	jsr forget
:
	.endrepeat
@out:	rts

; find_place: where can the picture m_key go? To a place that is nobody's but the turning ones', and what lies there is shown by nobody in this frame, so far. An empty one
; is best, else the one that nobody has shown for the longest time.
; In:      m_key, m_group, m_lines, m_end_cell; m_force = 1: what the last frame showed may go, too.
; Out:     carry clear: m_best = 2 * the cell (of several: the first one), m_oldest, and the quarter of it: m_drop when m_oldest is not 0, else m_part. Set: there is none.
; Changes: A, X, Y, m_force, m_count, m_cell, m_old, m_ways.
; Cost:    up to 3,000 cycles.
find_place:
	jsr has_some
	bcs :+
	inc <m_force			; it has nothing at all: then it takes what it can get
:
	lda #NONE
	sta <m_best
	stz <m_oldest
	ldx <m_group
	lda f:LOADS + TG_CELLS,x
	bne @runs
	; One cell or a quarter: its own homes first, then all others from the first cell that is nobody's home, then the homes of others
	lda f:LOADS + TG_HOMES,x
	sta <m_cell
	lda f:LOADS + TG_HOMES_END,x
	jsr look
	bcc @out
	ldx a:.loword(turn_at)
	lda f:LOADS + TURN_HOMES,x
	sta <m_cell
	lda <m_end_cell
	jsr look
	bcc @out
	stz <m_cell
	ldx a:.loword(turn_at)
	lda f:LOADS + TURN_HOMES,x
	jsr look
	bcc @out
@best:
	lda <m_best
	cmp #NONE
	beq @before
@out:	clc
	rts
@runs:	; several cells side by side: the lists of its places
	tax
@run:
	lda f:LOADS,x
	bmi @best
	phx
	jsr look_run
	pla
	bcc @out
	ldx <m_group
	clc
	adc f:LOADS + TG_SIZE,x
	tax
	bra @run
@before:	; nothing is old. The picture before this one may go when nobody has shown it in this frame yet: it was most likely the asking one's own
	ldx <m_key
	txa
	ldy <m_group
	phx
	tyx
	cmp f:LOADS + TG_FIRST,x
	bne @one_less
	lda f:LOADS + TG_LAST,x
	inc
	inc
@one_less:
	plx
	dec
	dec
	tax
	cpx <m_key
	beq @any
	lda a:.loword(turn_tile),x
	beq @any
	lda a:.loword(turn_seen),x
	bne @any
	lda a:.loword(turn_where),x
	sta <m_part
	and #$7FF8			; without the mark of whole cells
	lsr
	lsr
	sta <m_best
	lda <m_part
	and #6
	sta <m_part
	bra @out
@any:	sec
	rts

; has_some: is a picture of the kind m_group there? Carry set = yes. Changes A, X, m_count
has_some:
	ldx <m_group
	lda f:LOADS + TG_LAST,x
	sta <m_count
	lda f:LOADS + TG_FIRST,x
	tax
@key:
	lda a:.loword(turn_tile),x
	bne @has_one
	inx
	inx
	cpx <m_count
	bcc @key
	beq @key
	clc
	rts
@has_one:
	sec
	rts

; look: the cells from m_cell to A (2 * their numbers), one after the other: may a picture of the size of m_group lie there?
; Out:     carry clear = m_best is empty: that will do. Set: none is; m_best and m_oldest have the best one so far. Changes A, X, Y, m_count, m_cell, m_old, m_part
look:
	sta <m_count
	bra @test
@each:
	jsr is_free
	bcs @next
	ldx <m_group
	lda f:LOADS + TG_SIZE,x
	beq @quarter
	lda <m_cell
	asl
	asl
	tax
	stz <m_part
	lda #OLD_MOST
	sta <m_old
	lda a:.loword(turn_cells),x
	ora a:.loword(turn_cells) + 2,x
	ora a:.loword(turn_cells) + 4,x
	ora a:.loword(turn_cells) + 6,x
	beq @empty
	jsr cell_age
	jsr is_older
@next:
	lda <m_cell
	inc
	inc
	sta <m_cell
@test:
	lda <m_cell
	cmp <m_count
	bcc @each
	rts				; carry is set
@empty:
	stz <m_oldest
	lda <m_cell
	sta <m_best
	clc
	rts
@quarter:	; four pictures of 8x8 can lie in a cell: each quarter is asked for itself
	lda <m_cell
	asl
	asl
	tax
	lda a:.loword(turn_cells),x	; a picture of a whole cell?
	beq @quarters
	dec
	dec
	tay
	lda a:.loword(turn_where),y
	bpl @quarters			; no: one in a quarter
	stz <m_part
	lda #OLD_MOST
	sta <m_old
	jsr key_age
	jsr is_older
	bra @next
@quarters:
	stz <m_part
@each_q:
	lda a:.loword(turn_cells),x
	beq @empty
	dec
	dec
	tay
	lda #OLD_MOST
	sta <m_old
	jsr key_age
	jsr is_older
	inx
	inx
	lda <m_part
	inc
	inc
	sta <m_part
	cmp #8
	bcc @each_q
	bra @next

; look_run: the same for several cells side by side: X = the list of the cells of one place. All of them have to be free. Out as look
look_run:
	stx <m_ways
	stz <m_part
	lda #OLD_MOST
	sta <m_old
	ldy <m_group
	tyx
	lda f:LOADS + TG_SIZE,x
	sta <m_count
	ldy #1				; still empty
@each:
	ldx <m_ways
	lda f:LOADS,x
	sta <m_cell
	inx
	inx
	stx <m_ways
	phy
	jsr is_free
	ply
	bcs @no
	lda <m_cell
	asl
	asl
	tax
	lda a:.loword(turn_cells),x
	ora a:.loword(turn_cells) + 2,x
	ora a:.loword(turn_cells) + 4,x
	ora a:.loword(turn_cells) + 6,x
	beq @was_empty
	jsr cell_age
	ldy #0
@was_empty:
	dec <m_count
	dec <m_count
	bne @each
	; m_cell has to be the first one
	ldx <m_group
	lda <m_ways
	sec
	sbc f:LOADS + TG_SIZE,x
	tax
	lda f:LOADS,x
	sta <m_cell
	cpy #0
	beq @not_empty
	stz <m_oldest
	sta <m_best
	clc
	rts
@not_empty:
	jsr is_older
@no:	sec
	rts

; is_older: is what lies in m_cell (its quarter m_part) longer gone than what was found before? m_old = how long, 0 = it has to stay. Then m_best, m_drop,
; m_oldest are this one. Keeps X, Y. Changes A
is_older:
	lda <m_old
	beq :+
	cmp <m_oldest
	bcc :+
	beq :+
	sta <m_oldest
	lda <m_cell
	sta <m_best
	lda <m_part
	sta m_drop
:
	rts

; cell_age: m_old = at most the age of all pictures in the cell X (8 * its number), 0 = one of them has to stay. Keeps X. Changes A, Y
cell_age:
	.repeat 4, q
	ldy a:.loword(turn_cells) + 2 * q,x
	beq :+
	dey
	dey
	jsr key_age
:
	.endrepeat
	rts
; key_age: the same for key Y (2 * its number): 0 when this frame has shown it, and when the last one has, unless m_force allows that. Keeps X, Y. Changes A
key_age:
	lda a:.loword(turn_seen),y
	bne @stays
	lda a:.loword(turn_age),y
	bne :+
	lda <m_force
:
	cmp <m_old
	bcs :+
	sta <m_old
:
	rts
@stays:
	stz <m_old
	rts

; is_free: does nobody but a turning picture have cell m_cell: no near sprite and no slot? Carry set = somebody has. Changes A, X
is_free:
	lda <m_cell
	asl
	asl
	asl
	adc <m_lines			; carry is clear
	tax
	.repeat 2, k
	lda f:LOADS + TC_NEAR + 2 * k,x
	and f:sprites_there + 2 * k
	bne @no
	.endrepeat
	.repeat 3, k
	lda f:LOADS + TC_SLOTS + 2 * k,x
	and f:slots_used + 2 * k
	bne @no
	.endrepeat
	clc
	rts
@no:
	sec
	rts

; send_key: the picture m_key is sent to the place that find_place has found, and what lay there is forgotten.
; In:      m_key, m_group, m_list, m_lines, m_best, m_part, m_drop, m_oldest.
; Out:     carry clear: turn_tile, turn_where, turn_cells know it. Set = there is no room in the packet: nothing has changed,
;          and in this frame nobody looks for a place again.
; Changes: A, X, Y, m_best, m_part, m_base, m_place, m_count, m_ways, m_end.
send_key:
	lda <m_oldest
	beq @its_cell				; an empty one, or that of the picture before
	lda <m_drop
	sta <m_part
@its_cell:
	lda <m_best
	asl
	asl
	asl
	adc <m_lines			; carry is clear
	tax
	lda f:LOADS + TC_TILE,x
	ldx <m_part
	clc
	adc f:quarters,x
	sta <m_base			; its first tile
	asl
	asl
	asl
	asl
	clc
	adc #VRAM_OBJ
	sta <m_place
	IN_40
	ldx <m_group
	lda f:LOADS + TG_FIRST_ONE,x	; what belongs to no object takes from those who come later
	bne @first
	ldx <m_list
	jsr send_list
	bra @after_send
@first:
	ldx <m_list
	jsr send_first
@after_send:
	IN_41				; keeps the carry
	bcc @in_packet
	lda #NONE
	sta a:.loword(turn_full)
	rts				; carry is set
@in_packet:
	inc a:.loword(turn_sent)
	; Who was there goes
	ldx <m_group
	lda f:LOADS + TG_SIZE,x
	bne @whole
	lda <m_best
	asl
	asl
	tax
	ldy a:.loword(turn_cells),x
	beq @in_quarter
	dey
	dey
	lda a:.loword(turn_where),y
	bpl @in_quarter
	jsr forget
@in_quarter:
	lda <m_best
	asl
	asl
	adc <m_part			; carry is clear
	tax
	pha
	ldy a:.loword(turn_cells),x
	beq @was_empty
	dey
	dey
	jsr forget
@was_empty:
	plx
	txa
	ldy <m_key
	sta a:.loword(turn_where),y
	tya
	inc
	inc
	sta a:.loword(turn_cells),x
	bra @there
@whole:
	cmp #4
	lda <m_best
	rol				; bit 0: more than one cell
	asl <m_best			; from here on 8 * the cell
	asl <m_best
	and #1
	ora <m_best
	ora #$8000
	ldy <m_key
	pha
	lda f:LOADS + TG_CELLS,x
	bne @run
	ldx <m_best
	jsr take_cell
	bra @taken
@run:	; which of its places begins with this cell?
	tax
	lda <m_best
	lsr
	lsr
@which_run:
	cmp f:LOADS,x
	beq @cells
	pha
	txa
	ldx <m_group
	clc
	adc f:LOADS + TG_SIZE,x
	tax
	pla
	bra @which_run
@cells:
	stx <m_ways
	ldx <m_group
	lda f:LOADS + TG_SIZE,x
	sta <m_count
@each_cell:
	ldx <m_ways
	lda f:LOADS,x
	inx
	inx
	stx <m_ways
	asl
	asl
	tax
	jsr take_cell
	dec <m_count
	dec <m_count
	bne @each_cell
@taken:
	ldy <m_key
	pla
	sta a:.loword(turn_where),y
@there:
	ldy <m_key
	ldx <m_group
	lda <m_base
	ora f:LOADS + TG_WORD,x
	sta a:.loword(turn_tile),y
	lda #0
	sta a:.loword(turn_age),y
	clc
	rts


; take_cell: the picture m_key is in cell X (8 * its number) now, alone. Keeps X. Changes A, Y
take_cell:
	jsr empty_cell
	lda <m_key
	inc
	inc
	sta a:.loword(turn_cells),x
	rts

; empty_cell: all pictures in cell X (8 * its number) go. Keeps X. Changes A, Y
empty_cell:
	.repeat 4, q
	ldy a:.loword(turn_cells) + 2 * q,x
	beq :+
	dey
	dey
	jsr forget
:
	.endrepeat
	rts

; forget: key Y (2 * its number) is not there any more, wherever it lay. The last one is always there. Keeps X, Y. Changes A
forget:
	cpy #2 * (TURN_KEYS_MOST - 1)
	beq @out
	lda #0
	sta a:.loword(turn_tile),y
	sta a:.loword(turn_seen),y
	phx
	lda a:.loword(turn_where),y
	bmi @whole
	tax
	stz a:.loword(turn_cells),x
	plx
@out:	rts
@whole:
	lsr
	bcs @several
	asl
	and #$7FFF
	tax
	stz a:.loword(turn_cells),x
	plx
	rts
@several:	; wherever it is
	tya
	inc
	inc
	.repeat TURN_CELLS_MOST, k
	cmp a:.loword(turn_cells) + 8 * k
	bne :+
	stz a:.loword(turn_cells) + 8 * k
:
	.endrepeat
	plx
	rts

; turn_way: an object's slot wants cells in the middle of the drawing.
; In:      A = the cells, a bit each (the first 16), m_object = the object.
; Out:     carry set = this frame shows one of them already; turn_wish remembers who asked for what (turn_hold). Clear = they are empty now. Changes A, X, Y
turn_way:
	phb
	IN_41
	jsr way_here
	plb
	rts
; way_here: turn_way itself, with DB = $41
way_here:
	bit a:.loword(turn_held)
	beq @not_kept				; nobody has asked for these before
	pha
	lda a:.loword(turn_held_for)
	beq @no				; in this very frame
	jsr let_held
	pla
@not_kept:
	pha
	ldx #0
@each:
	lsr
	bcc @not_wanted
	pha
	jsr is_shown
	pla
	bcs @no
@not_wanted:
	pha
	txa
	clc
	adc #8
	tax
	pla
	bne @each
	pla
	ldy #0
	jsr clear_cells
	clc
	rts
@no:
	pla
	sta a:.loword(turn_wish)
	lda <m_object
	sta a:.loword(turn_wish_of)
	sec
	rts

; turn_hold: object m_object found no slot. When turn_way refused him one in this frame, its cells are empty from the next frame on: what they show now is forgotten,
; and until he comes nobody finds a place there, for HELD_MOST frames at the most. One at a time. Changes A, X, Y
turn_hold:
	phb
	IN_41
	lda a:.loword(turn_wish_of)
	cmp <m_object
	bne @out
	stz a:.loword(turn_wish_of)
	lda a:.loword(turn_held)
	bne @out
	stz a:.loword(turn_held_for)
	lda #AWAKE
	cmp a:.loword(turn_awake)
	bcc :+
	sta a:.loword(turn_awake)
:
	lda a:.loword(turn_wish)
	sta a:.loword(turn_held)
	pha
	ldy #0
	jsr clear_cells			; the tiles stay in memory: whoever was drawn with them still shows them in this frame
	pla
	ldy #2 * TURN_KEYS_MOST		; as what something else has for ever
	jsr fill_cells
@out:	plb
	rts

; let_held: the cells that were kept are empty again. They are a slot's, and nothing else has a quarter of those for ever (loads.py, turn_choice). Changes A, X, Y
let_held:
	lda a:.loword(turn_held)
	stz a:.loword(turn_held)
	ldy #0
fill_cells:	; A = cells, a bit each: Y goes into all their quarters (0 = empty, 2 * TURN_KEYS_MOST = the key of what never goes). Changes A, X
	ldx #0
@each:
	lsr
	bcc @next
	pha
	tya
	.repeat 4, q
	sta a:.loword(turn_cells) + 2 * q,x
	.endrepeat
	pla
@next:
	pha
	txa
	clc
	adc #8
	tax
	pla
	bne @each
	rts

; is_shown: has this frame shown a turning picture in cell X (8 * its number)? Carry set = yes. What something else has for ever is in nobody's way. Keeps X. Changes A, Y
is_shown:
	.repeat 4, q
	ldy a:.loword(turn_cells) + 2 * q,x
	beq :+
	cpy #2 * TURN_KEYS_MOST
	beq :+
	lda a:.loword(turn_seen) - 2,y
	bne @yes
:
	.endrepeat
	clc
	rts
@yes:	sec
	rts

; turn_clear: a near sprite has these cells now, and whatever turns there goes.
; In:      A = the first 16 cells, a bit each, Y = the others.
; Out:     carry set = this frame shows one of them already, so nothing may be sent there before the next one. Changes A, X, Y
turn_clear:
	phb
	IN_41
	jsr clear_here
	plb				; keeps the carry
	rts
; clear_here: turn_clear itself, with DB = $41
clear_here:
	phy
	ldy #0
	ldx a:.loword(turn_held)
	beq @not_kept
	pha				; no longer kept. In the frame in which somebody asked for them they may still be shown
	ldy a:.loword(turn_held_for)	; 0 = that was in this very frame
	phy
	jsr let_held
	ply
	cpy #1
	ldy #1
	bcc @shown
	dey
@shown:	pla
@not_kept:
	jsr clear_cells
	pla
	ldx #8 * 16
	jsr clear_at
	cpy #1
	rts
clear_cells:	; the cells A, a bit each, from the first one on are emptied. Y becomes 1 when one of them was shown in this frame, else it stays. Changes A, X
	ldx #0
clear_at:	; the same from cell X (8 * its number) on
@each:
	lsr
	bcc @next
	pha
	phy
	jsr is_shown
	bcc @not_shown
	ply
	ldy #1
	phy
@not_shown:
	jsr empty_cell
	ply
	pla
@next:
	pha
	txa
	clc
	adc #8
	tax
	pla
	bne @each
	rts

; The quarters of a cell of 16x16: tiles behind its first one. Two rows of tiles are 16 apart
quarters:
	.word 0, 1, 16, 17
