#!/usr/bin/env node
// Generates an Artideck release note from conventional commits.
//
//   node scripts/release-notes.mjs --tag v1.98.0
//   node scripts/release-notes.mjs --tag v1.98.0 --cloud ../ryugi-cloud --ai
//   node scripts/release-notes.mjs --tag detect-agent-v0.1.0 --previous v1.46.0 --scope detect-agent
//
// Without --ai it renders the note deterministically from commit subjects.
// --cloud adds the private ryugi-cloud commits between artifacts-v<previous>
// and artifacts-v<version> that touch what ships; they never get a link, and
// only their subject, body, a pN id and a suggested section reach the model.
// With --ai it asks TokenHub's Anthropic Messages API to rewrite the same
// commits as bilingual (English + localized Simplified Chinese) user-facing
// notes, validating every link, section mapping, and that every feat, fix and
// perf commit is covered in both languages; a note that fails validation goes
// back to the model once with the reason, and if that fails too it falls back
// to the deterministic note (or exits 1 with --ai-strict), and in Actions says
// so in the step summary. Markdown goes to stdout.
//
// AI configuration:
//   RELEASE_NOTES_API_URL  default https://tokenhub.tencentmaas.com/v1/messages
//   RELEASE_NOTES_API_KEY  required for --ai
//   RELEASE_NOTES_MODEL    default hy4-flash

import { execFileSync } from 'node:child_process';
import { appendFileSync } from 'node:fs';

import { CLOUD_HIDDEN_SCOPES, CLOUD_SHIPPED_PATHS, privateArea } from './release-notes-cloud.mjs';

const REPO = 'Innei/ryugi';
const URL = `https://github.com/${REPO}`;
const AREA_ORDER = [
  'Artifacts',
  'Artideck Cloud',
  'iOS app',
  'CLI',
  'Daemon',
  'Agent plugin',
  'Detect agent',
  'Docs',
  'Other',
];
const ZH_AREA_MAP = {
  Artifacts: '作品',
  'Artideck Cloud': 'Artideck Cloud',
  'iOS app': 'iOS 客户端',
  CLI: 'CLI',
  Daemon: '本地服务',
  'Agent plugin': 'Agent 插件',
  'Detect agent': 'Detect agent',
  Docs: '文档',
  Other: '其他',
};
const ZH_AREA_ORDER = AREA_ORDER.map((area) => ZH_AREA_MAP[area]);
const LABEL_ORDER = ['New', 'Fix', 'Improved'];
const AI_URL =
  process.env.RELEASE_NOTES_API_URL || 'https://tokenhub.tencentmaas.com/v1/messages';
const AI_KEY = process.env.RELEASE_NOTES_API_KEY;
const AI_MODEL = process.env.RELEASE_NOTES_MODEL || 'hy4-flash';

const SCOPE_AREA = {
  viewer: 'Artifacts',
  runtime: 'Artifacts',
  document: 'Artifacts',
  documents: 'Artifacts',
  'document-engine': 'Artifacts',
  artboard: 'Artifacts',
  whiteboard: 'Artifacts',
  slides: 'Artifacts',
  storyboard: 'Artifacts',
  verify: 'Artifacts',
  report: 'Artifacts',
  mockup: 'Artifacts',
  html: 'Artifacts',
  library: 'Artifacts',
  shared: 'Artifacts',
  comments: 'Artifacts',
  history: 'Artifacts',
  preview: 'Artifacts',
  extension: 'Artifacts',
  cloud: 'Artideck Cloud',
  publish: 'Artideck Cloud',
  share: 'Artideck Cloud',
  relay: 'Artideck Cloud',
  live: 'Artideck Cloud',
  web: 'Artideck Cloud',
  billing: 'Artideck Cloud',
  team: 'Artideck Cloud',
  spaces: 'Artideck Cloud',
  auth: 'Artideck Cloud',
  curation: 'Artideck Cloud',
  assistant: 'Artideck Cloud',
  search: 'Artideck Cloud',
  ios: 'iOS app',
  cli: 'CLI',
  daemon: 'Daemon',
  hub: 'Daemon',
  server: 'Daemon',
  'daemon-session-events': 'Daemon',
  plugin: 'Agent plugin',
  skills: 'Agent plugin',
  brainstorming: 'Agent plugin',
  'executing-specs': 'Agent plugin',
  'using-git-worktrees': 'Agent plugin',
  route: 'Agent plugin',
  verifying: 'Agent plugin',
  'verifying-ui': 'Agent plugin',
  'interface-craft': 'Agent plugin',
  spec: 'Agent plugin',
  specs: 'Agent plugin',
  hooks: 'Agent plugin',
  hook: 'Agent plugin',
  install: 'Agent plugin',
  claude: 'Agent plugin',
  codex: 'Agent plugin',
  antigravity: 'Agent plugin',
  pi: 'Agent plugin',
  hermes: 'Agent plugin',
  muse: 'Agent plugin',
  kimi: 'Agent plugin',
  cursor: 'Agent plugin',
  opencode: 'Agent plugin',
  omp: 'Agent plugin',
  dsh: 'Agent plugin',
  devin: 'Agent plugin',
  windows: 'Agent plugin',
  readme: 'Docs',
  docs: 'Docs',
  contributing: 'Docs',
  upstream: 'Docs',
  license: 'Docs',
  brand: 'Other',
  'detect-agent': 'Detect agent',
};

