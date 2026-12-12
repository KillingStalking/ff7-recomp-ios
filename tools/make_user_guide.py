#!/usr/bin/env python3
"""The user guide, from docs/GUIDE.md (the one source, as GitHub shows it):

  - writes the guide's own table of contents, between its "contents" markers;
  - makes the copy the app shows in Settings > User guide, in
    ios/FF7Recomp/Resources/UserGuide: guide.html, sections.json (the contents and what the
    search looks through: titles, text, and the A-Z index's words) and the pictures, scaled
    down, the GIFs as small videos.

    python3 tools/make_user_guide.py            # after editing docs/GUIDE.md; commit both
    python3 tools/make_user_guide.py --check    # fails if the app's copy is out of date

Only new pictures need ffmpeg. The Markdown it knows is what the guide uses: headings,
paragraphs, lists, tables, quotes with a GitHub alert, rules, bold, code, links, <p> pictures.
"""
import hashlib, html, json, os, re, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.path.join(ROOT, "docs")
GUIDE = os.path.join(DOCS, "GUIDE.md")
OUT = os.path.join(ROOT, "ios/FF7Recomp/Resources/UserGuide")
REPO = "https://github.com/eepykith/ff7-recomp-ios"
BEGIN, END = "<!-- contents: written by tools/make_user_guide.py -->", "<!-- /contents -->"
INDEX = "A-Z index"
CHECK = "--check" in sys.argv[1:]


def slug(title):
    """GitHub's anchor for a heading."""
    return re.sub(r"[^\w\- ]", "", plain(title).lower()).replace(" ", "-")


def plain(md):
    md = re.sub(r"<[^>]+>", "", md)
    md = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", md)
    return md.replace("**", "").replace("`", "").strip()


def headings(lines):
    return [(len(m[1]), m[2].strip()) for m in (re.match(r"(#{1,4}) (.+)", l) for l in lines) if m]


def contents(lines):
    out, chapter = [], 0
    for level, title in headings(lines):
        if level == 1 or title == "Contents":
            continue
        link = f"[{title}](#{slug(title)})"
        if level == 2:
            chapter += 1
            out.append(f"{chapter}. **{link}**")
        else:
            out.append(" " * (4 if level == 3 else 8) + "- " + link)
    return "\n".join(out)


# ---- pictures ---------------------------------------------------------------------------------
class Media:
    def __init__(self):
        self.dir = os.path.join(OUT, "media")
        self.sizes_path = os.path.join(self.dir, "sizes.json")
        self.sizes = json.load(open(self.sizes_path)) if os.path.exists(self.sizes_path) else {}
        self.used = {}

    def add(self, src):
        path = os.path.join(DOCS, src)
        digest = hashlib.sha256(open(path, "rb").read()).hexdigest()[:8]
        stem, ext = os.path.splitext(os.path.basename(src))
        name = f"{stem}-{digest}" + (".mp4" if ext == ".gif" else ".jpg")
        out = os.path.join(self.dir, name)
        if name not in self.sizes or not os.path.exists(out):
            if CHECK:
                sys.exit(f"the app's user guide lacks {src}: run tools/make_user_guide.py")
            os.makedirs(self.dir, exist_ok=True)
            fit = "scale='trunc(min(900,iw)/2)*2':-2"
            if ext == ".gif":
                how = ["-vf", fit, "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "26", "-preset", "slow",
                       "-movflags", "+faststart", "-an"]
            else:
                how = ["-vf", fit, "-frames:v", "1", "-q:v", "4"]
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path, *how, "-map_metadata", "-1", out], check=True)
            wh = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v", "-show_entries", "stream=width,height",
                                 "-of", "csv=p=0", out], check=True, capture_output=True, text=True).stdout
            self.sizes[name] = [int(x) for x in wh.strip().split(",")[:2]]
        self.used[name] = self.sizes[name]
        return name, self.sizes[name]

    def finish(self, write):
        write(self.sizes_path, json.dumps(self.used, indent=1, sort_keys=True) + "\n")
        for f in os.listdir(self.dir):
            if f != "sizes.json" and f not in self.used:
                if CHECK:
                    sys.exit(f"the app's user guide has an old picture, {f}: run tools/make_user_guide.py")
                os.remove(os.path.join(self.dir, f))


