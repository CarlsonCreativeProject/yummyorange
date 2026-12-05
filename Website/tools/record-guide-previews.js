// Records one short loop per guide from the site’s own demos (headless Chromium, CDP screencast), light and dark.
//   NODE_PATH="$(npm root -g)" node tools/record-guide-previews.js public <capture-dir> [slug …]   (needs Playwright)
// Writes <out>/<slug>[-dark]/frames/*.jpg + meta.json (frame times, crop, poster time); tools/encode-guide-previews.py turns them into the loops.
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
const [ROOT, OUT, ...ONLY] = process.argv.slice(2);
const MIME = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.webp': 'image/webp', '.png': 'image/png', '.jpg': 'image/jpeg', '.svg': 'image/svg+xml', '.mp4': 'video/mp4', '.json': 'application/json' };
const W = 900, H = 800, DPR = 2;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// Site patches for files the demo doesn't have (HEIC, MOV): the name, and the formats it offers.
// A file renamed for a scene: its name in the demo's data and on the page, and (when its extension changes) the
// formats it offers.
const VIDEO_TO = "convert: 'mov mkv webm gif mp3 m4a wma avi wmv'";
const RENAME = {
  heic: ['lake.png', 'IMG_2041.heic', "convert: 'jpg heic webp tiff avif gif bmp pdf pptx'", "convert: 'jpg png webp tiff avif gif bmp pdf pptx'"],
  mov: ['sunset.mp4', 'sunset.mov', VIDEO_TO, "convert: 'mp4 mkv webm gif mp3 m4a wma avi wmv'"],
  iphone: ['sunset.mp4', 'IMG_4127.MOV', VIDEO_TO, "convert: 'mp4 mkv webm gif mp3 m4a wma avi wmv'"],
  mkv: ['sunset.mp4', 'sunset.mkv', VIDEO_TO, "convert: 'mp4 mov webm gif mp3 m4a wma avi wmv'"],
  screen: ['sunset.mp4', 'Screen Recording.mov', VIDEO_TO, "convert: 'mp4 mkv webm gif mp3 m4a wma avi wmv'"],
  holiday: ['sunset.mp4', 'holiday.mp4'],
  clip: ['sunset.mp4', 'clip.mp4'],
  photo: ['lake.png', 'IMG_2041.jpg', "convert: 'jpg heic webp tiff avif gif bmp pdf pptx'", "convert: 'png heic webp tiff avif gif bmp pdf pptx'"],
  webp: ['lake.png', 'photo.webp', "convert: 'jpg heic webp tiff avif gif bmp pdf pptx'", "convert: 'jpg png heic tiff avif gif bmp pdf pptx'"],
  shot: ['lake.png', 'Screenshot.png'],
  scan: ['estimate.pdf', 'scan.pdf'],
  pages: ['letter.docx', 'letter.pages', "convert: 'pdf rtf html txt md odt epub'", "convert: 'docx pdf rtf html txt md epub'"],
  memo: ['interview.wav', 'Voice Memo.m4a', "convert: 'mp3 m4a flac ogg opus aiff wma'", "convert: 'mp3 wav flac ogg opus aiff wma'"],
};
const PATCH = Object.fromEntries(Object.entries(RENAME).map(([k, [from, to, cf, ct]]) => [k, (js) => {
  js = js.replace(`name: '${from}'`, `name: '${to}'`);
  return cf ? js.replace(cf, ct) : js;
}]));
const LABEL = Object.fromEntries(Object.entries(RENAME).map(([k, [from, to]]) => [k, [from, to]]));

