; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Shots, their trails and the effects: the same pictures and the same sprite table as for objects, but records and lists of their own (src/weapons).
; What is different from the object loop: no flags in the links, nothing is held or comes and goes, and a record has the number of a picture.
; SMALL_LOOP stands in a scope of its own in front of its pictures, in every bank that has some (small.py writes both).
;
; While one of these loops runs: A16, X16, D = DRAW_D, DB = $41 for shots and trails and $40 for effects, Y = the record, and S lies on the sprite table: it points
; at the last byte of the next free entry, and a picture pushes its entries. So nobody can be called before S is the SA-1's own stack again (`want` does that).
.ifndef SMALL_INC
SMALL_INC = 1

.include "loop.inc"
.include "small_records.inc"

; Kinds of loops. Inside of a scope the assembler counts nothing from outside as constant unless :: stands in front of it
OF_SHOTS	= 0		; pictures: shots_now, a word in cartridge RAM for each number, as they change with the weapon
OF_TRAILS	= 1
OF_EFFECTS	= 2		; pictures: the room's table
SHOT_NUMBERS	= 183		; 0 = nothing to see
TRAIL_FIRST	= 260
.define TRAILS_NOW .loword(shots_now + 2 * (SHOT_NUMBERS - TRAIL_FIRST))

; The count of a picture's entries says also that it is large (small.py). In the word in front of the picture both are 4 times as much
IS_LARGE	= $20
SMALL_ENTRIES	= $1F

; INFO_WORD: A = what the line manager has to know of an entry of record Y: the class, and which half of it: every second record belongs to the other one. No
; other bit may be set. The records of shots and trails are 64 bytes apart, so bit 6 of the place decides. 10 cycles, 7 for trails.
; Effects are all of the half that gives way first, in every frame: behind a body on a layer the parts that are hidden there are of the other half (bl_hides,
; src/bosses/body.s). Keeps X, Y
.macro INFO_WORD kind, class
	.if kind = ::OF_EFFECTS
	lda <draw_half
	.else
	tya
	asl
	.endif
	and #TURN
	.if class
	ora #class
	.endif
.endmacro
; SMALL_DONE: the end of a picture with `count` entries: back into the loop, at the place for so many (draw_N for one, info_N for more)
.macro SMALL_DONE kind, class, count
	.if (count) = 1
	jmp .ident(.sprintf("draw_%d", class))
	.else
	INFO_WORD kind, class
	tsx
	jmp .ident(.sprintf("info_%d", count))
	.endif
.endmacro

; TURN_EFFECT: a picture whose tiles come and go, as TURN_PICTURE (loop.inc): the rising words, the puff, what Curly shoots. key = its number in the room
; (loads.py). 25 cycles when it is there; else turns.s sends it now, or another one of its kind is shown, or none.
; In: A = place, carry clear. Out: the same, and X = its first tile. Changes draw_p
.macro TURN_EFFECT key
	.local there, ready, what
	sta <draw_p
	lda f:turn_tile + 2 * (key)
	bne there
	ldx #.loword(what)
	jmp want
what:	.word 2 * (key)
there:	sta f:turn_seen + 2 * (key)
	tax
	lda <draw_p
ready:	.assert ready - what = ::TURN_READY, error, "want goes on behind it"
.endmacro

; QUOTE_PICTURE: drowned Quote, in his own cell: 20 cycles when his picture is there; else turns.s sends it now (turn_ask, ask_quote), or he is not drawn.
; list: what has to be sent for it (LIST_*). In and out: A = place, carry clear. Changes X, draw_p
.global quote_shown : far				; bank $40, DB of effects
.macro QUOTE_PICTURE list
	.local there, ready, what
	sta <draw_p
	lda a:.loword(quote_shown)
	cmp #list
	beq there
	ldx #.loword(what)
	jmp want
what:	.word TURN_QUOTE, list
there:	lda <draw_p
	clc
	bra ready
ready:	.assert ready - what = ::TURN_READY, error, "want goes on behind it"
.endmacro

