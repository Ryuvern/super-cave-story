; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; For the files of the second walk (pass.s, after.s, contact.s). They live in a bank of their own, segment WALK: the engine's bank does not hold them
; and the weapons and the bosses too. engine_step comes in once a step with jsl. What others ask of these files has a far entry here, and step.s has
; a near one of the same name for the engine's bank; so the routines themselves have a name with walk_ in front here.
.global walk_place_player, walk_player_hurt, walk_script_start, walk_solid_soft
.define place_player walk_place_player
.define player_hurt walk_player_hurt
.define script_start walk_script_start
.define solid_soft walk_solid_soft
; The way out: a routine of the engine's bank, one of the four in step.s (out_*)
.macro ENGINE_CALL name			; 12 cycles more than jsr. Registers and flags pass through both ways
	.import .ident(.concat("out_", .string(name))) : far
	jsl .ident(.concat("out_", .string(name)))
.endmacro
