; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Words for what hangs on another object and is drawn with it: as its owner is held, and half of the way to a place in each step. What belongs to
; Curly at Quote's side uses them (her guns 181, 182 and 321, her air bubble 183, she herself on his back 259 and 320) and the puppy that he carries
; (136).
.if .not .definedmacro(HOLDS_AS_OWNER)
.if .not .definedmacro(jeq)
.macpack longbranch
.endif

; HOLDS_AS_OWNER: it hangs on the object X (its handle), and the drawing holds both or neither: held alone one would shake against the other. 27
; cycles, 65 when that changes. held: 2 bytes of its own, what it was told last; 0 after SPRITE or SHOW. Changes A, X. (HOLDS_AS_X of
; shared_people.inc keeps X.)
.macro HOLDS_AS_OWNER held
	.local @same
	lda f:RECORDS + r_behind,x
	tax
	lda f:RECORDS + r_draw,x
	and #CHAIN_CLOSER | HOLD_ACROSS | HOLD_DOWN
	cmp held
	beq @same
	sta held
	ldx e_behind
	lda f:RECORDS + r_draw,x
	and #CHAIN_HANDLE
	ora held
	sta f:RECORDS + r_draw,x
@same:
.endmacro

; HALF_WAY: place goes half of the way: A = how far it is, in 1/512 pixel, less than 64 pixels to each side. Rounded towards 0 as the original's. At
; 60 steps 1 - (1/2) ^ (5/6) of the way. The flags are those of A. flag: HOLD_ACROSS or HOLD_DOWN goes into o_5 when it moves, for HOLDS_AS_MOVED;
; none: 8 cycles less. 3 cycles when it is there, 46 on the way, 58 at 60. Changes A, Y
.macro HALF_WAY place, flag
	.local @there
	beq @there
	.if STEPS = 50
	.local @on
	bpl @on
	inc a
@on:	cmp #$8000
	ror a
	.else
	sta FACTOR_1
	lda #28755
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 2
	.endif
	beq @there
	.ifnblank flag
	tay
	lda #CHAIN_CLOSER | (flag)
	tsb o_5
	tya
	.endif
	MOVE_BY_A place
@there:
.endmacro
; HOLDS_AS_MOVED: it is held in the directions in which it has moved in this step: o_5, 0 before the first HALF_WAY. The way goes on after its goal
; has stopped, and without HOLD it would shake then. held: 2 bytes of its own, what the drawing was told last; 0 after SHOW. 15 cycles, 50 when that
; changes. Changes A, X
.macro HOLDS_AS_MOVED held
	.local @same
	lda o_5
	cmp held
	beq @same
	sta held
	ldx e_behind
	lda f:RECORDS + r_draw,x
	and #CHAIN_HANDLE
	ora held
	sta f:RECORDS + r_draw,x
@same:
.endmacro
; HALF_WAY_FAR: the same for any distance: o_1, o_2 = the place it goes to. At 60 steps half of the way too: that comes up when somebody is put
; elsewhere
; Changes: A, o_1, o_2.
.macro HALF_WAY_FAR place
	lda o_1
	sec
	sbc place
	sta o_1
	lda o_2
	sbc place + 2
	bpl :+
	inc o_1
	bne :+
	inc a
:	cmp #$8000
	ror a
	sta o_2
	lda o_1
	ror a
	clc
	adc place
	sta place
	lda o_2
	adc place + 2
	sta place + 2
.endmacro

; HANGS_ON_QUOTE, OFF_QUOTE: it hangs on Quote's back: the drawing shows it as far beside his picture as it lies beside the place that he had when
; it stepped (CUT_ON_QUOTE in src/sprites/cuts.s), so it has no HOLD. That place has to be kept in each step, e_hung_x and e_hung_y: the walls,
; lifts and whoever pushes him move him behind the objects, on a slope in every step, and beside his new place it would stand by as much too low or
; too far aside, for each time another number of pixels. HANGS_ON_QUOTE once, when it begins, and OFF_QUOTE when he lets go of it. Its place may
; only be whole pixels beside his; who follows him by parts of a pixel: BESIDE_QUOTE. Change A, X
ON_QUOTE	= $1000
e_hung_x	= e_own_6		; the lower words of his place in its last step
e_hung_y	= e_own_8
.macro HANGS_ON_QUOTE
	lda #ON_QUOTE
	sta e_own_10
	THIS_HANDLE
	jsr object_cut
.endmacro
; BESIDE_QUOTE: for who lies between two pixels beside him, on its way to its goal: the drawing shows it whole pixels beside his picture, shown (2
; bytes of its own, 0 when it begins), and another number of them only when it is three quarters of a pixel away from there; the nearest one would
; go to and fro with each small part of a way. hung = its place without that. his: p_x or p_y. 43 cycles, 55 when it changes. Changes A, Y
.macro BESIDE_QUOTE place, his, hung, shown
	.local @same
	lda place
	sec
	sbc his
	tay
	sec
	sbc shown
	clc
	adc #POS($200) * 3 / 4
	cmp #POS($200) * 3 / 2
	bcc @same
	tya
	clc
	adc #POS($200) / 2
	and #.loword(-POS($200))
	sta shown
@same:	lda place
	sec
	sbc shown
	sta hung
.endmacro
; OFF_QUOTE: see HANGS_ON_QUOTE. The drawing shows the object at its own place again. Changes nothing else.
.macro OFF_QUOTE
	stz e_own_10
.endmacro
.ifndef p_frame
	.global p_frame, p_up, p_down		; the player's: the picture he shows (an odd number: he and what he carries are one pixel higher), where he looks
.endif
.endif