const pg = (file, key, petal, patch) => ({ area: '#scene', patch, run: (p) => wheelDrag(p, `#scene .file[data-file="${file}"] .file-icon`, key, '#wheel-layer', petal, { dx: 70, dy: 46 }) });
const link = (site, petal = 'MP4 video') => ({ area: '#link-desk', site, run: (p) => linkDrag(p, site, petal) });
const SCENES = {
  'edit-pdf-on-mac': { area: '#ed-stage', run: editPdf },
  'pdf-to-word-on-mac': pg('estimate', 'Shift', 'DOCX'),
  'convert-files-on-mac': pg('letter', 'Shift', 'PDF'),
  'heic-to-jpg-on-mac': pg('lake', 'Shift', 'JPG', 'heic'),
  'mov-to-mp4-on-mac': pg('sunset', 'Shift', 'MP4', 'mov'),
  'compress-files-on-mac': pg('estimate', 'Meta', 'Compress'),
  'trim-video-on-mac': { area: '#ed-stage', run: trim },
  'video-to-mp3-on-mac': pg('sunset', 'Shift', 'MP3'),
  'download-instagram-videos-on-mac': link('instagram'),
  'download-tiktok-videos-on-mac': link('tiktok', 'MP3 sound'),
  'download-videos-from-links-on-mac': link('youtube'),
  'iphone-video-wont-play-on-windows': pg('sunset', 'Shift', 'MP4', 'iphone'),
  'convert-video-to-mp4-on-mac': pg('sunset', 'Shift', 'MP4', 'mkv'),
  'compress-video-for-email-on-mac': pg('sunset', 'Meta', 'Compress to', 'holiday'),
  'reduce-screen-recording-size-on-mac': pg('sunset', 'Meta', 'Compress', 'screen'),
  'compress-video-for-discord-on-mac': pg('sunset', 'Meta', 'Compress to', 'clip'),
  'compress-pdf-to-1mb-on-mac': pg('estimate', 'Meta', 'Compress to'),
  'pdf-to-jpg-on-mac': pg('estimate', 'Shift', 'JPG'),
  'remove-metadata-on-mac': pg('lake', 'Meta', 'Strip Metadata', 'photo'),
  'download-x-twitter-videos-on-mac': link('x'),
  'download-threads-videos-on-mac': link('threads'),
  'tangerine-alternative': pg('lake', 'Shift', 'WEBP'),
  'permute-alternative': pg('sunset', 'Shift', 'GIF'),
  'best-free-file-converter-for-mac': pg('budget', 'Shift', 'PDF'),
  'video-to-gif-on-mac': pg('sunset', 'Shift', 'GIF', 'clip'),
  'webp-to-jpg-on-mac': pg('lake', 'Shift', 'JPG', 'webp'),
  'jpg-to-pdf-on-mac': pg('lake', 'Shift', 'PDF', 'photo'),
  'password-protect-pdf-on-mac': pg('estimate', 'Meta', 'Add Password'),
  'resize-images-on-mac': pg('lake', 'Meta', 'Resize…', 'photo'),
  'speed-up-video-on-mac': pg('sunset', 'Meta', 'Speed…', 'holiday'),
  'crop-video-on-mac': pg('sunset', 'Meta', 'Crop…', 'clip'),
  'read-qr-code-from-image-on-mac': pg('lake', 'Meta', 'Read QR Code', 'shot'),
  'copy-text-from-scanned-pdf-on-mac': pg('estimate', 'Meta', 'Extract Text', 'scan'),
  'epub-to-pdf-on-mac': pg('novel', 'Shift', 'PDF'),
  'pages-to-word-on-mac': pg('letter', 'Shift', 'DOCX', 'pages'),
  'm4a-to-mp3-on-mac': pg('interview', 'Shift', 'MP3', 'memo'),
  'remove-audio-from-video-on-mac': pg('sunset', 'Meta', 'Mute', 'clip'),
};

// ---------- Pointer helpers (eased, in real time, so the page's springs see real velocities) ----------
let cur = { x: 450, y: 700 };
async function glide(page, x, y, ms = 600) {
  const from = { ...cur }, start = Date.now();
  for (;;) {
    const t = Math.min(1, (Date.now() - start) / ms), e = t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
    cur = { x: from.x + (x - from.x) * e, y: from.y + (y - from.y) * e };
    await page.mouse.move(cur.x, cur.y);
    if (t >= 1) break;
    await sleep(12);
  }
}
const center = (page, sel) => page.$eval(sel, (el) => { const r = el.getBoundingClientRect(); return { x: r.left + r.width / 2, y: r.top + r.height / 2 }; });
// The middle of a petal: the average of points along its outline, in page coordinates.
const petalCenter = (page, layer, title) => page.evaluate(({ layer, title }) => {
  const L = document.querySelector(layer);
  const items = [...L.querySelectorAll('[role="menuitem"], [role="option"]')];
  const key = (s) => s.replace(/[\s…]+/g, '').toLowerCase();   // labels can wrap ("Compress\nTo")
  const i = items.findIndex((d) => key(d.textContent) === key(title));
  const path = L.querySelectorAll('.w-petal')[i];
  if (!path) return null;
  const len = path.getTotalLength(), m = path.getScreenCTM();
  let sx = 0, sy = 0; const n = 80;
  for (let k = 0; k < n; k++) { const p = path.getPointAtLength((k / n) * len).matrixTransform(m); sx += p.x; sy += p.y; }
  return { x: sx / n, y: sy / n };
}, { layer, title });

