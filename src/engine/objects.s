; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The routines of the objects, assembled twice: for the lower and the upper record of a page (HALF). Each file in objects/ holds the
; routines of one kind of object. They run with D = page of the record, DB = 0, and end with NEXT_OBJECT.
; And assembled for each bank of code (TYPE_BANK): the engine's own, 0, or a bank of types. kinds.inc says which type lives where. In a bank
; of types a routine calls the engine as everywhere, with jsr: at the end of this file each routine of the engine that was called gets a
; gate of its name here, which goes there with jsl (gates.inc, 26 cycles more than in the engine's bank). A gate is a name of this file only.
; And once for each GROUP: files in objects/ that use one name for different things are in different groups (make_objects.py; "units" in
; objects.json says which banks have which groups). Without GROUP all of them are assembled together.
.ifndef GROUP
GROUP = -1
.endif
.include "engine.inc"
.include "object.inc"
KIND_BANKS_ONLY = 1
.include "kinds.inc"
; ROUTINE: begins the routine of a type, or of several; its name for the table `acts` ends in _0 or _1, and far_ stands before it for the other banks
.macro ROUTINE name
	.export .ident(.concat(.string(name), .sprintf("_%d", HALF / RECORD_SIZE))) := name
	.export .ident(.concat("far_", .string(name), .sprintf("_%d", HALF / RECORD_SIZE))) : far := name
name:
.endmacro

.if TYPE_BANK = 0
.segment "ENGINE"
.else
.segment .sprintf("TYPES%d", TYPE_BANK)
.endif
.if TYPE_BANK = 0 && GROUP < 1
; act_none: types that have no routine, and objects that are gone: on to the next one
	ROUTINE act_none
	NEXT_OBJECT
.endif

.if TYPE_BANK = 0 && GROUP < 1
; absent: for a type that the game makes while it runs and that has no routine (make_objects.py, MADE_IN_PLAY): gone in its first step, so that such
; objects do not pile up
	ROUTINE absent
	OBJECT_ENDS
.endif

; The files of objects/, each for its bank: made from their heads (make_objects.py)
.include "objects_made.inc"

; make_object: create_object for an object that makes another one (MAKE). What gets a place in front of its maker has no turn in this step
; any more, and the original draws nothing before the first one. 24 cycles more than create_object, 38 for such a one. As e_place belongs to
; one half of a page, each file that makes something has its own. In and out as create_object: A = type, Y = place, new_*; X = the handle, C. DB = 0,
; D = the maker's page. Changes A, Y, t_*, new_type, new_place
.ifref make_object
make_object:
	jsr create_object
	bcs @done			; C = 1: nothing was made
	lda e_place
	cmp f:RECORDS + r_place,x
	bcc @done			; it stands behind its maker, as nearly always
	cpx #1
	bcc @done			; a small thing of the pool: no record
	lda #UNBORN_ROW
	sta f:RECORDS + r_pic,x
	lda f:born_first		; as unborn in list.s
	bmi @all
	sta f:RECORDS + r_tile,x
	txa
	sta f:born_first
	clc
@done:	rts
@all:	lda #BORN_ALL
	sta f:born_first
	clc
	rts
.endif

; What the types that keep the original's own steps have in common (objects/shared_between.inc says what each piece does). No file has it for itself,
; so --measure does not count it. nothing_left and walls_later are jumped to, at the end of a routine; walls_tested is called: the walls are tested at
; once
.ifdef MEASURE
.segment "SHARED"
.endif
.ifref nothing_left
nothing_left:
	NOTHING_LEFT
.endif
.ifref walls_later
walls_later:
	WALLS_LATER
.endif
.ifref walls_tested
walls_tested:
	WALLS_TESTED
.endif
.ifdef MEASURE
.segment "TYPES1"
.endif

.if TYPE_BANK <> 0
; For a name of gates.inc that a routine here has used: its gate, or for the random numbers the bank's own routine. Those need no way into the
; engine's bank: their routines stand in each bank of types once (bank.s)
.macro RANDOM_HERE name
	.if .xmatch(name, random_next) || .xmatch(name, random_between) || .xmatch(name, random_below)
	.import .ident(.sprintf("%s_%d", .string(name), TYPE_BANK))
name := .ident(.sprintf("%s_%d", .string(name), TYPE_BANK))
	.endif
.endmacro
.macro GATE name
	.ifref name
	RANDOM_HERE name
	.ifndef name
	.import .ident(.concat("far_", .string(name))) : far
name:	jsl .ident(.concat("far_", .string(name)))
	rts
	.endif
	.endif
.endmacro
.macro GATE_PART name
	GATE name
.endmacro
.macro GATE_WALK name
	GATE name
.endmacro
.include "gates.inc"
.endif
