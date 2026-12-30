; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Branches that reach any place of the file: jeq, jne, jcc, jcs, jmi, jpl (the assembler's own package). For the ways that are seldom gone:
; 2 cycles when not gone back to a known place near by, 3 elsewhere.
.if .not .definedmacro(jeq)
.macpack longbranch
.endif