async function wheelDrag(page, fileSel, key, layer, petal, { dx, dy }) {
  const f = await center(page, fileSel);
  await addFocus(page, fileSel);
  await addFocus(page, '#scene .keybar');
  cur = { x: f.x + 150, y: f.y + 170 };
  await page.mouse.move(cur.x, cur.y);
  await sleep(500);
  await glide(page, f.x, f.y, 650);
  await sleep(120);
  await page.mouse.down();
  await sleep(140);
  await glide(page, f.x + dx, f.y + dy, 480);
  await sleep(260);
  await page.keyboard.down(key);
  await sleep(560);
  const p = await petalCenter(page, layer, petal);
  if (!p) throw new Error(`no petal ${petal}`);
  await addFocus(page, `${layer} svg`);
  await glide(page, p.x, p.y, 620);
  await sleep(380);
  mark('poster');
  await page.mouse.up();
  await page.keyboard.up(key);
  await sleep(500);
  await addFocus(page, '#result-shelf');
  await sleep(1400);
}

async function linkDrag(page, site, petal) {
  const a = await center(page, '#lk-url');
  await addFocus(page, '#lk-address');
  await addFocus(page, '#lk-notch');
  cur = { x: a.x + 120, y: a.y + 190 };
  await page.mouse.move(cur.x, cur.y);
  await sleep(300);
  await glide(page, a.x - 30, a.y, 600);
  await sleep(120);
  await page.mouse.down();
  await sleep(140);
  await glide(page, a.x + 10, a.y + 120, 520);
  await sleep(240);
  await page.keyboard.down('Shift');
  await sleep(560);
  const p = await petalCenter(page, '#lk-wheel-layer', petal);
  if (!p) throw new Error('no petal ' + petal);
  await addFocus(page, '#lk-wheel-layer svg');
  await glide(page, p.x, p.y, 560);
  await sleep(360);
  mark('poster');
  await page.mouse.up();
  await page.keyboard.up('Shift');
  await sleep(800);
  await addFocus(page, '#lk-hud');
  await sleep(1900);
  await addFocus(page, '#lk-cards li:first-child');
  await sleep(600);
}

async function openEditor(page, which) {
  await page.click(`#ed-tab-${which}`);
  await sleep(700);
}
async function editPdf(page) {
  const sel = '#ed-stage .edw-page .pl-h1';
  const r = await page.$eval(sel, (el) => { const range = document.createRange(); const t = el.firstChild; const i = t.textContent.indexOf('Estimate'); range.setStart(t, i); range.setEnd(t, i + 'Estimate'.length); const b = range.getBoundingClientRect(); return { x: b.left + b.width / 2, y: b.top + b.height / 2 }; });
  cur = { x: r.x + 160, y: r.y + 200 };
  await page.mouse.move(cur.x, cur.y);
  await sleep(500);
  await glide(page, r.x, r.y, 650);
  await sleep(200);
  await page.mouse.dblclick(r.x, r.y);
  await sleep(450);
  await page.keyboard.type('Quote', { delay: 110 });
  await sleep(350);
  const q = await center(page, '#ed-stage .edw-page .pt');
  await glide(page, q.x + 40, q.y + 60, 500);
  mark('poster');
  await page.mouse.click(cur.x, cur.y);   // click off the line: the change is kept and marked
  await sleep(1700);
}
async function trim(page) {
  const hin = await center(page, '#ed-stage .edw-th[data-h="in"]');
  const hout = await center(page, '#ed-stage .edw-th[data-h="out"]');
  cur = { x: hin.x + 120, y: hin.y + 120 };
  await page.mouse.move(cur.x, cur.y);
  await sleep(450);
  await glide(page, hin.x, hin.y, 550);
  await page.mouse.down();
  await sleep(120);
  await glide(page, hin.x + 150, hin.y, 750);
  await page.mouse.up();
  await sleep(300);
  await glide(page, hout.x, hout.y, 600);
  await page.mouse.down();
  await sleep(120);
  await glide(page, hout.x - 120, hout.y, 700);
  mark('poster');
  await page.mouse.up();
  await sleep(1500);
}

// ---------- Capture ----------
let marks = {}, t0 = 0, focus = [];
const addFocus = async (page, sel) => { const r = await page.$eval(sel, (el) => { const b = el.getBoundingClientRect(); return { x: b.left, y: b.top, w: b.width, h: b.height }; }).catch(() => null); if (r && r.w && r.h) focus.push(r); };
const mark = (k) => { marks[k] = Date.now() / 1000; };

