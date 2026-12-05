#!/usr/bin/env node
// Draws each guide's meme (a short chat that ends with YummyOrange fixing the problem) as an image, light and dark.
//
//   python3 tools/make-guides.py         # writes tools/guide-memes.json (and stops if an image is missing)
//   NODE_PATH="$(npm root -g)" node tools/make-memes.js
//   python3 tools/make-guides.py         # now writes the pages
//
// Only chats that changed are drawn again. The sizes and a hash of each chat go to tools/guide-meme-sizes.json,
// which make-guides.py reads for the <img> width and height and to spot a stale picture.
// Needs Playwright (Chromium) and cwebp.
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { execFileSync } = require('child_process');
const { chromium } = require('playwright');

const TOOLS = __dirname;
const PUBLIC = path.join(TOOLS, '..', 'public');
const OUT = path.join(PUBLIC, 'assets', 'guides');
const MEMES = JSON.parse(fs.readFileSync(path.join(TOOLS, 'guide-memes.json'), 'utf8'));
const SIZES_FILE = path.join(TOOLS, 'guide-meme-sizes.json');
const SIZES = fs.existsSync(SIZES_FILE) ? JSON.parse(fs.readFileSync(SIZES_FILE, 'utf8')) : {};
const ICON = 'data:image/webp;base64,' + fs.readFileSync(path.join(PUBLIC, 'assets', 'icon-256.webp')).toString('base64');
const WIDTH = 600; // CSS px; drawn at 2x, so 1200 px wide: still sharp on a phone, where it's about 340 px across.

const hash = (lines) => crypto.createHash('sha1').update(JSON.stringify(lines)).digest('hex').slice(0, 12);
const esc = (s) => s.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

// The site's own colours (css/site.css): background, surfaces, text, accent.
const THEMES = {
  light: { bg: '#FBF8F5', card: '#FFFFFF', line: 'rgba(60,28,44,0.11)', them: '#F4EEEA', text: '#1D1B1E', name: '#6B6166',
           me: '#E266BA', meText: '#2A0F1F', yo: 'rgba(226,102,186,0.16)', yoLine: 'rgba(167,64,134,0.35)' },
  dark:  { bg: '#141113', card: '#1E1A1D', line: 'rgba(255,236,246,0.10)', them: '#29242A', text: '#F6F1F3', name: '#A89DA3',
           me: '#E98BCB', meText: '#2A0F1F', yo: 'rgba(226,102,186,0.24)', yoLine: 'rgba(238,166,215,0.45)' },
};

function page(lines, t) {
  const rows = lines.map(([who, said], i) => {
    if (who === 'Me') return `<div class="row me"><p class="b">${esc(said)}</p></div>`;
    const yo = who === 'YummyOrange';
    const avatar = yo ? `<img class="av" src="${ICON}" alt="">` : `<span class="av">${esc(who.trim()[0].toUpperCase())}</span>`;
    const prevSame = i > 0 && lines[i - 1][0] === who;
    return `<div class="row them${yo ? ' yo' : ''}">${prevSame ? '<span class="av gap"></span>' : avatar}` +
           `<div>${prevSame ? '' : `<p class="who">${esc(who)}</p>`}<p class="b">${esc(said)}</p></div></div>`;
  }).join('');
  return `<!doctype html><meta charset="utf-8"><style>
    * { box-sizing: border-box; margin: 0; }
    html, body { background: ${t.bg}; }
    body { width: ${WIDTH}px; padding: 16px; font: 500 24px/1.3 -apple-system, BlinkMacSystemFont, "SF Pro Text", system-ui, sans-serif; color: ${t.text}; -webkit-font-smoothing: antialiased; }
    .card { background: ${t.card}; border-radius: 24px; box-shadow: inset 0 0 0 1px ${t.line}; padding: 26px 24px 18px; display: flex; flex-direction: column; gap: 14px; }
    .row { display: flex; align-items: flex-end; gap: 10px; }
    .me { justify-content: flex-end; }
    .b { padding: 12px 18px; border-radius: 22px; max-width: 420px; letter-spacing: -0.01em; }
    .me .b { background: ${t.me}; color: ${t.meText}; border-bottom-right-radius: 8px; }
    .them .b { background: ${t.them}; border-bottom-left-radius: 8px; }
    .yo .b { background: ${t.yo}; box-shadow: inset 0 0 0 1.5px ${t.yoLine}; font-weight: 600; }
    .who { font-size: 16px; font-weight: 600; color: ${t.name}; margin: 0 0 5px 4px; }
    .av { flex: none; width: 40px; height: 40px; border-radius: 50%; display: grid; place-items: center; background: ${t.them};
          color: ${t.name}; font-size: 18px; font-weight: 700; }
    img.av { border-radius: 10px; }
    .av.gap { visibility: hidden; }
    .mark { align-self: flex-end; font-size: 14px; font-weight: 600; color: ${t.name}; margin-top: 4px; }
  </style><div class="card">${rows}<p class="mark">yummyorange.com</p></div>`;
}

(async () => {
  const todo = Object.entries(MEMES).filter(([slug, lines]) => {
    const s = SIZES[slug];
    return !s || s.hash !== hash(lines) || !fs.existsSync(path.join(OUT, `${slug}-meme.webp`)) || !fs.existsSync(path.join(OUT, `${slug}-meme-dark.webp`));
  });
  if (!todo.length) { console.log('memes: all up to date'); return; }
  const browser = await chromium.launch();
  const tab = await browser.newPage({ viewport: { width: WIDTH, height: 400 }, deviceScaleFactor: 2 });
  const tmp = fs.mkdtempSync(path.join(require('os').tmpdir(), 'memes-'));
  for (const [slug, lines] of todo) {
    let h = 0;
    for (const [mode, t] of Object.entries(THEMES)) {
      await tab.setContent(page(lines, t));
      await tab.evaluate(() => document.fonts.ready);
      h = Math.ceil(await tab.evaluate(() => document.body.getBoundingClientRect().height));
      const png = path.join(tmp, `${slug}-${mode}.png`);
      await tab.screenshot({ path: png, clip: { x: 0, y: 0, width: WIDTH, height: h } });
      const out = path.join(OUT, `${slug}-meme${mode === 'dark' ? '-dark' : ''}.webp`);
      execFileSync('cwebp', ['-quiet', '-q', '82', '-m', '6', png, '-o', out]);
    }
    SIZES[slug] = { w: WIDTH * 2, h: h * 2, hash: hash(lines) };
    console.log(`meme: ${slug} (${WIDTH * 2}×${h * 2})`);
  }
  await browser.close();
  const sorted = Object.fromEntries(Object.keys(SIZES).sort().map((k) => [k, SIZES[k]]));
  fs.writeFileSync(SIZES_FILE, JSON.stringify(sorted, null, 2) + '\n');
})();