; RING_PICTURE: the ring of a popped bubble, in the cells of its weapon: 21 cycles, and nothing is drawn while they are not there (weapon.s writes ring_tiles).
; In: A = place, carry clear. Out: the same, and X = its tile word. Changes draw_p
.global ring_tiles : far				; bank $41
.macro RING_PICTURE which
	sta <draw_p
	lda f:ring_tiles + 2 * (which)
	bne :+
	jmp nothing
:
	tax
	lda <draw_p
.endmacro

; NEAR_PICTURE: its tiles are those of a sprite that is loaded near the screen (its bit in sprites_ready): 13 cycles, and nothing is drawn while they are
; not there. which: the lower word of the bits, 0, or the upper one, 2. In and out: A = place, carry clear. Changes X
.global sprites_ready : far
.macro NEAR_PICTURE which, bits
	tax
	lda a:.loword(sprites_ready) + which
	and #bits
	bne :+
	jmp nothing
:
	txa
.endmacro

.global shots_now : far, star_tile : far, far_shots_still : far	; bank $41, DB of shots and trails
.global burst_tiles : far	; bank $40, DB of effects
; For the time of one of these loops some words of the drawing's page mean something else. So draw_objects needs a draw_use after
; draw_shots, draw_effects or draw_numbers
draw_small	= draw_large		; so many may still be drawn, less 1
draw_fx		= draw_large_floor	; the room's table of effects
draw_glyphs	= draw_priority
draw_ready	= draw_at		; shots and effects: where a picture goes on when its tiles are there; S lies on the stack so long
draw_base_x	= draw_large		; shots only: the camera. draw_cam_x and _y are another one for each shot, see BEHIND
draw_base_y	= draw_large_floor
draw_row	= draw_priority		; shots only: this frame's row of shot_behind

; BEHIND: at 60 steps a shot makes the original's 50 steps a second by a clock of its own: five whole ones, then a frame without one (src/weapons/act.s). So its
; place is ahead of the time, by 1/6 of a step after the first one to 5/6 after the fifth. It is drawn where it would be now: the camera is moved by that part of its
; speed. 105 cycles, 33 for one that stands. In: Y = the shot, draw_row = this frame's row of shot_behind. Out: draw_cam_x, draw_cam_y for this shot. Keeps Y.
; nobody: a label that it makes and that a branch of NEXT_ONE can reach: it goes to `finish`
.global shot_behind : far
SA1_FACTOR_1	= $002251
SA1_FACTOR_2	= $002253
SA1_PRODUCT	= $002308		; its upper half, 5 cycles later
.macro BEHIND nobody
	.local as_it_is, placed
	lda a:FAR_BASE + SH_XSPEED,y
	ora a:FAR_BASE + SH_YSPEED,y
	beq as_it_is
	lda a:FAR_BASE + SH_BITS,y
	and #SH_CLOCKS
	xba
	asl
	adc <draw_row			; carry is clear
	tax
	lda f:shot_behind,x
	beq as_it_is
	sta f:SA1_FACTOR_1
	lda a:FAR_BASE + SH_XSPEED,y
	sta f:SA1_FACTOR_2
	clc
	lda <draw_base_x
	adc f:SA1_PRODUCT
	sta <draw_cam_x
	lda a:FAR_BASE + SH_YSPEED,y
	sta f:SA1_FACTOR_2
	clc
	lda <draw_base_y
	adc f:SA1_PRODUCT
	sta <draw_cam_y
	bra placed
nobody:	jmp finish
as_it_is:
	lda <draw_base_x
	sta <draw_cam_x
	lda <draw_base_y
	sta <draw_cam_y
placed:
.endmacro

; What the loop below consists of. S_KIND, S_ACROSS, S_DOWN, x_at, y_at: its own, in its scope
; NEXT_ONE: Y = the next record, or go to `last` when record Y was the last one. Changes X
.macro NEXT_ONE last
	.if S_KIND = ::OF_SHOTS
	ldx a:FAR_BASE + SH_NEXT,y
	cpx #SHOT_HEAD_AT
	beq last
	.else
	ldx a:FAR_BASE + FX_GO,y
	cpx #FX_LAST
	bcs last
	ldx a:FAR_BASE + FX_LINK,y
	.endif
	txy
