; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Commands that change what the player has: weapons, items, equipment, life, places of the teleporter, maps. The rule for registers and how a
; command begins and ends stand in script.s and command.inc. The weapons' lists and the display's copy of them are kept in step here, by weapons_show.
; The rules are the original's (0x401050 to 0x401F60, 0x41D630, 0x419B50, 0x419CB0).
.include "script.inc"
.include "command.inc"
.import script_next, script_command, script_page, op_jump, flag_bits
.export op_ae_add, op_am_add, op_am_sub, op_amj, op_eq_add, op_eq_sub, op_it_add, op_it_sub, op_itj, op_ml_add
.export op_mp_add, op_mpj, op_ps_add, op_tam, op_zam

s_b		= u_b
s_c		= u_c
MOST_LIFE	= 232

.segment "SCRIPT"
.a16
.i16

; WEAPON_FIND: the place of a weapon. In: A = type. Out: X = place * 2; jumps to `none` when it is not there. Keeps A, Y, s_...
.macro WEAPON_FIND none
	sta <s_a
	ldx #0
:
	lda f:weapon_type,x
	cmp <s_a
	beq :+
	inx
	inx
	cpx #WEAPONS * 2
	bne :-
	jmp none
:
.endmacro

; <AM+: a weapon he does not have yet, or more shots for one that he has. 0 shots = no limit
op_am_add:	; weapon, shots
	BYTE_NUMBER 1
	sta <s_a
	lda f:DATA_SCRIPTS + 2,x
	and #$00FF
	sta <s_b
	sta f:script_number
	ADVANCE OPSIZE_AM_ADD
	ldx #0
@look:
	lda f:weapon_type,x
	beq @new
	cmp <s_a
	beq @there
	inx
	inx
	cpx #WEAPONS * 2
	bne @look
	bra item_sound			; no place left
@new:
	sta f:weapon_xp,x
	sta f:weapon_max_ammo,x
	sta f:weapon_ammo,x
	inc
	sta f:weapon_level,x
	lda <s_a
	sta f:weapon_type,x
	phx
	jsl fsound_weapon
	plx
@there:
	lda f:weapon_max_ammo,x
	clc
	adc <s_b
	sta f:weapon_max_ammo,x
	sta <s_c
	lda f:weapon_ammo,x
	clc
	adc <s_b
	cmp <s_c
	bcc :+
	lda <s_c
:
	sta f:weapon_ammo,x
	jsl weapons_show
; the sound of something new, then the next command
item_sound:
	lda #SOUND_ITEM
	jsl fsound_effect
	NEXT

; <AM-: he loses a weapon. The first one is in his hand then, even when he never had the other
op_am_sub:	; weapon: the ones behind it move up
	BYTE_NUMBER 1
	tax
	ADVANCE OPSIZE_AM_SUB
	txa
	WEAPON_FIND @done
@move:
	cpx #(WEAPONS - 1) * 2
	beq @last
	.repeat 5, i
	lda f:weapon_type + i * WEAPONS * 2 + 2,x
	sta f:weapon_type + i * WEAPONS * 2,x
	.endrepeat
	inx
	inx
	bra @move
@last:
	lda #0
	sta f:weapon_type,x
@done:
	stz hud_weapon
	jmp shown

; <TAM: one weapon is exchanged for another, which begins at level 1
op_tam:	; weapon, the one that takes its place, shots more
	BYTE_NUMBER 2
	sta <s_b
	lda f:DATA_SCRIPTS + 3,x
	and #$00FF
	sta <s_c
	lda f:DATA_SCRIPTS + 1,x
	and #$00FF
	tax
	ADVANCE OPSIZE_TAM
	txa
	WEAPON_FIND @none
	lda <s_b
	sta f:weapon_type,x
	phx
	jsl fsound_weapon
	plx
	lda #1
	sta f:weapon_level,x
	dec
	sta f:weapon_xp,x
	lda f:weapon_max_ammo,x
	clc
	adc <s_c
	sta f:weapon_max_ammo,x
	lda f:weapon_ammo,x
	clc
	adc <s_c
	sta f:weapon_ammo,x
	bra shown
