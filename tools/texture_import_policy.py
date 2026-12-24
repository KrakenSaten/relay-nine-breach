"""Texture import policy for Relay Nine: BREACH.

Writes the import parameters below into the .import sidecars, or with --check
reports any file that does not follow them (exit code 1). After a change, run
`godot --headless --path . --import` so Godot rebuilds the imported textures.

Policy (one rule per kind of texture; see docs/REPORT_M51.md):

  colour / data maps   albedo, arm (AO+roughness+metal), Poly Haven diff, arm,
                       emissive. VRAM-compressed, high quality (BC7), mipmaps.
  normal maps          VRAM-compressed as two-channel normal maps (RGTC), mipmaps.
  not loaded           ao / rough / metal maps in assets/textures: MatLib only
                       loads albedo, arm and normal. Left as they are and kept
                       out of the export.
  decals               left lossless: small, alpha-edged, and the renderer packs
                       them into its own atlas.

Usage:  python tools/texture_import_policy.py [--check]
"""
import glob
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

COLOUR = {"compress/mode": "2", "compress/high_quality": "true", "compress/normal_map": "0", "mipmaps/generate": "true"}
NORMAL = {"compress/mode": "2", "compress/high_quality": "false", "compress/normal_map": "1", "mipmaps/generate": "true"}


def classify(rel):
    """Returns the parameter set for a texture, or None to leave it alone."""
    stem = os.path.splitext(os.path.basename(rel))[0]
    if rel.startswith("assets/textures/"):
        if stem == "normal":
            return NORMAL
        if stem in ("albedo", "arm", "detail"):
            return COLOUR
        return None
    if rel.startswith("assets/models/generated/"):   # Image_0 colour, Image_1 occlusion+roughness+metal, Image_2 normal
        return NORMAL if stem.endswith("_Image_2") else COLOUR
    if rel.startswith("assets/models/ph/"):
        return NORMAL if "_nor_gl_" in stem else COLOUR
    return None


def main():
    check = "--check" in sys.argv
    patterns = ["assets/textures/*/*.jpg.import", "assets/textures/*/*.png.import", "assets/models/ph/*.jpg.import", "assets/models/ph/*.png.import", "assets/models/generated/*.jpg.import"]
    changed, wrong, counts = [], [], {"colour": 0, "normal": 0, "untouched": 0}
    for pattern in patterns:
        for path in sorted(glob.glob(os.path.join(ROOT, pattern))):
            rel = os.path.relpath(path, ROOT).replace(os.sep, "/")[: -len(".import")]
            params = classify(rel)
            if params is None:
                counts["untouched"] += 1
                continue
            counts["normal" if params is NORMAL else "colour"] += 1
            with open(path, encoding="utf-8", newline="") as f:
                text = f.read()
            new = text
            for key, value in params.items():
                pat = re.compile(r"^" + re.escape(key) + r"=.*$", re.M)
                if not pat.search(new):
                    raise SystemExit("%s: missing parameter %s" % (rel, key))
                new = pat.sub(key + "=" + value, new)
            if new != text:
                if check:
                    wrong.append(rel)
                else:
                    with open(path, "w", encoding="utf-8", newline="") as f:
                        f.write(new)
                    changed.append(rel)
    print("colour/data maps: %(colour)d   normal maps: %(normal)d   left untouched: %(untouched)d" % counts)
    if check:
        for rel in wrong:
            print("NOT FOLLOWING POLICY: " + rel)
        print("%d file(s) do not follow the texture import policy" % len(wrong))
        return 1 if wrong else 0
    print("%d sidecar(s) updated%s" % (len(changed), "; now run: godot --headless --path . --import" if changed else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main())
