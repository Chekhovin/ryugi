import fs from 'node:fs';
import path from 'node:path';

const project = process.argv[2];
const id = process.argv[3] ?? 'ios-prototype';
if (!project) {
  console.error('usage: bun ios/scripts/seed-prototype.ts <project dir> [artboard id]');
  process.exit(1);
}
const dir = path.join(project, '.artideck/artifacts/artboard', id);

const sponsors = ['Vercel', 'Linear', 'Raycast', 'Supabase', 'Sentry', 'Fly.io'];
const layouts: Record<string, () => string> = {
  a: () =>
    '<div style="display:flex;justify-content:center;gap:56px;margin-top:56px">' +
    sponsors.map((n) => `<div style="font:600 26px system-ui;color:#57534e">${n}</div>`).join('') +
    '</div>',
  b: () =>
    '<div class="wall">' +
    sponsors
      .map(
        (n, i) =>
          `<div class="card"><div class="logo${i < 2 ? ' gold' : ''}"></div><div style="font:600 22px system-ui;margin-top:14px;color:#1c1917">${n}</div><div class="amount" style="font:16px system-ui;color:#78716c;margin-top:4px">${i < 2 ? '金牌 · 每月 $500' : '每月 $100'}</div></div>`,
      )
      .join('') +
    '</div>',
  c: () =>
    ['金牌', '银牌', '铜牌']
      .map(
        (t, k) =>
          `<div style="display:flex;align-items:center;gap:28px;margin:${k ? 18 : 44}px 160px 0;padding:18px 28px;border-radius:16px;background:${k ? '#fafaf9' : '#fff7ed'}"><div style="font:700 20px system-ui;color:#c2410c;width:60px">${t}</div>` +
          sponsors
            .slice(k * 2, k * 2 + 2)
            .map((n) => `<div style="font:600 ${28 - k * 4}px system-ui;color:#1c1917">${n}</div>`)
            .join('<span style="color:#d6d3d1">·</span>') +
          '</div>',
      )
      .join(''),
};

const tweaks = `<script type="application/json" data-ryugi-tweaks>${JSON.stringify({
  version: 1,
  controls: {
    accent: {
      type: 'color',
      label: '强调色',
      default: '#c2410c',
      options: [
        { value: '#c2410c', label: '陶土' },
        { value: '#0f766e', label: '青绿' },
        { value: '#1d4ed8', label: '靛蓝' },
        { value: '#1c1917', label: '墨黑' },
      ],
    },
    radius: { type: 'range', label: '卡片圆角', default: 18, min: 0, max: 32, step: 1 },
    cols: {
      type: 'enum',
      label: '每行几张',
      default: '3',
      options: [
        { value: '2', label: '2' },
        { value: '3', label: '3' },
        { value: '4', label: '4' },
      ],
    },
    amount: { type: 'boolean', label: '显示每月金额', default: true },
  },
})}</script>`;

const style = `<style>
html,body{margin:0;background:#fff}
.wall{display:grid;grid-template-columns:repeat(var(--tweak-cols,3),300px);gap:24px;justify-content:center;margin-top:44px}
.card{height:150px;border-radius:calc(var(--tweak-radius,18) * 1px);border:1px solid #e7e5e4;background:#fafaf9;padding:22px;box-sizing:border-box}
.logo{width:44px;height:44px;border-radius:12px;background:#d6d3d1}
.logo.gold{background:var(--tweak-accent,#c2410c)}
html[data-tweak-amount="false"] .amount{display:none}
</style>`;

const page = (v: string, extra = '', after = '') => `<!doctype html>
<html lang="zh"><head><meta charset="utf-8"><meta name="viewport" content="width=1280">${style}${extra}</head>
<body><div style="width:1280px;height:800px;background:#fff;font-family:system-ui">
<div style="height:72px;display:flex;align-items:center;justify-content:space-between;padding:0 48px;border-bottom:1px solid #f5f5f4"><div style="font:700 22px system-ui;color:#1c1917">Artideck<span style="color:#c2410c">.</span></div><div style="display:flex;gap:28px;font:16px system-ui;color:#57534e"><span>文档</span><span>定价</span><span>赞助</span></div></div>
<div style="text-align:center;margin-top:72px"><div style="font:700 52px system-ui;color:#1c1917;letter-spacing:-1px">这些团队在支持 Artideck</div><div style="font:20px system-ui;color:#78716c;margin-top:14px">赞助让开源版本一直免费</div></div>
${layouts[v]()}
${after}
</div></body></html>
`;