@none:
	NEXT

op_ae_add:	; all weapons full. A place without a weapon keeps its shots, as in the original (0x401FA0): <AM- leaves numbers there
	INY_AT
	ldx #WEAPONS * 2 - 2
@place:
	lda f:weapon_type,x
	beq :+
	lda f:weapon_max_ammo,x
	sta f:weapon_ammo,x
:
	dex
	dex
	bpl @place
	bra shown

op_zam:	; all weapons at level 1 without experience
	INY_AT
	ldx #WEAPONS * 2 - 2
:
	lda #1
	sta f:weapon_level,x
	dec
	sta f:weapon_xp,x
	dex
	dex
	bpl :-
; the display's copy, then the next command
shown:
	jsl weapons_show
	NEXT

; <AMJ: jump when he has the weapon
op_amj:	; weapon, event
	BYTE_NUMBER 1
	WEAPON_FIND @no
	NUMBER 2
	jmp op_jump
@no:
	NEXT_BY OPSIZE_AMJ

; weapons_show: far. The status display's copy of weapon_*: icon, level, shots of each place. In: weapon_*, hud_weapon. Changes hud_icon, hud_level, hud_ammo,
; hud_max_ammo, hud_weapons, and what weapon_values changes. Each gain, each hit and each step in which the Spur loads calls it, so the icons are sent again
; only when other weapons are in the list: they are away until they are there.
weapons_show:
	ldx #0
@next:
	lda f:weapon_type,x
	beq @end
	cmp hud_icon,x
	beq :+
	sta hud_icon,x
	jsl hud_icons_changed
:
	lda f:weapon_level,x
	sta hud_level,x
	lda f:weapon_ammo,x
	sta hud_ammo,x
	lda f:weapon_max_ammo,x
	sta hud_max_ammo,x
	inx
	inx
	cpx #HUD_WEAPONS_MAX * 2
	bne @next
@end:
	txa
	bne :+
	stz hud_icon			; no weapon: the display reads the first place nevertheless (status.s), and a game behind a death would show the dead one's level
	stz hud_level
	stz hud_ammo
	stz hud_max_ammo
:	lsr
	cmp hud_weapons
	beq :+
	sta hud_weapons
	jsl hud_icons_changed
:
	; fall through

; weapon_values: far. Experience of the weapon in use, and what its level needs. In: hud_weapon, weapon_*. Changes
; hud_xp, hud_max_xp, u_a. Not the level: that is weapons_show's
weapon_values:
	jsl sprites_level		; the pictures of its shots
	lda hud_weapon
	asl
	tax
	lda f:weapon_xp,x
	sta hud_xp
	lda f:weapon_level,x
	beq :+				; none yet
	dec
	asl
	sta <u_a
	lda f:weapon_type,x
	asl
	asl
	asl
	asl
	.assert WEAPON_SIZE = 16 && WEAPON_XP1 = 0 && WEAPON_XP3 = 4, error
	adc <u_a
	tax
	lda f:DATA_WEAPONS,x
:
	sta hud_max_xp
	rtl

; ---------------------------------------------------------------- items
; The list has each item once. Of Jellyfish Juice alone he may have more than one jar, when the option says so (set_jars): jars_more counts the others.
; Whoever has several keeps them when the option goes back to one.

; <IT+: he gets an item
op_it_add:
	BYTE_NUMBER 1
	sta <s_a
	ADVANCE OPSIZE_IT_ADD
	ldx #0
@look:
	lda f:inventory,x
	beq @new
	cmp <s_a
	beq @there
	inx
	inx
	cpx #ITEMS * 2
	bne @look
	bra @done			; no place left
@new:
	lda <s_a
	sta f:inventory,x
	bra @done
@there:	; one more jar. Only the chest gives one, and it has asked with JARS_FULL; the option may have changed behind that, in a pause
	cmp #ITEM_JUICE
	bne @done
	lda f:jars_more
	cmp #JARS_MOST - 1
	bcs @done
	inc
	sta f:jars_more
@done:
	jmp item_sound