function publicPathArea(file) {
  if (file.startsWith('ios/')) return 'iOS app';
  if (/^(?:skills|hooks|hook|monitors|sidecars|\.[a-z-]+-plugin)\//.test(file)) return 'Agent plugin';
  if (/^(?:gemini-extension\.json|GEMINI\.md|index\.js)$/.test(file)) return 'Agent plugin';
  if (/^README(?:\.[^/]+)?\.md$/.test(file) || file.startsWith('docs/')) return 'Docs';
  if (/^(?:tests|scripts|\.github)\//.test(file)) return null;
  return 'Other';
}

// Release tooling and CI changes stay out of the deterministic note;
// dependencies and internal refactors only reach a release as maintenance.
const HIDDEN_SCOPES = new Set([
  'release',
  'ci',
  'version-bump',
  'lint',
  'deps',
  'evals',
  'skill-evals',
  'bootstrap-eval',
  'ios-qa',
]);
const TYPE_LABEL = { feat: 'New', fix: 'Fix', perf: 'Improved', style: 'Improved' };
// The prompt alone did not keep the model from writing CI commits up as features.
const AI_HIDDEN_TYPES = new Set(['ci', 'test', 'build']);
const AI_REQUIRED_TYPES = new Set(['feat', 'fix', 'perf']);
const AI_DIFF_BUDGET = 40000;

// The one historical commit whose subject git truncated. Its diff adds the
// storyboard type and makes comment watchers wake an agent on a storyboard.
const SUBJECT_OVERRIDES = {
  '42084c1f1382cb8e5b28ef8c6281d6f622a89786':
    'the storyboard type: a row in the type table for product demo videos, and comments on storyboards wake the agent',
};

const AI_SYSTEM_PROMPT = `You write the bilingual (English + Simplified Chinese) release notes for Artideck. Coding agents use Artideck to make artifacts (design documents, artboards of UI mockups, whiteboards, slides, storyboards, HTML pages, data reports, tables and verify reports) that people read, comment on and answer, and the comments go back to the agent.

Readers are people who use Artideck, not the people who build it: developers who work with Artideck through their coding agent, teammates who open a link someone shared, and iPhone users. They read the note to learn what they can now do, what works better and what stopped going wrong in the part of Artideck they use. Write product documentation from their seat, not an engineering changelog.

Artideck is several products. Put each change under the product where the reader meets it:
- Artifacts (作品): what an artifact shows and lets you do wherever it opens, on your computer or on Cloud: documents, artboards, whiteboards, slides, storyboards, HTML pages, reports, tables, verify reports, and the comments, questions and versions on them.
- Artideck Cloud (Artideck Cloud): artideck.dev in the browser. Publishing an artifact to get a share link, links that stay in sync with your computer, the dashboard of your artifacts, sign-in, plans and teams.
- iOS app (iOS 客户端): Artideck for iPhone. Reading and commenting on artifacts, answering the agent's questions, following and steering agent sessions away from the computer.
- CLI (CLI): the adeck command your agent runs, and you can run yourself: creating, opening, checking and publishing artifacts, signing in.
- Daemon (本地服务): adeck-daemon, the background service on your computer. It serves your artifacts at the local address the browser opens, keeps live links up to date, and runs the agent sessions you start from your phone.
- Agent plugin (Agent 插件): what your coding agent does with Artideck. Its skills (brainstorming, specs, verifying), comments reaching the agent, and setup for each supported agent (Claude Code, Codex, Cursor and others).
- Detect agent (Detect agent), Docs (文档), Other (其他): as their names say.

Each commit is either public (it has a sha, stat and diff) or private (marked "private": true, with an id such as "p3" and only its subject and body). Private commits come from a closed repository: describe them from their subject and body only, never invent a link or an identifier for them. A commit may carry an "area": the product its changed files belong to. Follow it unless the subject and body clearly show the reader meets the change somewhere else.

Output structure (bilingual):
- Output the English version first, then a single horizontal rule line \`---\`, then the localized Simplified Chinese version.
- Both halves must cover the exact same changes, use the same sections in the same order, and carry the same public commit links and private [pN] markers on every bullet.

How to write:
- Open with one or two sentences on what the release means for its readers when it has a feature or more than one change they will notice. Skip it for a single fix, a version bump or a maintenance release.
- English section headings in this order, omitting empty ones: ## Artifacts, ## Artideck Cloud, ## iOS app, ## CLI, ## Daemon, ## Agent plugin, ## Detect agent, ## Docs, ## Other.
- Chinese section headings in the exact matching order: ## 作品, ## Artideck Cloud, ## iOS 客户端, ## CLI, ## 本地服务, ## Agent 插件, ## Detect agent, ## 文档, ## 其他.
- Each bullet is "**Title** — one sentence, two at most." The title names what the reader gets, in under six words (or concise Chinese, under ~12 characters). The sentence says what they can now do or what now behaves differently, in the words they see on screen: buttons, menus, pages and artifact types.
- Tell a fix by the symptom the reader saw, not its cause: "Documents with a horizontal rule open again on iPhone."
- Tell speed and resource work by the effect the reader feels ("Large artboards pan without stutter"), never by the technique.
- Never name internals: modules, services, protocols, sockets, polling, retries, queues, watchers, ops, caches, rendering engines, programming languages, internal code names, file paths, flags, option names, identifiers, measurements or limits. Mention a command only when the reader types it.
- A change the reader cannot notice (plumbing, groundwork for a later feature, test tooling, a model or state moved elsewhere) gets no bullet of its own. Fold such changes into one closing bullet of their section: "**Reliability** — " ("**稳定性** — ") and what is steadier, in the reader's words; or, when nothing about them is noticeable, "**Under the hood** — Groundwork for upcoming changes." ("**底层优化** — 为后续功能打基础。").
- Keep a section to six bullets or fewer. Give bullets to the changes a reader would most want to hear about; fold the remaining small fixes and visual touches into one closing bullet, "**Polish** — " ("**细节打磨** — ") followed by one sentence naming at most three of them, citing all of them.
- Merge commits that describe one change into one bullet. Each change appears once per language; do not repeat it in two sections.
- Skip README, package metadata, specs and design plans, tests, CI, refactors and routine dependency bumps. When every commit is documentation, write a single ## Docs / ## 文档 bullet instead of a maintenance line.
- End every bullet in BOTH the English and Chinese halves with what it covers: first the links of its public commits, ([abc1234](https://github.com/Innei/ryugi/commit/FULL_SHA)), separated by ", " for several; then the ids of its private commits in square brackets, [p2] or [p2, p5]. Every bullet ends with at least one link or id. The ids are removed before publishing.
- Every feat, fix and perf commit must be cited by some bullet in BOTH the English half and the Chinese half, including the ones folded into a closing bullet. Check each one before you answer.
- If there are no commits, or nothing user-facing remains, output:
  Version bump only.

  ---

  仅版本号更新。
  (or:
  Maintenance release: dependency and tooling updates.

  ---

  维护版本：依赖与工具链更新。)
- For the Chinese version, write natural, idiomatic Simplified Chinese — NOT a word-for-word translation. Restructure sentences to read like a native Chinese developer product team wrote them: plain, direct, concise, with zero translationese (避免翻译腔，不要直译英语长定语或被动语态). Use Artideck's established Chinese format names: 画板 (artboard), 文档 (document), 白板 (whiteboard), HTML, 幻灯片 (slides), 报告 (report), 分镜 (storyboard), 表格 (table), 验证 (verify). Keep well-known English product and tool names (Artideck, Artideck Cloud, Agent, CLI, iPhone, Claude Code, Codex, Cursor, GitHub) in English with normal CJK-Latin spacing.
- No Full Changelog line; it is appended later. Output only Markdown, no code fence, no emojis, no marketing adjectives.

Shape, not content:
Large shared artboards open as a guided tour, and the iPhone app answers the agent's questions.

## Artifacts

- **Guided tour of large boards** — People you share a large artboard with walk through it section by section with the arrow keys. [p3]

## iOS app

- **Answer questions on iPhone** — A question the agent asks in a document is answered from a menu on the question itself. ([8ace8fe](https://github.com/Innei/ryugi/commit/8ace8fe69234632a2e1e3619fefe82f707261819)) [p4]
- **Reliability** — Documents with a horizontal rule open again. [p5, p6]

---

分享出去的大型画板现已支持分步导览，iPhone 端也能直接回复 Agent 的提问了。

## 作品

- **大型画板分步导览** — 打开别人分享的大型画板时，可以用方向键按区域逐块浏览。[p3]

## iOS 客户端

- **在 iPhone 上直接回复提问** — Agent 在文档里提出的问题，点问题上的菜单就能直接作答。([8ace8fe](https://github.com/Innei/ryugi/commit/8ace8fe69234632a2e1e3619fefe82f707261819)) [p4]
- **稳定性** — 修复了带有分割线的文档无法打开的问题。[p5, p6]`;

const root = execFileSync('git', ['rev-parse', '--show-toplevel'], { encoding: 'utf8' }).trim();
const gitIn = (dir, ...args) =>
  execFileSync('git', ['-C', dir, ...args], { encoding: 'utf8', maxBuffer: 32 * 1024 * 1024 });
const git = (...args) => gitIn(root, ...args);

function parseArgs(argv) {
  const out = {};
  for (let i = 0; i < argv.length; i++) {
    const key = argv[i];
    if (!key.startsWith('--')) throw new Error(`unexpected argument: ${key}`);
    const name = key.slice(2);
    if (name === 'help') return { help: true };
    if (name === 'ai' || name === 'ai-strict') {
      out[name] = true;
      continue;
    }
    out[name] = argv[++i];
  }
  return out;
}

function fail(message) {
  console.error(`release-notes: ${message}`);
  process.exit(1);
}

function semver(tag) {
  const m = /^v(\d+)\.(\d+)\.(\d+)$/.exec(tag);
  return m ? m.slice(1).map(Number) : null;
}

function compareSemver(a, b) {
  for (let i = 0; i < 3; i++) if (a[i] !== b[i]) return a[i] - b[i];
  return 0;
}

function versionTags() {
  return git('tag', '--list', 'v*')
    .split('\n')
    .filter(Boolean)
    .map((t) => [t, semver(t)])
    .filter(([, v]) => v)
    .sort((a, b) => compareSemver(a[1], b[1]))
    .map(([t]) => t);
}

function previousTag(tag, explicit, tags) {
  if (explicit) return explicit;
  const target = semver(tag);
  if (!target) return null;
  const earlier = tags.filter((t) => compareSemver(semver(t), target) < 0);
  return earlier.at(-1) ?? null;
}

function isReleaseCommit(subject) {
  return /^chore(?:\((?:release|artifacts)\))?: (?:release|v?\d)/.test(subject);
}

function parseSubject(raw) {
  const stripped = raw.replace(/^[^\p{L}\p{N}(]+/u, '');
  const colon = stripped.indexOf(':');
  if (colon === -1) return null;
  const m = /^(feat|fix|perf|style|refactor|docs|chore|test|build|ci)(?:\(([^)]*)\))?!?$/.exec(
    stripped.slice(0, colon),
  );
  if (!m) return null;
  return { type: m[1], scope: m[2] || '', subject: stripped.slice(colon + 1).trim() };
}

function areaFor(parsed, files = []) {
  if (parsed.type === 'docs') return 'Docs';
  if (HIDDEN_SCOPES.has(parsed.scope)) return null;
  if (parsed.scope !== 'artifacts' && SCOPE_AREA[parsed.scope]) return SCOPE_AREA[parsed.scope];
  const counts = new Map();
  for (const f of files) {
    const area = publicPathArea(f);
    if (area) counts.set(area, (counts.get(area) ?? 0) + 1);
  }
  return [...counts].sort((a, b) => b[1] - a[1])[0]?.[0] ?? SCOPE_AREA[parsed.scope] ?? 'Other';
}

function changedFiles(dir, sha) {
  return gitIn(dir, 'show', '--name-only', '--format=', sha).split('\n').filter(Boolean);
}

function tidySubject(subject) {
  let s = subject.trim().replaceAll(/\s+/g, ' ');
  s = s.replace(/\s*\(#(\d+)\)$/, ` ([#$1](${URL}/pull/$1))`);
  s = s.replace(/,?\s+and\s+release\s+v?\d+\.\d+\.\d+$/i, '');
  s = s.replace(/,?\s+release\s+v?\d+\.\d+\.\d+$/i, '');
  s = s.replace(/\s+\(v?\d+\.\d+\.\d+\)$/, '');
  return /^[a-z]/.test(s) ? s[0].toUpperCase() + s.slice(1) : s;
}

function readCommits(from, to, dir = root, paths = []) {
  const range = from ? `${from}..${to}` : to;
  const pathArgs = paths.length ? ['--', ...paths] : [];
  return gitIn(
    dir,
    'log',
    '--no-merges',
    '--reverse',
    '--format=%H%x1f%s%x1f%b%x1e',
    range,
    ...pathArgs,
  )
    .split('\x1E')
    .map((record) => record.trim())
    .filter(Boolean)
    .map((record) => {
      const [sha, subject, body = ''] = record.split('\x1F');
      return { sha, subject, body: body.trim() };
    });
}

function resolveRange({ tag, previous, tags }) {
  let from = previous;
  let rows = readCommits(from, tag);
  // A tag can point at a commit older than the previous version tag; step back
  // until the range has a commit, or the release would look empty.
  while (!rows.length && from) {
    const earlier = tags.filter((t) => compareSemver(semver(t), semver(from)) < 0);
    from = earlier.at(-1) ?? null;
    rows = readCommits(from, tag);
  }
  return { from, rows };
}

function cloudCommits(dir, from, tag) {
  if (!from) fail('--cloud needs a previous version tag');
  const [start, end] = [from, tag].map((t) => `artifacts-${t}`);
  for (const t of [start, end]) {
    try {
      gitIn(dir, 'rev-parse', '-q', '--verify', `refs/tags/${t}`);
    } catch {
      fail(`ryugi-cloud has no tag ${t}`);
    }
  }
  return readCommits(start, end, dir, CLOUD_SHIPPED_PATHS)
    .filter((row) => !isReleaseCommit(row.subject))
    .filter((row) => {
      const scope = parseSubject(row.subject)?.scope;
      return !CLOUD_HIDDEN_SCOPES.has(scope) && !HIDDEN_SCOPES.has(scope);
    })
    .map((row) => ({ ...row, private: true, files: changedFiles(dir, row.sha) }))
    .filter((row) => privateArea(parseSubject(row.subject) ?? { scope: '' }, row.files, SCOPE_AREA));
}

function publicCommits(rows, scope) {
  const filtered = rows
    .filter((c) => !isReleaseCommit(c.subject))
    .map((c) => ({ ...c, files: c.files ?? changedFiles(root, c.sha) }));
  return scope ? filtered.filter((c) => parseSubject(c.subject)?.scope === scope) : filtered;
}

function footer(from, tag) {
  return from
    ? `**Full Changelog**: ${URL}/compare/${from}...${tag}`
    : `**Full Changelog**: ${URL}/commits/${tag}`;
}

function renderDeterministic({ tag, from, rows, scope, privateRows = [] }) {
  const sections = new Map();
  const seen = new Set();

  for (const row of [...publicCommits(rows, scope), ...privateRows]) {
    const parsed = parseSubject(row.subject);
    if (!parsed) continue;
    if (row.private && parsed.type === 'docs') continue;
    if (!TYPE_LABEL[parsed.type] && parsed.type !== 'docs') continue;
    const area = row.private
      ? privateArea(parsed, row.files, SCOPE_AREA)
      : areaFor(parsed, row.files);
    if (!area) continue;
    const subject = SUBJECT_OVERRIDES[row.sha] ?? parsed.subject;
    const key = `${area}\x00${subject.replace(/\s*\(#\d+\)$/, '')}`;
    if (seen.has(key)) continue;
    seen.add(key);
    const label = parsed.type === 'docs' ? null : TYPE_LABEL[parsed.type];
    const text = tidySubject(subject);
    const link = row.private ? '' : ` ([${row.sha.slice(0, 7)}](${URL}/commit/${row.sha}))`;
    const line = `- ${label ? `**${label}** — ` : ''}${text}${link}`;
    const rank = label ? LABEL_ORDER.indexOf(label) : LABEL_ORDER.length;
    if (!sections.has(area)) sections.set(area, []);
    sections.get(area).push({ rank, line });
  }

  const lines = [];
  if (!sections.size) {
    lines.push(
      publicCommits(rows, scope).length || privateRows.length
        ? 'Maintenance release: internal changes only.'
        : 'Version bump only; no user-facing changes.',
    );
  } else {
    for (const area of AREA_ORDER) {
      if (!sections.has(area)) continue;
      if (lines.length) lines.push('');
      const bullets = sections
        .get(area)
        .sort((a, b) => a.rank - b.rank)
        .map((entry) => entry.line);
      lines.push(`## ${area}`, '', ...bullets);
    }
  }
  lines.push('', footer(from, tag));
  return `${lines.join('\n')}\n`;
}

function forAi(row) {
  const parsed = parseSubject(row.subject);
  if (row.private && parsed?.type === 'docs') return false;
  return !AI_HIDDEN_TYPES.has(parsed?.type) && !HIDDEN_SCOPES.has(parsed?.scope);
}

function aiCommitPayload(row) {
  const parsed = parseSubject(row.subject);
  if (row.private) {
    const area = privateArea(parsed ?? { scope: '' }, row.files, SCOPE_AREA);
    return { private: true, id: row.id, area, subject: row.subject, body: row.body };
  }
  let diff = git('show', '--format=', '--unified=2', '--no-color', row.sha);
  if (diff.length > 8000) diff = `${diff.slice(0, 8000)}\n[…diff truncated…]`;
  const area = parsed && areaFor(parsed, row.files);
  return {
    sha: row.sha,
    ...(area ? { area } : {}),
    subject: row.subject,
    body: row.body,
    stat: git('show', '--stat', '--format=', row.sha).trim(),
    diff,
  };
}

function fitDiffs(entries, budget) {
  const order = entries
    .map((_, index) => index)
    .sort((a, b) => entries[a].diff.length - entries[b].diff.length);
  let left = budget;
  order.forEach((index, rank) => {
    const share = Math.floor(left / (order.length - rank));
    const entry = entries[index];
    if (entry.diff.length > share) entry.diff = entry.diff.slice(0, share);
    left -= entry.diff.length;
  });
}

function aiRequest(tag, from, commits) {
  const payload = commits.map(aiCommitPayload);
  fitDiffs(
    payload.filter((entry) => !entry.private),
    AI_DIFF_BUDGET,
  );
  return JSON.stringify({ tag, previous: from, commits: payload });
}

async function callAi(messages) {
  if (!AI_KEY) throw new Error('no API key (set RELEASE_NOTES_API_KEY)');
  const body = {
    model: AI_MODEL,
    system: AI_SYSTEM_PROMPT,
    messages,
    max_tokens: 8000,
    temperature: 0.2,
    // hy4-flash reasons at high effort by default, and that reasoning counts
    // against the completion budget meant for the note.
    thinking: { type: 'disabled' },
  };
  const response = await fetch(AI_URL, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'x-api-key': AI_KEY,
      'anthropic-version': '2023-06-01',
    },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(240_000),
  });
  if (!response.ok) throw new Error(`${response.status} ${(await response.text()).slice(0, 300)}`);
  const data = await response.json();
  if (data.stop_reason === 'max_tokens')
    throw new Error('completion stopped at the token limit');
  const content = data.content
    ?.filter((block) => block.type === 'text')
    .map((block) => block.text)
    .join('\n');
  if (!content) throw new Error('empty completion');
  return content;
}

function normalizeLanguagePart(raw, { lang, allowedHeadings, oneLinerPattern, allowed, markers, rows, privateRows }) {
  let out = raw.trim();
  if (!out) throw new Error(`${lang} version is empty`);
  if (lang === 'zh' && !/\p{Script=Han}/u.test(out))
    throw new Error('Chinese version has no Chinese text');
  if (lang === 'en' && /\p{Script=Han}/u.test(out))
    throw new Error('English version contains Chinese text');
  const cited = new Set();
  for (const bullet of out.split('\n').filter((line) => line.startsWith('- '))) {
    if (
      !/\]\(https:\/\/github\.com\/Innei\/ryugi\/(?:commit|pull)\//.test(bullet) &&
      !/\[p\d+(?:\s*,\s*p\d+)*\]/.test(bullet)
    ) {
      throw new Error(`bullet without a link or private marker: ${bullet.slice(0, 80)}`);
    }
  }
  out = out.replaceAll(
    /\[([^\]]*)\]\((https:\/\/github\.com\/Innei\/ryugi\/commit\/([0-9a-f]{7,40}))\)/g,
    (whole, label, _url, sha) => {
      const full = allowed.get(sha);
      if (!full) throw new Error(`unknown commit link ${sha}`);
      cited.add(full);
      return `[${full.slice(0, 7)}](${URL}/commit/${full})`;
    },
  );
  out = out.replaceAll(/[ \t]*\[(p\d+(?:\s*,\s*p\d+)*)\]/g, (_whole, list) => {
    for (const id of list.split(/\s*,\s*/)) {
      if (!markers.has(id)) throw new Error(`unknown private marker ${id}`);
      cited.add(id);
    }
    return '';
  });
  const headings = [...out.matchAll(/^## (.+)$/gm)].map((m) => m[1].trim());
  for (const heading of headings) {
    if (!allowedHeadings.includes(heading)) throw new Error(`unknown section ${heading}`);
  }
  const bullets = out.split('\n').filter((line) => line.startsWith('- '));
  const oneLiner = oneLinerPattern.test(out);
  if (!bullets.length && !oneLiner) throw new Error(`${lang} version has no bullets`);
  if (bullets.length && !headings.length) throw new Error(`${lang} bullets without a section`);
  const missing = [...rows.map((row) => [row.sha, row]), ...privateRows.map((row) => [row.id, row])]
    .filter(
      ([key, row]) => AI_REQUIRED_TYPES.has(parseSubject(row.subject)?.type) && !cited.has(key),
    )
    .map(([key, row]) => `${row.subject} (${row.private ? key : key.slice(0, 7)})`);
  if (missing.length) throw new Error(`${lang} note leaves out ${missing.join('; ')}`);
  return { out, headings, oneLiner };
}

function normalizeAi(text, rows, privateRows) {
  const allowed = new Map(rows.map((row) => [row.sha, row.sha]));
  for (const row of rows) allowed.set(row.sha.slice(0, 7), row.sha);
  const markers = new Set(privateRows.map((row) => row.id));
  let out = text.trim();
  if (out.startsWith('```')) out = out.replace(/^```[a-z]*\n/, '').replace(/\n```$/, '');
  if (!out) throw new Error('empty output');
  if (/^# /m.test(out)) throw new Error('h1 heading in output');
  if (out.includes('```')) throw new Error('code fence in output');
  if (/full changelog/i.test(out)) throw new Error('model wrote its own Full Changelog');
  if (/ryugi-cloud|ryugi-dev/i.test(out)) throw new Error('output names the private repository');
  for (const row of privateRows) {
    if (out.includes(row.sha.slice(0, 7)))
      throw new Error(`output carries private commit ${row.sha.slice(0, 7)}`);
  }
  const parts = out.split(/\n[ \t]*---[ \t]*\n/);
  if (parts.length < 2)
    throw new Error('missing bilingual separator --- between English and Chinese versions');
  if (parts.length > 2)
    throw new Error('expected a single --- separator between English and Chinese versions');

  const en = normalizeLanguagePart(parts[0], {
    lang: 'en',
    allowedHeadings: AREA_ORDER,
    oneLinerPattern: /^(?:Version bump only\.|Maintenance release:)/,
    allowed,
    markers,
    rows,
    privateRows,
  });
  const zh = normalizeLanguagePart(parts[1], {
    lang: 'zh',
    allowedHeadings: ZH_AREA_ORDER,
    oneLinerPattern: /^(?:仅版本号更新|仅更新版本号|维护版本[：:])/,
    allowed,
    markers,
    rows,
    privateRows,
  });

  if (en.oneLiner !== zh.oneLiner)
    throw new Error('English and Chinese versions do not match in structure');
  const expectedZhHeadings = en.headings.map((h) => ZH_AREA_MAP[h]);
  if (
    zh.headings.length !== expectedZhHeadings.length ||
    zh.headings.some((h, i) => h !== expectedZhHeadings[i])
  ) {
    throw new Error(
      `Chinese sections (${zh.headings.join(', ')}) do not match English sections (${expectedZhHeadings.join(', ')})`,
    );
  }
  return `${en.out}\n\n---\n\n${zh.out}`;
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  if (args.help) {
    console.log(
      'usage: release-notes.mjs --tag <tag> [--previous <tag>] [--scope <scope>] [--cloud <dir>] [--ai | --ai-strict]',
    );
    process.exit(0);
  }
  if (!args.tag) fail('--tag is required');

  const tags = versionTags();
  const previous = previousTag(args.tag, args.previous, tags);
  const { from, rows } = resolveRange({ tag: args.tag, previous, tags });
  const privateRows = args.cloud && !args.scope ? cloudCommits(args.cloud, from, args.tag) : [];
  const deterministic = renderDeterministic({
    tag: args.tag,
    from,
    rows,
    scope: args.scope,
    privateRows,
  });

  if (!args.ai && !args['ai-strict']) {
    process.stdout.write(deterministic);
    return;
  }

  try {
    const commits = publicCommits(rows, args.scope).filter(forAi);
    const privateForAi = privateRows
      .filter(forAi)
      .map((row, index) => ({ ...row, id: `p${index + 1}` }));
    const messages = [
      { role: 'user', content: aiRequest(args.tag, from, [...commits, ...privateForAi]) },
    ];
    const first = await callAi(messages);
    let content;
    try {
      content = normalizeAi(first, commits, privateForAi);
    } catch (error) {
      console.error(`release-notes: asking again: ${error.message}`);
      messages.push(
        { role: 'assistant', content: first },
        {
          role: 'user',
          content: `The note failed a check: ${error.message}. Fix that and output the whole note again.`,
        },
      );
      content = normalizeAi(await callAi(messages), commits, privateForAi);
    }
    process.stdout.write(`${content}\n\n${footer(from, args.tag)}\n`);
  } catch (error) {
    const warning = process.env.GITHUB_ACTIONS === 'true' ? '::warning::' : '';
    console.error(`${warning}release-notes: ai failed: ${error.message}`);
    if (process.env.GITHUB_STEP_SUMMARY) {
      appendFileSync(
        process.env.GITHUB_STEP_SUMMARY,
        `### AI release notes failed\n\n${error.message}\n\nThe release uses the template note.\n`,
      );
    }
    if (args['ai-strict']) process.exit(1);
    process.stdout.write(deterministic);
  }
}

await main();