.endmacro
; COUNT: one more was drawn: go on behind it, or to `enough` when no more trails or effects may be. Shots are not counted
.macro COUNT
	.local more
	.if S_KIND <> ::OF_SHOTS
	dec <draw_small			; so many may still be drawn
	bpl more
	jmp enough
more:
	.endif
.endmacro
; SEEN: go to `out` when the middle of record Y is so far from the screen that no picture of this kind can reach it. Changes A, keeps X, Y
.macro SEEN out
	.local in, beside
	lda a:x_at,y
	clc
	sbc <draw_cam_x
	SIGNED_SHIFT
	clc
	adc #.loword(S_ACROSS - LEFT)
	cmp #SCREEN_W + 2 * S_ACROSS
	bcs beside
	lda a:y_at,y
	clc
	sbc <draw_cam_y
	SIGNED_SHIFT
	clc
	adc #.loword(S_DOWN - UP)
	cmp #SCREEN_H + 2 * S_DOWN
	bcc in
beside:
	jmp out
in:
.endmacro

; AS_BEFORE: behind a picture that needed care: draw_floor and draw_special are again what they are for all others. Changes A
.macro AS_BEFORE
	lda <draw_real_floor
	sta <draw_floor
	lda #.loword(nearly_full)
	sta <draw_special
.endmacro

; SMALL_LOOP: the loop for one kind of small things.
;	bank: its address in the cartridge; kind: OF_SHOTS, OF_TRAILS or OF_EFFECTS; class: theirs for the line manager; across, down: so far from the
;	middle of a record no picture of this kind reaches
; It is entered at `begin` (small.py exports it) and left at `finish`, through draw_objects_done. Between them it goes from label to label:
;	next, object	the next record; its picture when its middle is in the zone, with A = its place in the zone (y * 256 + x) and carry clear
;	draw_N, info_N	where a picture comes back to: every entry gets its word for the line manager. Then `stored`: on to the next one
;	skip		on to the next one from anywhere else: nothing was drawn
;	nothing		a picture without a part, or one whose tiles are not there
;	x_out, far	beside the zone: at an edge of the screen, or not to be seen, or a large one
;	nearly_full, careful_next	the table is nearly full or its places are shared out: every record is asked how many entries it needs
; draw_special is where `stored` goes when S is below draw_floor: nearly_full, or for a picture at an edge fix_right, fix_left or fix_large, which move or
; hide the entries that lie beside the screen.
.macro SMALL_LOOP bank, kind, class, across, down
.p816
.a16
.i16
	S_KIND .set kind
	LARGE_ASKS .set 0		; they all look first whether there is room
	S_ACROSS = across
	S_DOWN = down
	.if kind = ::OF_SHOTS
	x_at	= FAR_BASE + SH_X + 1
	y_at	= FAR_BASE + SH_Y + 1
	.else
	x_at	= FAR_BASE + FX_X + 1
	y_at	= FAR_BASE + FX_Y + 1
	.endif

; ---- S = the table, D = DRAW_D, DB = $41 ($40 for effects), Y = the record. A picture with one entry comes back to draw_N ----
; For a shot 137 cycles, 148 for an effect (it counts how many may still be drawn), with their picture of one entry
.ident(.sprintf("draw_%d", class)):
	INFO_WORD kind, class
	tsx
	sta f:INFO,x
stored:
	cpx <draw_floor
	bcc to_special
	.if kind <> ::OF_SHOTS
	dec <draw_small			; so many may still be drawn
	bmi enough
	.endif
next:
	.if kind = ::OF_SHOTS
	NEXT_ONE finish_3
	BEHIND finish_3
	.else
	NEXT_ONE finish_1
	.endif
object:
	.if kind = ::OF_EFFECTS
	lda a:FAR_BASE + FX_PICTURE,y
	beq no_picture
	asl
	adc <draw_fx			; carry is clear, here and afterwards
	tax
	.elseif kind = ::OF_TRAILS
	lda a:FAR_BASE + FX_PICTURE,y
	beq next
	asl
	tax
	lda a:TRAILS_NOW,x
	sta <draw_gy
	.else
	lda a:FAR_BASE + SH_PICTURE,y
	asl
	tax
	lda a:.loword(shots_now),x
	sta <draw_gy
	.endif
	lda a:x_at,y
	sbc <draw_cam_x			; 1 less than for objects, because carry is clear
	NEAR_SHIFT
	cmp #ZONE_W
	bcs out
	sta <draw_sx
	lda a:y_at,y
	sbc <draw_cam_y
	NEAR_SHIFT
	xba
	bne away
	ora <draw_sx
	clc
	.if kind = ::OF_EFFECTS
	jmp (0,x)
	.else
	jmp (DRAW_D + draw_gy)
	.endif
