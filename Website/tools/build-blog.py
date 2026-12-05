"""Build the claude-blog articles into the site.

    ~/.claude-blog-venv/bin/python tools/build-blog.py [slug ...]

Each guide's article lives in blog/<slug>/<slug>.md (written by claude-blog's researcher and writer agents), with its
hero.<ext> and any images beside it. This renders it with claude-blog's own renderer (blog_render.py, its page design)
and writes public/<slug>.html, the same address the guide always had. Run tools/make-guides.py first: it skips guides
that have an article here but still writes the hub, sitemap and llms.txt.

After rendering, the page is adjusted only where the site needs it:
- Images move to /assets/blog/<slug>/, since every page sits at the site root (the renderer assumes <canonical>/hero.jpg).
- app-demo.gif becomes the app's real looping MP4 (/assets/guides/<slug>.mp4), app-still.webp the existing still.
- Body images get lazy loading and their pixel size, as claude-blog's reviewer asked.
Markdown fix before rendering: a list right after a bold line in a quote box (Key Takeaways) needs a blank quote line,
or the renderer prints the bullets as one paragraph.
"""
import html
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile

from PIL import Image

WEB = pathlib.Path(__file__).resolve().parent.parent
BLOG, PUBLIC = WEB / "blog", WEB / "public"
SITE = "https://yummyorange.com"
RENDER = pathlib.Path.home() / ".claude/scripts/blog_render.py"
IMG_EXT = (".jpg", ".jpeg", ".png", ".webp", ".gif", ".svg", ".avif")
EXTRA_CSS = ("<style>.yo-demo{margin:1.75rem 0}.yo-demo video{display:block;width:100%;height:auto;border-radius:12px}"
             "article img[src*='/meme-']{display:block;width:auto;max-width:100%;max-height:min(560px,80vh);margin-inline:auto}</style>")


def fix_markdown(md):
    out = []
    for line in md.split("\n"):
        if out and re.match(r">\s*[-*]\s", line) and out[-1].startswith(">") and not re.match(r">\s*([-*]\s|$)", out[-1]):
            out.append(">")
        out.append(line)
    return "\n".join(out)


def build(slug):
    src = BLOG / slug
    md = src / f"{slug}.md"
    text = fix_markdown(md.read_text(encoding="utf-8"))
    local = sorted(set(re.findall(r"!\[[^\]]*\]\(([^)\s:]+)\)", text)))
    heroes = [p for p in src.iterdir() if p.stem == "hero" and p.suffix in (".jpg", ".jpeg", ".png", ".webp")]
    with tempfile.TemporaryDirectory() as tmp:
        tmp = pathlib.Path(tmp)
        (tmp / f"{slug}.md").write_text(text, encoding="utf-8")
        for h in heroes:
            shutil.copy2(h, tmp / h.name)
        r = subprocess.run([sys.executable, str(RENDER), "--md", str(tmp / f"{slug}.md"), "--out-dir", str(tmp),
                            "--pdf-engine", "none"], capture_output=True, text=True)
        if r.returncode != 0 or not (tmp / f"{slug}.html").exists():
            sys.exit(f"{slug}: render failed\n{r.stdout}\n{r.stderr}")
        page = (tmp / f"{slug}.html").read_text(encoding="utf-8")
        warnings = [l for l in r.stderr.splitlines() if l.strip()]

    assets = PUBLIC / "assets/blog" / slug
    if assets.exists():
        shutil.rmtree(assets)
    assets.mkdir(parents=True)
    page = page.replace(f"{SITE}/{slug}/", f"{SITE}/assets/blog/{slug}/")
    for h in heroes:
        shutil.copy2(h, assets / h.name)
        page = page.replace(f'src="{h.name}"', f'src="/assets/blog/{slug}/{h.name}" fetchpriority="high"')

    def image(m):
        tag = m.group(0)
        name = html.unescape(re.search(r'src="([^"]+)"', tag).group(1))
        alt = re.search(r'alt="([^"]*)"', tag)
        alt = alt.group(1) if alt else ""
        if name == "app-demo.gif":
            return (f'<figure class="yo-demo"><video src="/assets/guides/{slug}.mp4" width="800" height="500" autoplay muted '
                    f'loop playsinline preload="metadata" aria-label="{alt}"></video></figure>')
        if name == "app-still.webp":
            path, url = PUBLIC / "assets/guides" / f"{slug}.webp", f"/assets/guides/{slug}.webp"
        elif "://" in name or name.startswith("/"):
            return tag
        else:
            f = src / name
            if not f.exists():
                sys.exit(f"{slug}: image {name} is missing from blog/{slug}/")
            shutil.copy2(f, assets / f.name)
            path, url = f, f"/assets/blog/{slug}/{f.name}"
        if path.suffix == ".svg":
            box = re.search(r'viewBox="[\d.]+ [\d.]+ ([\d.]+) ([\d.]+)"', path.read_text(encoding="utf-8"))
            size = f' width="{round(float(box.group(1)))}" height="{round(float(box.group(2)))}"' if box else ""
        else:
            with Image.open(path) as im:
                size = f' width="{im.width}" height="{im.height}"'
        return f'<img alt="{alt}" src="{url}"{size} loading="lazy" decoding="async">'

    page = re.sub(r'<p>(<img\b[^>]*src="app-demo\.gif"[^>]*>)</p>', r"\1", page)
    page = re.sub(r'<img\b(?![^>]*fetchpriority)[^>]*>', image, page)
    page = page.replace("</head>", EXTRA_CSS + "\n</head>", 1)
    for name in local:
        if name not in ("app-demo.gif", "app-still.webp") and f'src="{name}"' in page:
            sys.exit(f"{slug}: {name} was not moved")
    (PUBLIC / f"{slug}.html").write_text(page, encoding="utf-8")
    words = len(re.sub(r"<[^>]+>", " ", re.search(r"<article.*</article>", page, re.S).group(0)).split())
    print(f"{slug}: {words} words, {len(local)} images" + (f"; renderer: {'; '.join(warnings)}" if warnings else ""))


slugs = sys.argv[1:] or sorted(p.name for p in BLOG.iterdir() if (p / f"{p.name}.md").exists())
for s in slugs:
    build(s)
