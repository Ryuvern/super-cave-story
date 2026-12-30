; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; What the sprites want to know of Quote (src/sprites/cells.s, quote.s): numbers of the engine that no file of its own exports. A file of its own, so that
; tools/names (OBJECT_PARTS in parts.py) counts them as the engine's
.include "engine.inc"
.export p_dir, p_flags, p_equipment, p_touch, p_unit, p_x, p_y
