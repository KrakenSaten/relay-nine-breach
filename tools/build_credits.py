"""Builds legal/THIRD_PARTY_ASSETS.txt, the asset notice shipped inside the game.

The per-asset source tables in docs/SOURCES_*.md and assets/textures/SOURCES.txt
stay the single source of truth; this script only condenses them. Run it after
adding or removing third-party assets, and commit the result.

Usage:  python tools/build_credits.py [--check]     (--check: exit 1 if stale)
"""
import glob
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "legal", "THIRD_PARTY_ASSETS.txt")


def read(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        return f.read()


def polyhaven():
    """id -> (title, author) from docs/SOURCES_ENV.md, plus ids only named in SOURCES.txt."""
    out = {}
    blocks = re.split(r"^### ", read("docs/SOURCES_ENV.md"), flags=re.M)[1:]
    for b in blocks:
        head = re.match(r"(.+?) \(`([a-zA-Z0-9_]+)`\)", b)
        url = re.search(r"- URL: https://polyhaven\.com/a/(\S+)", b)
        author = re.search(r"- Authors?: (.+)", b)
        lic = re.search(r"- Licen[sc]e: (.+)", b)
        if not (head and url):
            continue
        if lic and "CC0" not in lic.group(1):
            raise SystemExit("Poly Haven asset %s is not CC0: %s" % (url.group(1), lic.group(1)))
        out[url.group(1)] = (head.group(1).strip(), author.group(1).strip() if author else "")
    for m in re.finditer(r"ph-assets/Textures/[a-z]+/\dk/([a-zA-Z0-9_]+)/", read("assets/textures/SOURCES.txt")):
        out.setdefault(m.group(1), (m.group(1).replace("_", " ").title(), ""))
    return out


def opengameart():
    """page url -> (asset, author, licence) from every docs/SOURCES_AUDIO*.md table."""
    out = {}
    for path in sorted(glob.glob(os.path.join(ROOT, "docs", "SOURCES_AUDIO*.md"))):
        with open(path, encoding="utf-8") as f:
            for line in f:
                cells = [c.strip() for c in line.strip().strip("|").split("|")]
                if len(cells) == 5 and cells[4].startswith("https://opengameart.org/content/"):
                    if "CC0" not in cells[3]:
                        raise SystemExit("%s: %s is not CC0 (%s)" % (os.path.basename(path), cells[1], cells[3]))
                    author = re.sub(r"\s+\)", ")", cells[2])
                    out[cells[4]] = (cells[1], author, cells[3])
    return out


def build():
    ph = polyhaven()
    oga = opengameart()
    lines = [
        "RELAY NINE: BREACH - THIRD-PARTY ASSETS",
        "",
        "Third-party material in this game is limited to the public-domain (CC0 1.0)",
        "assets listed below. CC0 does not require attribution; the authors are",
        "credited here with thanks. Everything else (weapons, Teslabot, facility kit,",
        "decals, synthesised audio, code) was made for this project.",
        "",
        "CC0 1.0 Universal: https://creativecommons.org/publicdomain/zero/1.0/",
        "",
        "MODELS AND TEXTURES - Poly Haven (https://polyhaven.com), CC0 1.0",
        "",
    ]
    for key in sorted(ph):
        title, author = ph[key]
        lines.append("  %s%s  -  https://polyhaven.com/a/%s" % (title, (" by " + author) if author else "", key))
    lines += ["", "SOUND RECORDINGS - OpenGameArt (https://opengameart.org), CC0", "",
              "Used as source recordings; edited, layered and mixed for this game.", ""]
    for url in sorted(oga, key=lambda u: oga[u][0].lower()):
        asset, author, lic = oga[url]
        note = "" if lic == "CC0" else "  [%s]" % lic
        lines.append("  %s by %s%s  -  %s" % (asset, author, note, url))
    lines += [
        "",
        "FONTS",
        "",
        "  The interface uses fonts installed with Windows (Bahnschrift, Segoe UI,",
        "  Cascadia Mono / Consolas). No font files are distributed with the game.",
        "",
    ]
    return "\n".join(lines)


def main():
    text = build()
    if "--check" in sys.argv:
        current = open(OUT, encoding="utf-8").read() if os.path.exists(OUT) else ""
        if current != text:
            print("legal/THIRD_PARTY_ASSETS.txt is out of date; run: python tools/build_credits.py")
            return 1
        print("legal/THIRD_PARTY_ASSETS.txt is up to date")
        return 0
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    print("wrote %s" % os.path.relpath(OUT, ROOT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
