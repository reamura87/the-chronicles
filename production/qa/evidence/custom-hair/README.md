# Custom hair (painted front, generated sides): evidence

- `portrait-and-5-directions.png`: left to right, built-in hair, bald (the painter's backdrop), painted hair on the
  portrait; below, the same painted style on the world sprite facing down, front diagonal, side, back diagonal, back.
- `generated-views-test-paintings.png`: front, front diagonal and side views made by HairSynth from three test paintings
  (short, long, afro).
- Tests: `godot --headless --path . -s res://tests/hair_regress.gd`, `... res://tests/hair_editor_test.tscn`,
  `... res://tests/hair_save_test.tscn`.
- Not shown: a screenshot of the painter window itself (the checks ran headless; the painter's logic is tested, its layout was not looked at).
- `accessory-ponytail-topknot-parting.png`: feather over painted hair (portrait and sprites), a centre parting, a ponytail
  (top row) and a topknot (bottom row) chosen on the preview page.