# ---- Markdown to HTML --------------------------------------------------------------------------
def href(url):
    """Links out of the guide go to the repository on GitHub."""
    if url.startswith(("#", "http")):
        return url
    path, _, frag = url.partition("#")
    path = os.path.normpath(os.path.join("docs", path))
    return f"{REPO}/blob/main/{path}" + (f"#{frag}" if frag else "")


def inline(md):
    parts = re.split(r"(`[^`]+`)", md)
    for i, p in enumerate(parts):
        if i % 2:
            parts[i] = f"<code>{html.escape(p[1:-1])}</code>"
            continue
        p = html.escape(p, quote=False).replace("&lt;br&gt;", "<br>")
        p = re.sub(r"\[((?:[^\[\]])+)\]\(([^)]+)\)", lambda m: f'<a href="{href(m[2])}">{m[1]}</a>', p)
        parts[i] = p
    return re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", "".join(parts))


def pictures(block, media):
    def one(m):
        tag = m[0]
        attr = dict(re.findall(r'(\w+)="([^"]*)"', tag))
        name, (w, h) = media.add(attr["src"])
        size = f'width="{w}" height="{h}" style="width:{attr.get("width", w)}px"'
        if name.endswith(".mp4"):
            return f'<video src="media/{name}" {size} aria-label="{attr["alt"]}" preload="none" muted loop playsinline></video>'
        return f'<img src="media/{name}" {size} alt="{attr["alt"]}" loading="lazy">'
    return '<p class="pictures">' + re.sub(r"<img [^>]+>", one, re.sub(r"</?p[^>]*>", "", block)) + "</p>"


LIST = re.compile(r"(\s*)(-|\d+\.) (.*)")


def blocks(lines, media):
    out, i = [], 0
    while i < len(lines):
        line = lines[i]
        if not line.strip() or line.startswith("<!--"):
            i += 1
        elif m := re.match(r"(#{1,4}) (.+)", line):
            n = len(m[1])
            out.append(f'<h{n} id="{slug(m[2])}">{inline(m[2])}</h{n}>')
            i += 1
        elif re.fullmatch(r"-{3,}", line.strip()):
            out.append("<hr>")
            i += 1
        elif line.startswith("<p"):
            j = i
            while "</p>" not in lines[j]:
                j += 1
            out.append(pictures(" ".join(lines[i:j + 1]), media))
            i = j + 1
        elif line.startswith(">"):
            j = i
            while j < len(lines) and lines[j].startswith(">"):
                j += 1
            body = [re.sub(r"^> ?", "", l) for l in lines[i:j]]
            kind = re.fullmatch(r"\[!(\w+)\]", body[0].strip())
            if not kind:
                sys.exit(f"a quote without a [!KIND]: {body[0]}")
            k = kind[1].lower()
            out.append(f'<div class="note {k}"><p class="kind">{k.capitalize()}</p>' + blocks(body[1:], media) + "</div>")
            i = j
        elif line.startswith("|"):
            j = i
            while j < len(lines) and lines[j].startswith("|"):
                j += 1
            rows = [[inline(c.strip()) for c in l.strip().strip("|").split("|")] for l in lines[i:j]]
            if any(len(r) != len(rows[0]) for r in rows):
                sys.exit(f"uneven table at: {line}")
            t = "<thead><tr>" + "".join(f"<th>{c}</th>" for c in rows[0]) + "</tr></thead><tbody>"
            t += "".join("<tr>" + "".join(f"<td>{c}</td>" for c in r) + "</tr>" for r in rows[2:])
            out.append(f'<div class="table"><table class="c{len(rows[0])}">{t}</tbody></table></div>')
            i = j
        elif m := LIST.match(line):
            tag, items = ("ul" if m[2] == "-" else "ol"), []
            while i < len(lines) and (m := LIST.match(lines[i])) and not m[1]:
                pad, body = len(m[2]) + 1, [m[3]]
                i += 1
                while i < len(lines) and (lines[i].startswith(" " * pad) or
                                          (not lines[i].strip() and i + 1 < len(lines) and lines[i + 1].startswith(" " * pad))):
                    body.append(lines[i][pad:])
                    i += 1
                items.append("<li>" + re.sub(r"^<p>(.*?)</p>", r"\1", blocks(body, media), count=1, flags=re.S) + "</li>")
                if i < len(lines) and not lines[i].strip() and i + 1 < len(lines) and LIST.match(lines[i + 1]):
                    i += 1
            out.append(f"<{tag}>" + "".join(items) + f"</{tag}>")
        else:
            j = i
            while j < len(lines) and lines[j].strip() and not re.match(r"(#|>|\||<p|\s*(-|\d+\.) )", lines[j]):
                j += 1
            if j == i:
                sys.exit(f"not understood: {line}")
            out.append("<p>" + inline(" ".join(l.strip() for l in lines[i:j])) + "</p>")
            i = j
    return "\n".join(out)


