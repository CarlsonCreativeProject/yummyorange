"""Fetch the licensed pictures a claude-blog article asks for, from Wikimedia Commons.

    ~/.claude-blog-venv/bin/python tools/blog-assets.py hero <slug> "File:Name.jpg"
    ~/.claude-blog-venv/bin/python tools/blog-assets.py meme <slug> "File:Name.jpg" "TOP TEXT" "BOTTOM TEXT" <out-name>

The licence is read from Commons itself; only CC0, public domain, CC BY and CC BY-SA files are taken.
hero: a 1200x630 crop saved as blog/<slug>/hero.jpg, with hero-credit.txt. Prints the credit line the article needs
when the licence asks for one. meme: the photo with top and bottom captions, saved as blog/<slug>/<out-name>.jpg;
prints the credit line, which notes the caption was added.
"""
import io
import json
import pathlib
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

from PIL import Image, ImageDraw, ImageFont

BLOG = pathlib.Path(__file__).resolve().parent.parent / "blog"
UA = {"User-Agent": "yummyorange-site-build/1.0"}
FONT = "/System/Library/Fonts/Supplemental/Impact.ttf"
OK = re.compile(r"^(CC0|Public domain|PD|CC BY(-SA)? [\d.]+)", re.I)


def fetch(url, limit=25_000_000):
    if not url.startswith("https://") or urllib.parse.urlparse(url).hostname not in ("commons.wikimedia.org", "upload.wikimedia.org", "thumb.wikimedia.org"):
        sys.exit(f"refusing {url}")
    for attempt in range(6):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=30) as r:
                data = r.read(limit + 1)
            break
        except urllib.error.HTTPError as e:
            if e.code != 429 or attempt == 5:
                raise
            time.sleep(min(60, int(e.headers.get("Retry-After") or 0) or 5 * 2 ** attempt))
    if len(data) > limit:
        sys.exit("file too large")
    return data


def info(title, width):
    title = title if title.startswith("File:") else "File:" + title
    q = urllib.parse.urlencode({"action": "query", "format": "json", "titles": title, "prop": "imageinfo",
                                "iiprop": "url|size|extmetadata", "iiurlwidth": width,
                                "iiextmetadatafilter": "LicenseShortName|LicenseUrl|Artist|ObjectName"})
    pages = json.loads(fetch("https://commons.wikimedia.org/w/api.php?" + q))["query"]["pages"]
    p = next(iter(pages.values()))
    if "imageinfo" not in p:
        sys.exit(f"{title}: not found on Commons")
    ii = p["imageinfo"][0]
    m = ii.get("extmetadata", {})
    lic = m.get("LicenseShortName", {}).get("value", "")
    if not OK.match(lic):
        sys.exit(f"{title}: licence {lic!r} is not CC0, public domain, CC BY or CC BY-SA")
    artist = re.sub(r"<[^>]+>", "", m.get("Artist", {}).get("value", "")).strip() or "unknown"
    return {"title": p["title"], "page": ii["descriptionurl"], "license": lic,
            "license_url": m.get("LicenseUrl", {}).get("value", ""), "artist": artist,
            "width": ii["width"], "height": ii["height"], "url": ii.get("thumburl") or ii["url"]}


def needs_credit(lic):
    return lic.upper().startswith("CC BY")


def credit(i, what, modified=False):
    name = i["title"].removeprefix("File:").rsplit(".", 1)[0]
    lic = f"[{i['license']}]({i['license_url']})" if i["license_url"] else i["license"]
    by = "" if re.search(r"not required|unknown", i["artist"], re.I) else f" by {i['artist']}"
    return f"*{what}: [“{name}”]({i['page']}){by}, {lic}, via Wikimedia Commons{'; caption added' if modified else ''}.*"


def hero(slug, title):
    i = info(title, 1920)
    if i["width"] < 1200:
        sys.exit(f"{title}: only {i['width']} px wide")
    im = Image.open(io.BytesIO(fetch(i["url"]))).convert("RGB")
    W, H = 1200, 630
    s = max(W / im.width, H / im.height)
    im = im.resize((round(im.width * s), round(im.height * s)), Image.LANCZOS)
    l, t = (im.width - W) // 2, (im.height - H) // 2
    d = BLOG / slug
    im.crop((l, t, l + W, t + H)).save(d / "hero.jpg", quality=86, optimize=True, progressive=True)
    (d / "hero-credit.txt").write_text(
        f"Hero: {i['title']} by {i['artist']}, via Wikimedia Commons ({i['page']}). License: {i['license']} "
        f"({i['license_url'] or 'n/a'}). Cropped to 1200x630.\n", encoding="utf-8")
    print(json.dumps({"license": i["license"], "credit": credit(i, "Cover photo") if needs_credit(i["license"]) else None}))


def meme(slug, title, top, bottom, out):
    i = info(title, 1200)
    im = Image.open(io.BytesIO(fetch(i["url"]))).convert("RGB")
    if im.width > 1200:
        im = im.resize((1200, round(im.height * 1200 / im.width)), Image.LANCZOS)
    W, H = im.size
    d = ImageDraw.Draw(im)

    def put(text, at_top):
        size = max(28, W // 17)
        while True:
            f = ImageFont.truetype(FONT, size)
            lines, cur = [], ""
            for w in text.split():
                t = (cur + " " + w).strip()
                if d.textlength(t, font=f) <= W - 60:
                    cur = t
                else:
                    lines.append(cur)
                    cur = w
            lines.append(cur)
            if len(lines) <= 2 or size <= 28:
                break
            size -= 4
        lh = size + 6
        y = 16 if at_top else H - lh * len(lines) - 20
        for ln in lines:
            d.text(((W - d.textlength(ln, font=f)) / 2, y), ln, font=f, fill="white",
                   stroke_width=max(3, size // 14), stroke_fill="black")
            y += lh

    if top:
        put(top.upper(), True)
    if bottom:
        put(bottom.upper(), False)
    im.save(BLOG / slug / f"{out}.jpg", quality=86, optimize=True, progressive=True)
    print(json.dumps({"file": f"{out}.jpg", "license": i["license"], "credit": credit(i, "Base photo", True)}))


cmd, *a = sys.argv[1:]
{"hero": hero, "meme": meme}[cmd](*a)