const period =
  '<div style="text-align:center;margin-top:48px"><button type="button" style="font:600 48px system-ui;padding:28px 96px;border-radius:999px;border:2px solid #d6d3d1;background:#fff;color:#1c1917" onclick="this.textContent = this.textContent === \'按月\' ? \'按年\' : \'按月\'">按月</button></div>';

const files: Record<string, string> = {
  'pages/r2/layout-a.html': page('a'),
  'pages/r2/layout-b.html': page('b', tweaks),
  'pages/r2/layout-c.html': page('c'),
  'pages/r2/cards-b.html': page('b'),
  'pages/r2/cards-c.html': page('c'),
  'pages/r2/pricing-a.html': page('a', '', period),
  'pages/r2/pricing-c.html': page('c'),
  'pages/r1/hero-a.html': page('a'),
  'pages/r1/hero-c.html': page('c'),
  'pages/verify/home-design.html': page('b'),
  'pages/verify/home-actual.html': page('b'),
};

const at = (x: number, y: number) => ({ x, y, w: 1280, h: 800 });
const board = (file: string, title: string, x: number, y: number) => ({ file, page: 'p', title, ...at(x, y) });
const canvas = {
  version: 1,
  title: 'Landing 赞助区改版',
  activePage: 'p',
  pages: [{ id: 'p', name: '赞助区' }],
  boards: {
    'home-design': board('pages/verify/home-design.html', '设计', 0, 300),
    'home-actual': board('pages/verify/home-actual.html', '实际', 1360, 300),
    'hero-a': board('pages/r1/hero-a.html', '一行 logo', 0, 1700),
    'hero-c': board('pages/r1/hero-c.html', '分级', 1360, 1700),
    'layout-a': board('pages/r2/layout-a.html', '一行 logo', 0, 3100),
    'layout-b': board('pages/r2/layout-b.html', '卡片墙', 1360, 3100),
    'layout-c': board('pages/r2/layout-c.html', '分级', 2720, 3100),
    'cards-b': board('pages/r2/cards-b.html', '卡片墙', 0, 4300),
    'cards-c': board('pages/r2/cards-c.html', '分级', 1360, 4300),
    'pricing-a': { ...board('pages/r2/pricing-a.html', '一行 logo', 0, 5500), interactive: true },
    'pricing-c': board('pages/r2/pricing-c.html', '分级', 1360, 5500),
  },
  groups: {
    'verify-home': {
      title: '赞助区实现',
      boards: ['home-design', 'home-actual'],
      verify: true,
      from: 'iOS prototype seed',
      capturedAt: '2026-12-01T00:00:00.000Z',
    },
    hero: { title: '首屏赞助位', boards: ['hero-a', 'hero-c'], choose: true, recommend: 'hero-a' },
    layout: { title: '赞助区布局', boards: ['layout-a', 'layout-b', 'layout-c'], choose: true, recommend: 'layout-b' },
    cards: { title: '赞助卡片样式', boards: ['cards-b', 'cards-c'], choose: true, recommend: 'cards-b' },
    pricing: { title: '定价展示', boards: ['pricing-a', 'pricing-c'], choose: true, recommend: 'pricing-c' },
  },
  notes: {
    verify: { kind: 'title', page: 'p', x: 0, y: 0, text: '验证' },
    'round-1': { kind: 'title', page: 'p', x: 0, y: 1400, text: '第 1 轮' },
    'round-2': { kind: 'title', page: 'p', x: 0, y: 2800, text: '第 2 轮' },
  },
};

fs.rmSync(dir, { recursive: true, force: true });
for (const [file, html] of Object.entries(files)) {
  fs.mkdirSync(path.dirname(path.join(dir, file)), { recursive: true });
  fs.writeFileSync(path.join(dir, file), html);
}
fs.writeFileSync(path.join(dir, 'canvas.json'), `${JSON.stringify(canvas, null, 2)}\n`);
console.log(dir);