# ---- the contents and the search's text ----------------------------------------------------------
def sections(lines):
    words, inside = {}, False
    for l in lines:
        if l.startswith("## "):
            inside = l[3:].strip() == INDEX
        elif inside and l.startswith("| **"):
            for entry in l.strip("| ").split("|")[1].split("<br>"):
                word = entry.split(":")[0].strip()
                for anchor in re.findall(r"\(#([^)]+)\)", entry):
                    words.setdefault(anchor, []).append(word)
    out, chapter = [], ""
    for i, l in enumerate(lines):
        if l.lstrip().startswith("|") and i + 1 < len(lines) and re.fullmatch(r"[|\s:-]+", lines[i + 1]) and "-" in lines[i + 1]:
            continue                                   # a table's headings
        m = re.match(r"(#{1,4}) (.+)", l)
        if m:
            if len(m[1]) == 1:
                out.append(None)
                continue
            title = plain(m[2])
            if len(m[1]) == 2:
                chapter = title
            out.append({"id": slug(m[2]), "title": title, "level": len(m[1]), "chapter": chapter,
                        "words": words.get(slug(m[2]), []), "text": []})
        elif out and out[-1] is not None:
            if re.fullmatch(r"[|\s:-]*", l) or l.startswith("<"):
                continue
            t = plain(re.sub(r"\[!\w+\]", "", re.sub(r"^\s*(>|-|\d+\.)\s?", "", l)))
            if l.lstrip().startswith("|"):             # a row: "Half: Half damage."
                cells = [c.strip() for c in t.strip("|").split("|") if c.strip()]
                t = cells[0] + (": " if len(cells) > 1 else "") + ", ".join(cells[1:])
                t += "" if t.endswith((".", "!", "?")) else "."
            elif re.match(r"\s*(-|\d+\.) ", l) and not t.endswith((".", ":", "!", "?")) and not (
                    i + 1 < len(lines) and re.match(r"\s+\S", lines[i + 1])):
                t += "."
            if t:
                out[-1]["text"].append(t)
    out = [s for s in out if s]
    for s in out:
        s["text"] = "" if s["title"] == INDEX else " ".join(s["text"])
    return out


