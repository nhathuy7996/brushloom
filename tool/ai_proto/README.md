# AI character split prototype

Splits a character from a reference image into rig-ready layers (hidden
parts drawn in), writes `result.ora` for Brushloom, and reports the real
cost of the run from the API's token counts.

```
python tool/ai_proto/proto.py REF.png [--crop x0,y0,x1,y1] [--mode parts|sheet] [--quality low|medium|high]
python tool/ai_proto/proto.py REF.png --mode sheet --offline SHEET.png   # no API calls
```

- `combo` (default): a vision call lists the parts with boxes, pivots and
  order; one image edit makes a clean puppet sheet of exactly those parts;
  each piece is placed in its box (chamfer + colour search near scale 1).
  `--sheet out/.../sheet.png` reuses a sheet (only vision calls are paid).
- `parts`: a vision call lists the parts, then one image edit per
  part keeps only that part, completed, in place; a small chamfer + colour
  search corrects the last pixels.
- `sheet`: one image edit makes a parts sheet (like D:\CODE\animBara);
  parts are then searched on the reference (position, scale, rotation).

Key: `OPENAI_API_KEY` env var or `tool/ai_proto/.env` (git-ignored).
Output: `tool/ai_proto/out/<time>/` (git-ignored): `compare.png`
(reference | assembled | overlay), `exploded.png` (each layer alone),
`result.ora`, `report.json` (tokens, USD, seconds per step).

## rig.py (puppet kit on a template skeleton)

```
python tool/ai_proto/rig.py REF.png [--quality high] [--sheet out/rig-.../sheet.png]
```

Vision picks a template (humanoid / chibi) and extras (weapon, cape...);
one image edit draws the pieces in a neutral rest pose; vision marks the
joints; pieces are assembled on the skeleton. Writes `compare.png`
(reference | rest | skeleton | test pose), `joints.png`, `result.ora`,
`rig.json` (bones with pivots in .ora pixels) and `report.json`.