async function record(browser, slug, scheme) {
  const sc = SCENES[slug];
  const dir = path.join(OUT, slug + (scheme === 'dark' ? '-dark' : ''));
  fs.rmSync(dir, { recursive: true, force: true });
  fs.mkdirSync(path.join(dir, 'frames'), { recursive: true });
  const ctx = await browser.newContext({ viewport: { width: W, height: H }, deviceScaleFactor: DPR, colorScheme: scheme, reducedMotion: 'no-preference' });
  await ctx.route('**/*', (route) => {
    const u = new URL(route.request().url());
    if (u.host !== 'site.test') return route.abort();
    let p = decodeURIComponent(u.pathname); if (p.endsWith('/')) p += 'index.html';
    let f = path.join(ROOT, p); if (!fs.existsSync(f) && fs.existsSync(f + '.html')) f += '.html';
    if (!fs.existsSync(f)) return route.fulfill({ status: 404, body: '' });
    let body = fs.readFileSync(f);
    if (sc.patch && p === '/js/site.js') body = Buffer.from(PATCH[sc.patch](body.toString()));
    if (sc.patch && p === '/index.html') body = Buffer.from(body.toString().split(`>${LABEL[sc.patch][0]}<`).join(`>${LABEL[sc.patch][1]}<`));
    route.fulfill({ body, contentType: MIME[path.extname(f)] || 'application/octet-stream' });
  });
  // A drawn macOS-style arrow, since a headless screen has no cursor.
  await ctx.addInitScript(() => {
    addEventListener('DOMContentLoaded', () => {
      const st = document.createElement('style');
      st.textContent = `.topbar{visibility:hidden!important} .ed-stage .edw{height:532px!important} #fake-cursor{position:fixed;left:0;top:0;width:22px;height:30px;pointer-events:none;z-index:2147483647;transform-origin:3px 3px;will-change:transform}
        #fake-cursor svg{display:block;filter:drop-shadow(0 1.5px 2px rgba(0,0,0,.35))}`;
      document.head.appendChild(st);
      const c = document.createElement('div');
      c.id = 'fake-cursor';
      c.innerHTML = '<svg width="22" height="30" viewBox="0 0 22 30"><path d="M3 2.5v21.2l5.1-4.9 3.4 7.8 3.4-1.5-3.3-7.6h7.1z" fill="#000" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"/></svg>';
      document.body.appendChild(c);
      let x = -50, y = -50, down = false;
      const put = () => { c.style.transform = `translate(${x - 3}px, ${y - 3}px) scale(${down ? 0.9 : 1})`; };
      put();
      addEventListener('pointermove', (e) => { x = e.clientX; y = e.clientY; put(); }, { capture: true, passive: true });
      addEventListener('pointerdown', (e) => { x = e.clientX; y = e.clientY; down = true; put(); }, { capture: true, passive: true });
      addEventListener('pointerup', () => { down = false; put(); }, { capture: true, passive: true });
    });
  });
  const page = await ctx.newPage();
  await page.goto('http://site.test/', { waitUntil: 'load' });
  await page.evaluate(() => document.fonts.ready);
  if (sc.run === editPdf) await openEditor(page, 'pdf');
  if (sc.run === trim) await openEditor(page, 'trim');
  if (sc.site) { await page.click(`#lk-tab-${sc.site}`); await page.mouse.move(-20, -20); await sleep(500); }
  await page.evaluate((s) => { document.documentElement.classList.remove('smooth-scroll'); const el = document.querySelector(s); scrollTo({ top: el.getBoundingClientRect().top + scrollY - 40, behavior: 'instant' }); }, sc.area);
  await sleep(900);
  const rect = await page.$eval(sc.area, (el) => { const r = el.getBoundingClientRect(); return { x: r.left, y: r.top, w: r.width, h: r.height }; });

  const cdp = await ctx.newCDPSession(page);
  const frames = [];
  cdp.on('Page.screencastFrame', async ({ data, metadata, sessionId }) => {
    frames.push({ data, t: metadata.timestamp });
    try { await cdp.send('Page.screencastFrameAck', { sessionId }); } catch (_) {}
  });
  marks = {}; focus = [];
  await cdp.send('Page.startScreencast', { format: 'jpeg', quality: 92, maxWidth: W * DPR, maxHeight: H * DPR, everyNthFrame: 1 });
  t0 = Date.now() / 1000;
  await sleep(150);
  await sc.run(page);
  await cdp.send('Page.stopScreencast');
  await sleep(200);
  frames.forEach((f, i) => fs.writeFileSync(path.join(dir, 'frames', String(i).padStart(5, '0') + '.jpg'), Buffer.from(f.data, 'base64')));
  const tFirst = frames[0].t;
  fs.writeFileSync(path.join(dir, 'meta.json'), JSON.stringify({
    times: frames.map((f) => +(f.t - tFirst).toFixed(4)), rect, dpr: DPR,
    poster: marks.poster ? +(marks.poster - tFirst).toFixed(3) : null,
    wallStart: t0, frameStart: tFirst, focus,
  }, null, 1));
  console.log(slug, scheme, frames.length, 'frames', (frames.at(-1).t - tFirst).toFixed(2) + 's', JSON.stringify(rect));
  await ctx.close();
}

(async () => {
  const browser = await chromium.launch({ args: ['--force-device-scale-factor=2'] });
  const slugs = ONLY.length ? ONLY : Object.keys(SCENES);
  for (const s of slugs) for (const scheme of ['light', 'dark']) await record(browser, s, scheme);
  await browser.close();
})();