CSS = """
:root { color-scheme: light dark; --line: #8884; --soft: #8881; --link: #0a6cff; --gold: #b8860b; }
@media (prefers-color-scheme: dark) { :root { --link: #5aa9ff; --gold: #f0c040; } }
* { box-sizing: border-box; }
html { -webkit-text-size-adjust: 100%; scroll-padding-top: 12px; }
body { font: -apple-system-body; line-height: 1.5; margin: 0 auto; max-width: 820px;
  padding: 4px max(18px, env(safe-area-inset-right)) 60px max(18px, env(safe-area-inset-left)); overflow-wrap: break-word; }
h1, h2, h3, h4 { line-height: 1.25; margin: 1.6em 0 .5em; }
h1 { font-size: 1.7em; margin-top: .6em; } h2 { font-size: 1.5em; border-bottom: 1px solid var(--line); padding-bottom: .3em; }
h3 { font-size: 1.2em; } h4 { font-size: 1.03em; }
p, ul, ol { margin: .7em 0; } li { margin: .35em 0; } ul, ol { padding-left: 1.4em; }
a { color: var(--link); text-decoration: none; }
code { font: .9em ui-monospace, monospace; background: var(--soft); padding: .1em .35em; border-radius: 5px; }
hr { display: none; }
.table { margin: 1em 0; overflow-x: auto; }
table { border-collapse: collapse; width: 100%; font-size: .93em; }
th, td { border: 1px solid var(--line); padding: 8px 10px; text-align: left; vertical-align: top; }
th { background: var(--soft); }
table.c4, table.c5 { min-width: 560px; }
.note { border-left: 4px solid var(--link); background: var(--soft); border-radius: 0 8px 8px 0; padding: 8px 14px; margin: 1em 0; }
.note p { margin: .3em 0; } .note .kind { font-weight: 700; color: var(--link); }
.note.warning, .note.important { border-color: #d9772b; } .note.warning .kind, .note.important .kind { color: #d9772b; }
.note.tip { border-color: #2e9e5b; } .note.tip .kind { color: #2e9e5b; }
.pictures { text-align: center; }
.pictures img, .pictures video { max-width: 100%; height: auto; border-radius: 10px; margin: 4px; }
mark { background: #ffd54a; color: #000; border-radius: 3px; }
"""

# The animations load and play while they are on screen. With Reduce Motion they wait for a tap.
JS = """
const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
const seen = new IntersectionObserver(es => { for (const e of es) e.isIntersecting ? e.target.play().catch(() => {}) : e.target.pause(); });
for (const v of document.querySelectorAll('video')) still ? (v.controls = true, v.preload = 'metadata') : seen.observe(v);
"""


def write(path, text):
    old = open(path, encoding="utf-8").read() if os.path.exists(path) else None
    if old == text:
        return
    if CHECK:
        sys.exit(f"{os.path.relpath(path, ROOT)} is out of date: run tools/make_user_guide.py")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, "w", encoding="utf-8").write(text)


def main():
    text = open(GUIDE, encoding="utf-8").read()
    a, b = text.index(BEGIN) + len(BEGIN), text.index(END)
    lines = text.split("\n")
    text = text[:a] + "\n" + contents(lines) + "\n" + text[b:]
    write(GUIDE, text)

    # every link in the guide, and every file it points at
    lines = text.split("\n")
    ids = [slug(t) for _, t in headings(lines)]
    if dup := {i for i in ids if ids.count(i) > 1}:
        sys.exit(f"two headings with one anchor: {dup}")
    for url in re.findall(r"\]\(([^)]+)\)", text):
        path, _, frag = url.partition("#")
        if url.startswith("http"):
            continue
        if not path and frag not in ids:
            sys.exit(f"no heading for #{frag}")
        if path:
            target = os.path.join(DOCS, path)
            if not os.path.exists(target):
                sys.exit(f"no file {path}")
            if frag and frag not in [slug(t) for _, t in headings(open(target, encoding="utf-8").read().split("\n"))]:
                sys.exit(f"no heading #{frag} in {path}")

    # the app has its own contents list
    toc = text.index("## Contents")
    lines = (text[:toc] + text[text.index(END) + len(END):]).split("\n")
    media = Media()
    body = blocks(lines, media)
    write(os.path.join(OUT, "guide.html"),
          '<!DOCTYPE html>\n<html lang="en"><head><meta charset="utf-8">'
          '<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">'
          f"<title>FF7Recomp user guide</title><style>{CSS}</style></head><body>\n{body}\n<script>{JS}</script></body></html>\n")
    write(os.path.join(OUT, "sections.json"), json.dumps(sections(lines), ensure_ascii=False, indent=1) + "\n")
    media.finish(write)
    size = sum(os.path.getsize(os.path.join(d, f)) for d, _, fs in os.walk(OUT) for f in fs)
    print(f"user guide: {len(ids)} headings, {len(media.used)} pictures, {size / 1e6:.1f} MB in the app")


main()