; <IT-: he loses one
op_it_sub:
	BYTE_NUMBER 1
	sta <s_a
	ADVANCE OPSIZE_IT_SUB
	ldx #0
@look:
	lda f:inventory,x
	cmp <s_a
	beq @move
	inx
	inx
	cpx #ITEMS * 2
	bne @look
	NEXT
@move:
	cmp #ITEM_JUICE			; the item goes with its last jar
	bne @shift
	lda f:jars_more
	beq @shift
	dec
	sta f:jars_more
	bra @end
@shift:
	cpx #(ITEMS - 1) * 2
	beq @last
	lda f:inventory + 2,x
	sta f:inventory,x
	beq @end			; nothing behind it any more
	inx
	inx
	bra @shift
@last:
	lda #0
	sta f:inventory,x
@end:
	lda #0
	sta f:item_selected
	NEXT

; <ITJ: jump when he has the item, or, for JARS_FULL and JARS_MANY, by his jars
op_itj:	; item, event
	BYTE_NUMBER 1
	cmp #JARS_FULL
	bcs @jars
@item:
	sta <s_a
	ldx #0
@look:
	lda f:inventory,x
	cmp <s_a
	beq @yes
	inx
	inx
	cpx #ITEMS * 2
	bne @look
	NEXT_BY OPSIZE_ITJ
@yes:
	NUMBER 2
	jmp op_jump
@jars:
	bne @many
	lda f:set_jars
	beq @juice
	lda f:jars_more
	cmp #JARS_MOST - 1
	bcs @yes
@no:
	NEXT_BY OPSIZE_ITJ
@many:
	lda f:set_jars
	beq @no
@juice:
	lda #ITEM_JUICE
	bra @item

; <EQ+, <EQ-: he puts something on, or takes it off. The number has a bit for each piece (EQUIP_*)
op_eq_add:
	ADVANCE OPSIZE_EQ_ADD
	NUMBER 1
	ora p_equipment
equip:	; In: A = all that he wears now. The interface's counter runs as long as he wears it (0x41A430 looks at the equipment in every step). begin_game takes it from him
	pha
	and #EQUIP_COUNTER
	sta hud_clock_on
	pla
	jsl player_equip
	NEXT
op_eq_sub:
	ADVANCE OPSIZE_EQ_SUB
	NUMBER 1
	eor #$FFFF
	and p_equipment
	bra equip

op_ps_add:	; place, event: a pair for the teleporter
	BYTE_NUMBER 1
	sta <s_a
	lda f:DATA_SCRIPTS + 2,x
	sta <s_b
	ldx #0
@look:
	lda f:teleporter,x
	beq @here
	cmp <s_a
	beq @here
	inx
	inx
	inx
	inx
	cpx #TELEPORTS * 4
	bne @look
	bra @done			; no place left
@here:
	lda <s_a
	sta f:teleporter,x
	lda <s_b
	sta f:teleporter + 2,x
@done:
	NEXT_BY OPSIZE_PS_ADD

; ---------------------------------------------------------------- maps

; <MP+: the map of a room is known
op_mp_add:	; room
	BYTE_NUMBER 1
	FLAG_PLACE
	lda f:seen_maps,x
	ora <s_a
	sta f:seen_maps,x
	NEXT_BY OPSIZE_MP_ADD
op_mpj:		; event: jump when the map of this room is known
	lda script_page
	lsr
	FLAG_PLACE
	lda f:seen_maps,x
	and <s_a
	bne :+
	NEXT_BY OPSIZE_MPJ
:
	NUMBER 1
	jmp op_jump

; ---------------------------------------------------------------- life

; <ML+: a life capsule: he can have more, and has so much more at once
op_ml_add:
	BYTE_NUMBER 1
	sta <s_a
	clc
	adc p_hp_most
	cmp #MOST_LIFE
	bcc :+
	lda #MOST_LIFE
:
	sta p_hp_most
	lda <s_a			; the life itself has no limit here
	clc
	adc p_hp
	sta p_hp
	sta health_shown		; as player_heal
	NEXT_BY OPSIZE_ML_ADD