to_special:
	jmp (DRAW_D + draw_special)
	.if kind = ::OF_EFFECTS
no_picture:
	jmp skip
	.endif
finish_1:
	jmp finish
out:
	jmp x_out
away:
	.if kind = ::OF_EFFECTS
	lda f:bank,x
	sta <draw_gy
	.endif
	jmp far
	.if kind = ::OF_TRAILS
enough:
	jmp finish			; none of them is a word
	.else
; want: a picture has begun, but its tiles are not there: turns.s sends them, and the picture goes on; or it is not drawn. S goes back to the stack for that.
; In: X = the address of the word `what` in the picture (TURN_EFFECT, QUOTE_PICTURE), draw_p = its place, carry clear
want:
	tsc
	sta <draw_at
	lda <draw_stack
	tcs
	lda <draw_at
	pha
	txa
	adc #TURN_READY			; carry is clear
	sta <draw_ready
	lda f:bank,x
	tax
	jsl turn_ask			; keeps Y
	lda f:turn_tile,x
	tax
	pla
	tcs
	lda <draw_p
	bcs no_tiles
	jmp (DRAW_D + draw_ready)
no_tiles:
	jmp nothing
	.endif
	.if kind = ::OF_EFFECTS
; enough: as many effects are drawn as may be. The rest is passed by, but the words, which tell something: "?" (9), LEVEL UP (10), EMPTY (16) and PUSH (17).
; About 30 cycles for each of the rest. draw_small stays negative from here on: that is how `skip` and careful_next know it. `words`: Y = an effect
enough:
	NEXT_ONE finish_1
words:
	lda a:FAR_BASE + FX_TYPE,y
	cmp #9
	bcc enough
	cmp #11
	bcc a_word
	cmp #16
	bcc enough
a_word:
	tsx
	cpx <draw_floor
	bcc word_careful
	jmp object
word_careful:
	jmp careful_object
	.endif

; begin: where draw_shots and draw_effects come in (small_begin, trails_begin, small_effects in shots.s). Y = the first trail or effect,
; but for shots the record in front of the first one; draw_small = how many trails or effects may be drawn, less 1. The camera is one less than for objects as long as the loop runs: carry is clear here where
; draw_cam_x is taken away
begin:
	dec <draw_cam_x
	.if kind = ::OF_SHOTS
	lda <draw_cam_x
	sta <draw_base_x
	lda <draw_cam_y
	sta <draw_base_y
	lda f:far_shots_still
	and #SH_CLOCKS
	xba
	asl
	tax
	lda f:shot_behind,x
	sta <draw_row
	.endif
	lda #.loword(nearly_full)
	sta <draw_special
	.if kind = ::OF_EFFECTS
	lda <draw_small
	bmi words
	.endif
	tsx
	cpx <draw_floor
	bcc begin_careful
	.if kind = ::OF_SHOTS
	jmp next
begin_careful:
	jmp careful_next
	.else
	jmp object
begin_careful:
	jmp careful_object
	.endif

; Several entries: every second one gets another turn, as for objects. A = the word (INFO_WORD), X = S: the entries that the picture has pushed lie above
	.repeat 6, k
.ident(.sprintf("info_%d", 7 - k)):
	sta f:INFO + 4 * (6 - k),x
	.if kind <> ::OF_EFFECTS
	eor #TURN
	.endif
	.endrepeat
info_1:
	sta f:INFO,x
	jmp stored

; ---- Beside the zone. As for objects ----
far_1:
	jmp far
