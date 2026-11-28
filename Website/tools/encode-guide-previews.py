"""Turns tools/record-guide-previews.js captures into the guide tiles' previews: a 16:10 H.264 loop (no sound) and a
WebP still for each, light and dark, and writes each loop's start (the still's moment) into tools/guide-previews.json.
   python3 tools/encode-guide-previews.py <capture-dir> public/assets/guides [name ...]
Needs ffmpeg (~/.local/bin) and cwebp (Homebrew)."""
import json, os, pathlib, subprocess, sys, tempfile

OUT, ASSETS, *ONLY = sys.argv[1:]
FF = os.path.expanduser("~/.local/bin/ffmpeg")
W, H, FPS, FADE = 800, 500, 30, 0.35
PAD, MINW = 20, 560
os.makedirs(ASSETS, exist_ok=True)
STARTS = pathlib.Path(__file__).resolve().parent / "guide-previews.json"
starts = json.loads(STARTS.read_text()) if STARTS.exists() else {}

for name in sorted(ONLY or os.listdir(OUT)):
    d = os.path.join(OUT, name)
    m = json.load(open(os.path.join(d, "meta.json")))
    t, r, k = m["times"], m["rect"], m["dpr"]
    frames = sorted(os.listdir(os.path.join(d, "frames")))
    # A 16:10 box around where things happen (the file, the wheel, the result), inside the demo area; the whole area
    # (its largest 16:10 box) when nothing was marked.
    maxw = min(r["w"], r["h"] * 1.6)
    fo = m.get("focus") or []
    if fo:
        x0 = min(f["x"] for f in fo) - PAD; y0 = min(f["y"] for f in fo) - PAD
        x1 = max(f["x"] + f["w"] for f in fo) + PAD; y1 = max(f["y"] + f["h"] for f in fo) + PAD
        cw = min(maxw, max(MINW, x1 - x0, (y1 - y0) * 1.6)); ch = cw / 1.6
        cx = (x0 + x1) / 2 - cw / 2; cy = (y0 + y1) / 2 - ch / 2
        cx = min(max(cx, r["x"]), r["x"] + r["w"] - cw); cy = min(max(cy, r["y"]), r["y"] + r["h"] - ch)
    else:
        cw = maxw; ch = cw / 1.6
        cx = r["x"] + (r["w"] - cw) / 2; cy = r["y"] + (r["h"] - ch) / 2
    crop = f"crop={int(cw*k)//2*2}:{int(ch*k)//2*2}:{int(cx*k)}:{int(cy*k)}"
    lst = tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False)
    for i, f in enumerate(frames):
        dur = (t[i + 1] - t[i]) if i + 1 < len(t) else 0.05
        lst.write(f"file '{os.path.join(d, 'frames', f)}'\nduration {max(dur, 0.001):.4f}\n")
    lst.write(f"file '{os.path.join(d, 'frames', frames[-1])}'\n")
    lst.close()
    total = t[-1] + 0.05
    base = f"[0]{crop},scale={W}:{H}:flags=lanczos,fps={FPS},format=yuv420p,split[a][b];" \
           f"[a]trim=start={FADE},setpts=PTS-STARTPTS[m];[b]trim=0:{FADE},setpts=PTS-STARTPTS[h];" \
           f"[m][h]xfade=transition=fade:duration={FADE}:offset={total - 2 * FADE:.3f}[v]"
    mp4 = os.path.join(ASSETS, f"{name}.mp4")
    subprocess.run([FF, "-loglevel", "error", "-y", "-f", "concat", "-safe", "0", "-i", lst.name, "-filter_complex", base,
                    "-map", "[v]", "-an", "-c:v", "libx264", "-preset", "veryslow", "-crf", "27", "-profile:v", "high",
                    "-pix_fmt", "yuv420p", "-movflags", "+faststart", mp4], check=True)
    # Poster: the moment the wheel is open over the chosen petal (what a still should say).
    p = m.get("poster") or total / 2
    idx = max(i for i, x in enumerate(t) if x <= p)
    png = os.path.join(d, "poster.png")
    subprocess.run([FF, "-loglevel", "error", "-y", "-i", os.path.join(d, "frames", frames[idx]), "-vf",
                    f"{crop},scale={W}:{H}:flags=lanczos", png], check=True)
    subprocess.run(["/opt/homebrew/bin/cwebp", "-quiet", "-q", "78", "-m", "6", png, "-o", os.path.join(ASSETS, f"{name}.webp")], check=True)
    os.unlink(lst.name)
    if not name.endswith("-dark"):
        starts[name] = round(max(0.0, p - FADE), 2)   # the loop drops its first FADE seconds
    print(f"{name}: {os.path.getsize(mp4)//1024} KB, {total - FADE:.2f}s, poster {os.path.getsize(os.path.join(ASSETS, name + '.webp'))//1024} KB")

STARTS.write_text(json.dumps(dict(sorted(starts.items())), indent=1) + "\n")