x_out:	; A = place in the zone, the bits from 15 on are missing. X = the picture's row for effects, else draw_gy = the picture
	.if kind = ::OF_EFFECTS
	sta <draw_sx
	lda f:bank,x
	sta <draw_gy
	lda <draw_sx
	.endif
	cmp #BELOW_0 - BESIDE
	bcs x_left
	cmp #SCREEN_W
	bcs far_1
	sta <draw_sx
	cmp #SCREEN_W + LEFT
	bcs right_cut
	ldx <draw_gy
	lda f:bank - 2,x
	bit #NARROW_RIGHT
	bne unharmed
right_cut:
	ldx #.loword(fix_right)
	bra at_edge
x_left:
	ora #$10000 - BELOW_0
	sta <draw_sx
	cmp #.loword(LEFT - NARROW)
	bcc left_cut
	ldx <draw_gy
	lda f:bank - 2,x
	bit #NARROW_LEFT
	bne unharmed
left_cut:
	ldx #.loword(fix_left)
	bra at_edge
unharmed:
	lda a:y_at,y
	clc
	sbc <draw_cam_y
	NEAR_SHIFT
	xba
	bne far
	clc
	adc <draw_sx			; a byte of x below 0 takes 1 from y; every part gives it back
	clc
	jmp (DRAW_D + draw_gy)
at_edge:	; X = what has to be done afterwards. draw_floor = $FFFF: so the picture comes back to draw_special in any case
	lda a:y_at,y
	clc
	sbc <draw_cam_y
	NEAR_SHIFT
	xba
	bne far
	stx <draw_special
	clc
	adc <draw_sx
	tsx
	stx <draw_before
	ldx #$FFFF
	stx <draw_floor
	clc
	jmp (DRAW_D + draw_gy)
far:	; its middle is not in the zone: only a large picture may still be seen. draw_gy = the picture
	ldx <draw_gy
	lda f:bank - 1,x
	and #4 * IS_LARGE
	beq skip
	jmp far_large
skip:
	.if kind = ::OF_EFFECTS
	lda <draw_small			; it may have been a word, which is drawn when no other may be
	bpl :+
	jmp enough
:
	.endif
	tsx
	cpx <draw_floor
	bcc :+
	jmp next
:
	jmp careful_next

; ---- After a picture at an edge. X = S, draw_before = S before it: the entries between them are its own ----
; fix_right hides what begins right of the screen: a byte of x with bit 7 clear came from there. fix_left: what begins left of it needs its ninth bit
fix_right:
	AS_BEFORE
right_entry:
	lda f:ENTRY,x
	bit #$0080
	bne right_seen
	lda #HIDDEN_Y << 8
	sta f:ENTRY,x
right_seen:
	inx
	inx
	inx
	inx
	cpx <draw_before
	bcc right_entry
	bra fixed
fix_left:
	AS_BEFORE
left_entry:
	lda f:ENTRY,x
	bit #$0080
	beq left_seen
	adc #$0100			; carry is clear
	CUT_LEFT
left_seen:
	inx
	inx
	inx
	inx
	cpx <draw_before
	bcc left_entry
fixed:
	tsx
	cpx <draw_floor
	bcc nearly_full
	COUNT
	jmp next
	.byte class, 0			; as in front of every picture
nothing:
	AS_BEFORE
	jmp skip

; ---- The table is nearly full, or its places are shared out: a record is asked for its entries before it is drawn ----
nearly_full:
	COUNT
careful_next:
	.if kind = ::OF_EFFECTS
	lda <draw_small
	bpl more_may
	jmp enough
more_may:
	.endif
	.if kind = ::OF_SHOTS
	NEXT_ONE finish_4
	BEHIND finish_4
	.else
	NEXT_ONE finish_2
	.endif
careful_object:
	.if kind = ::OF_SHOTS
	lda a:FAR_BASE + SH_PICTURE,y
	.else
	lda a:FAR_BASE + FX_PICTURE,y
	.endif
	bne has_picture
	jmp careful_next
has_picture:
	asl
	.if kind = ::OF_EFFECTS
	adc <draw_fx
	tax
	lda f:bank,x
	.else
	tax
	.if kind = ::OF_TRAILS
	lda a:TRAILS_NOW,x
	.else
	lda a:.loword(shots_now),x
	.endif
	.endif
	tax
	lda f:bank - 1,x
	and #4 * SMALL_ENTRIES
	sta <draw_p
	.if class && (kind <> ::OF_EFFECTS)	; effects get no share: they come behind all others and take what is left
	lda <draw_half
	lsr
	bcs shared
	.endif
room:	; is there room for draw_p bytes in the table?
	tsc
	sec
	sbc <draw_p
	cmp <draw_last
	bcc no_places_left
	jmp object
no_places_left:
	.if class && (kind <> ::OF_EFFECTS)
	SEEN careful_next
	inc <draw_lost
	.endif
	jmp careful_next
finish_2:
	jmp finish
.if class && (kind <> ::OF_EFFECTS)
shared:	; what this half of its class may still have (draw_left), else what it wanted (draw_asked, for the next frame). Beside the screen it does not count
	SEEN careful_next
	INFO_WORD kind, 0
	eor <draw_half
	and #TURN
	lsr
	lsr
	lsr
	ora #2 * class
	tax
	lda <draw_left,x
	sec
	sbc <draw_p
	bcs share_enough
	lda <draw_asked,x
	clc
	adc <draw_p
	sta <draw_asked,x
	jmp careful_next
share_enough:
	sta <draw_left,x
	jmp room
.endif

; ---- Large pictures: the middle is not in the zone, but the picture may reach the screen ----
far_large:
	lda a:x_at,y
	clc
	sbc <draw_cam_x
	SIGNED_SHIFT
	sta <draw_sx
	clc
	adc #.loword(across - LEFT)
	cmp #SCREEN_W + 2 * across
	bcs far_skip
	lda a:y_at,y
	clc
	sbc <draw_cam_y
	SIGNED_SHIFT
	sta <draw_corner
	clc
	adc #.loword(down - UP)
	cmp #SCREEN_H + 2 * down
	bcs far_skip
	lda <draw_gy
	sec
	sbc #DATA			; what LARGE has in front of the picture
	tax
	lda <draw_corner
	bra large_placed
far_skip:
	jmp skip
edge_large:	; a large picture that may reach over an edge. A = its place, X = its data
	sec
	sbc <draw_sx
	xba
	and #$00FF
large_placed:
	sta <draw_gy
	lda <draw_sx
	clc
	adc f:bank + 2,x
	sta <draw_corner_x
	lda <draw_gy
	clc
	adc f:bank + 4,x
	sta <draw_corner_y
	xba
	and #$FF00
	clc
	adc <draw_corner_x
	sta <draw_corner
	lda f:bank,x
	sta <draw_p
	tsx
	stx <draw_before
	ldx #$FFFF
	stx <draw_floor
	ldx #.loword(fix_large)
	stx <draw_special
	lda <draw_gy
	xba
	and #$FF00
	clc
	adc <draw_sx
	clc
	jmp (DRAW_D + draw_p)
fix_large:	; every entry anew, from the picture's corner: draw_corner = that as the entries have it, draw_corner_x and _y with sign
	AS_BEFORE
large_entry:
	cpx <draw_before
	bcc large_one
	jmp fixed
large_one:
	lda f:ENTRY,x
	sec
	sbc <draw_corner
	sta <draw_gy
	and #$00FF
	clc
	adc <draw_corner_x
	sta <draw_sx
	lda <draw_gy + 1
	and #$00FF
	clc
	adc <draw_corner_y
	cmp #SCREEN_H
	bcc large_y_seen
	cmp #.loword(-15)
	bcs large_y_seen
large_hide:
	lda #HIDDEN_Y << 8
	sta f:ENTRY,x
	bra large_next
large_y_seen:
	xba
	and #$FF00
	sta <draw_gy
	lda <draw_sx
	cmp #SCREEN_W
	bcs large_beside
	ora <draw_gy
	sta f:ENTRY,x
	bra large_next
large_beside:
	cmp #.loword(-15)
	bcc large_hide
	and #$00FF
	ora <draw_gy
	CUT_LEFT
large_next:
	inx
	inx
	inx
	inx
	jmp large_entry

finish:
	.if kind = ::OF_SHOTS
	lda <draw_base_x
	sta <draw_cam_x
	lda <draw_base_y
	sta <draw_cam_y
	.endif
	inc <draw_cam_x
	lda <draw_next			; what draw_objects finds there
	sta <draw_special
	jml draw_objects_done
.endmacro
.endif
