import assert from 'node:assert/strict';
import { execFile, execFileSync } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { after, before, test } from 'node:test';
import { fileURLToPath } from 'node:url';

const SCRIPT = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  '../../scripts/release-notes.mjs',
);
const root = fs.mkdtempSync(path.join(os.tmpdir(), 'release-notes-'));
const pub = path.join(root, 'ryugi');
const cloud = path.join(root, 'ryugi-cloud');
const shas = {};

const git = (dir, ...args) =>
  execFileSync('git', ['-C', dir, ...args], { encoding: 'utf8' }).trim();

function init(dir) {
  fs.mkdirSync(dir, { recursive: true });
  git(dir, 'init', '-q', '-b', 'main');
  git(dir, 'config', 'user.email', 'test@example.com');
  git(dir, 'config', 'user.name', 'test');
  git(dir, 'config', 'commit.gpgsign', 'false');
  git(dir, 'config', 'tag.gpgsign', 'false');
}

function commit(dir, subject, files) {
  for (const [file, content] of Object.entries(files)) {
    fs.mkdirSync(path.dirname(path.join(dir, file)), { recursive: true });
    fs.writeFileSync(path.join(dir, file), content);
  }
  git(dir, 'add', '-A');
  git(dir, 'commit', '-q', '-m', subject);
  return git(dir, 'rev-parse', 'HEAD');
}

function run(args, env = {}) {
  return new Promise((resolve) => {
    execFile(
      'node',
      ['scripts/release-notes.mjs', ...args],
      { cwd: pub, env: { ...process.env, GITHUB_ACTIONS: '', ...env } },
      (error, stdout, stderr) => resolve({ code: error ? error.code : 0, stdout, stderr }),
    );
  });
}

function stub(reply) {
  const requests = [];
  const headers = [];
  const server = http.createServer((req, res) => {
    let body = '';
    req.on('data', (chunk) => (body += chunk));
    req.on('end', () => {
      requests.push(JSON.parse(body));
      headers.push(req.headers);
      res.setHeader('Content-Type', 'application/json');
      const out = reply(requests.at(-1));
      const { content, stop_reason = 'end_turn' } =
        typeof out === 'string' ? { content: out } : out;
      res.end(JSON.stringify({ content: [{ type: 'text', text: content }], stop_reason }));
    });
  });
  return new Promise((resolve) =>
    server.listen(0, '127.0.0.1', () =>
      resolve({
        url: 'http://127.0.0.1:' + server.address().port + '/v1/messages',
        requests,
        headers,
        close: () => server.close(),
      }),
    ),
  );
}

before(() => {
  init(pub);
  fs.mkdirSync(path.join(pub, 'scripts'));
  for (const name of ['release-notes.mjs', 'release-notes-cloud.mjs']) {
    fs.copyFileSync(path.join(path.dirname(SCRIPT), name), path.join(pub, 'scripts', name));
  }
  commit(pub, 'chore: init', { 'README.md': 'ryugi\n' });
  git(pub, 'tag', 'v1.0.0');
  shas.skills = commit(pub, 'feat(skills): brainstorming asks one question at a time', {
    'skills/brainstorming/SKILL.md': 'one question\n',
  });
  shas.ci = commit(pub, 'ci(release): reuse the binaries of an earlier release', {
    '.github/workflows/release.yml': 'name: Release\n',
  });
  shas.ios = commit(pub, 'feat(ios): answer ask tags from a native menu', {
    'ios/Artideck/AskMenu.swift': 'struct AskMenu {}\n',
  });
  shas.launcher = commit(pub, 'fix(artifacts): the launcher finds the CLI after an update', {
    'skills/artifacts/app/ryugi.cjs': 'module.exports = 1;\n',
  });
  commit(pub, 'chore: release 1.1.0', { 'package.json': '{"version":"1.1.0"}\n' });
  git(pub, 'tag', 'v1.1.0');
  for (let i = 0; i < 6; i++) {
    commit(pub, 'refactor(hub): reshape module ' + i, {
      ['src/module-' + i + '.txt']: ('line ' + i + ' of a large refactor\n').repeat(600),
    });
  }
  shas.late = commit(pub, 'fix(viewer): the late fix keeps its diff', {
    'src/late.txt': 'late fix marker\n',
  });
  commit(pub, 'chore: release 1.2.0', { 'package.json': '{"version":"1.2.0"}\n' });
  git(pub, 'tag', 'v1.2.0');

  init(cloud);
  shas.cloudInit = commit(cloud, 'chore: init', { 'README.md': 'cloud\n' });
  git(cloud, 'tag', 'artifacts-v1.0.0');
  shas.hub = commit(cloud, 'feat(hub): the hub restarts itself after an update', {
    'packages/artifacts/src/core/server/restart.ts': 'export const restart = 1;\n',
  });
  shas.verify = commit(cloud, 'fix(verify): evidence tables wrap long cells', {
    'packages/artifacts/src/verify/table.tsx': 'export const wrap = 1;\n',
  });
  shas.link = commit(cloud, 'feat(cloud): a published link opens on the latest version', {
    'packages/artifacts/src/core/cli/commands/publish/open.ts': 'export const open = 1;\n',
  });
  shas.daemon = commit(cloud, 'feat(daemon): the daemon resumes a session after sleep', {
    'daemon/src/main.rs': 'fn main() {}\n',
  });
  shas.cloudTest = commit(cloud, 'test(artifacts): the restart test waits longer', {
    'packages/artifacts/test/restart.test.ts': 'export const wait = 1;\n',
  });
  shas.web = commit(cloud, 'feat(web): the dashboard shows team spaces', {
    'web/src/spaces.tsx': 'export const spaces = 1;\n',
  });
  shas.cli = commit(cloud, 'feat(artifacts): adeck open prints the local address', {
    'packages/artifacts/src/core/cli/commands/open.ts': 'export const open = 1;\n',
  });
  shas.admin = commit(cloud, 'feat(admin): the overview shows weekly signups', {
    'admin/src/overview.tsx': 'export const overview = 1;\n',
  });
  shas.analytics = commit(cloud, 'feat(artifacts): count publishes per surface', {
    'src/analytics/publish.ts': 'export const count = 1;\n',
  });
  commit(cloud, 'chore(artifacts): release 1.1.0', {
    'packages/artifacts/package.json': '{"version":"1.1.0"}\n',
  });
  git(cloud, 'tag', 'artifacts-v1.1.0');
});

after(() => fs.rmSync(root, { recursive: true, force: true }));

test('changes are grouped by the product a user meets them in', async () => {
  const { code, stdout } = await run(['--tag', 'v1.1.0', '--cloud', cloud]);
  assert.equal(code, 0);
  const sections = [...stdout.matchAll(/^## (.+)$/gm)].map((m) => m[1]);
  assert.deepEqual(sections, [
    'Artifacts',
    'Artideck Cloud',
    'iOS app',
    'CLI',
    'Daemon',
    'Agent plugin',
  ]);
  const section = (name) => stdout.split('## ' + name + '\n')[1].split('\n## ')[0];
  assert.match(section('Artifacts'), /Evidence tables wrap long cells/);
  assert.match(section('Artideck Cloud'), /A published link opens on the latest version/);
  assert.match(section('Artideck Cloud'), /The dashboard shows team spaces/);
  assert.match(section('iOS app'), /Answer ask tags from a native menu/);
  assert.match(section('CLI'), /Adeck open prints the local address/);
  assert.match(section('Daemon'), /The hub restarts itself after an update/);
  assert.match(section('Daemon'), /The daemon resumes a session after sleep/);
  assert.match(section('Agent plugin'), /Brainstorming asks one question at a time/);
  assert.match(section('Agent plugin'), /The launcher finds the CLI after an update/);
});

test('private changes from ryugi-cloud land without a link', async () => {
  const { code, stdout } = await run(['--tag', 'v1.1.0', '--cloud', cloud]);
  assert.equal(code, 0);
  assert.match(stdout, /^- \*\*New\*\* — The hub restarts itself after an update$/m);
  assert.match(stdout, /^- \*\*Fix\*\* — Evidence tables wrap long cells$/m);
  assert.match(stdout, /^- \*\*New\*\* — A published link opens on the latest version$/m);
  assert.match(stdout, /^- \*\*New\*\* — The daemon resumes a session after sleep$/m);
  assert.ok(stdout.includes('/commit/' + shas.skills + ')'));
});

test('internal cloud tools, and cloud release commits, stay out', async () => {
  const { stdout } = await run(['--tag', 'v1.1.0', '--cloud', cloud]);
  assert.doesNotMatch(stdout, /weekly signups/);
  assert.doesNotMatch(stdout, /publishes per surface/);
  assert.doesNotMatch(stdout, /release 1\.1\.0/i);
  for (const sha of [shas.hub, shas.verify, shas.link, shas.daemon]) {
    assert.ok(!stdout.includes(sha.slice(0, 7)), 'private sha ' + sha + ' leaked');
  }
  assert.doesNotMatch(stdout, /ryugi-cloud|ryugi-dev/);
});

test('a missing ryugi-cloud tag stops the note instead of leaving the changes out', async () => {
  git(cloud, 'tag', '-d', 'artifacts-v1.0.0');
  try {
    const { code, stderr } = await run(['--tag', 'v1.1.0', '--cloud', cloud]);
    assert.notEqual(code, 0);
    assert.match(stderr, /artifacts-v1\.0\.0/);
  } finally {
    git(cloud, 'tag', 'artifacts-v1.0.0', shas.cloudInit);
  }
});

test('the AI sees private commits by subject and body only, never their diff', async () => {
  const server = await stub(
    () =>
      '## Skills\n\n- **One question** — Asked one at a time. ([x](https://github.com/Innei/ryugi/commit/' +
      shas.skills +
      '))',
  );
  try {
    await run(['--tag', 'v1.1.0', '--cloud', cloud, '--ai-strict'], {
      RELEASE_NOTES_API_URL: server.url,
      RELEASE_NOTES_API_KEY: 'test-key',
    });
    const [request] = server.requests;
    assert.equal(request.model, 'hy4-flash');
    assert.equal(server.headers[0]['anthropic-version'], '2023-06-01');
    assert.equal(server.headers[0]['x-api-key'], 'test-key');
    assert.deepEqual(request.thinking, { type: 'disabled' });
    const commits = JSON.parse(request.messages[0].content).commits;
    const hub = commits.find((c) => c.subject.includes('hub restarts'));
    assert.equal(hub.private, true);
    assert.equal(hub.sha, undefined);
    assert.equal(hub.diff, undefined);
    assert.equal(hub.stat, undefined);
    const skills = commits.find((c) => c.sha === shas.skills);
    assert.ok(skills.diff.includes('one question'));
    assert.equal(commits.find((c) => c.subject.includes('team spaces')).area, 'Artideck Cloud');
    assert.ok(!commits.some((c) => c.subject.includes('weekly signups')));
    assert.ok(!commits.some((c) => c.subject.includes('publishes per surface')));
  } finally {
    server.close();
  }
});

const fullNote = () =>
  [
    '## Artifacts',
    '',
    '- **Tables wrap** — Long cells in evidence tables wrap. [p2]',
    '',
    '## Artideck Cloud',
    '',
    '- **Links open the latest** — A published link opens on the latest version. [p3]',
    '- **Team spaces** — The dashboard shows team spaces. [p5]',
    '',
    '## iOS app',
    '',
    '- **Answer from a menu** — Questions in a document are answered from a menu. ' +
      '([abc](https://github.com/Innei/ryugi/commit/' +
      shas.ios +
      '))',
    '',
    '## CLI',
    '',
    '- **Open shows the address** — Opening an artifact prints where it is. [p6]',
    '',
    '## Daemon',
    '',
    '- **Restarts after updates** — After an update it comes back on its own. [p1]',
    '- **Resume after sleep** — Sessions resume after the machine sleeps. [p4]',
    '',
    '## Agent plugin',
    '',
    '- **One question** — Brainstorming asks one at a time. ' +
      '([abc](https://github.com/Innei/ryugi/commit/' +
      shas.skills +
      '))',
    '- **Launcher after updates** — The agent finds Artideck after an update. ' +
      '([abc](https://github.com/Innei/ryugi/commit/' +
      shas.launcher +
      '))',
    '',
    '---',
    '',
    '## 作品',
    '',
    '- **证据表格自动换行** — 验收报告里的长单元格内容现在会自动换行。[p2]',
    '',
    '## Artideck Cloud',
    '',
    '- **分享链接默认打开最新版** — 已发布的链接现在会直接展示最新版本。[p3]',
    '- **团队空间** — 控制台现在会显示团队空间。[p5]',
    '',
    '## iOS 客户端',
    '',
    '- **菜单直接作答** — 文档里的问题现在可以直接点菜单回复。' +
      '([abc](https://github.com/Innei/ryugi/commit/' +
      shas.ios +
      '))',
    '',
    '## CLI',
    '',
    '- **打开作品时显示地址** — 打开作品时会在终端打印本地访问地址。[p6]',
    '',
    '## 本地服务',
    '',
    '- **更新后自动重启** — 更新完成后本地服务会自动重新拉起。[p1]',
    '- **休眠后自动恢复会话** — 电脑休眠唤醒后，会话会自动恢复。[p4]',
    '',
    '## Agent 插件',
    '',
    '- **逐个提问** — 头脑风暴阶段现在每次只提一个问题。' +
      '([abc](https://github.com/Innei/ryugi/commit/' +
      shas.skills +
      '))',
    '- **更新后自动找到新版** — 更新后 Agent 可以正常找到最新版的 Artideck。' +
      '([abc](https://github.com/Innei/ryugi/commit/' +
      shas.launcher +
      '))',
  ].join('\n');
let FULL_NOTE;
before(() => {
  FULL_NOTE = fullNote();
});

const aiEnv = (server) => ({
  RELEASE_NOTES_API_URL: server.url,
  RELEASE_NOTES_API_KEY: 'test-key',
});

test('an AI bullet about a private change carries its marker, which the note drops', async () => {
  const server = await stub(() => FULL_NOTE);
  try {
    const { code, stdout } = await run(
      ['--tag', 'v1.1.0', '--cloud', cloud, '--ai-strict'],
      aiEnv(server),
    );
    assert.equal(code, 0);
    assert.match(
      stdout,
      /^- \*\*Restarts after updates\*\* — After an update it comes back on its own\.$/m,
    );
    assert.match(
      stdout,
      /^- \*\*更新后自动重启\*\* — 更新完成后本地服务会自动重新拉起。$/m,
    );
    assert.match(stdout, /\n---\n\n## 作品\n/);
    assert.doesNotMatch(stdout, /\[p\d/);
    assert.match(
      stdout,
      /\*\*Full Changelog\*\*: https:\/\/github\.com\/Innei\/ryugi\/compare\/v1\.0\.0\.\.\.v1\.1\.0/,
    );
  } finally {
    server.close();
  }
});

test('the AI gets an id and a suggested section for each commit, and no CI commits', async () => {
  const server = await stub(() => FULL_NOTE);
  try {
    await run(['--tag', 'v1.1.0', '--cloud', cloud, '--ai-strict'], aiEnv(server));
    const commits = JSON.parse(server.requests[0].messages[0].content).commits;
    const hub = commits.find((c) => c.subject.includes('hub restarts'));
    assert.equal(hub.id, 'p1');
    assert.equal(hub.area, 'Daemon');
    assert.equal(commits.find((c) => c.subject.includes('resumes a session')).area, 'Daemon');
    assert.equal(commits.find((c) => c.subject.includes('adeck open')).area, 'CLI');
    assert.equal(commits.find((c) => c.sha === shas.skills).area, 'Agent plugin');
    assert.equal(commits.find((c) => c.sha === shas.launcher).area, 'Agent plugin');
    assert.equal(commits.find((c) => c.sha === shas.ios).area, 'iOS app');
    assert.ok(!commits.some((c) => c.sha === shas.ci), 'ci commit reached the model');
    assert.ok(
      !commits.some((c) => c.subject.includes('restart test')),
      'test commit reached the model',
    );
  } finally {
    server.close();
  }
});

test('an AI note that leaves out a feature is sent back once with the reason', async () => {
  const note = FULL_NOTE.replace(/\n- \*\*Resume after sleep[^\n]*/, '');
  const server = await stub((request) => (request.messages.length === 1 ? note : FULL_NOTE));
  try {
    const { code, stdout } = await run(
      ['--tag', 'v1.1.0', '--cloud', cloud, '--ai-strict'],
      aiEnv(server),
    );
    assert.equal(code, 0);
    assert.match(stdout, /Resume after sleep/);
    assert.equal(server.requests.length, 2);
    const [, second] = server.requests;
    assert.deepEqual(
      second.messages.map((m) => m.role),
      ['user', 'assistant', 'user'],
    );
    assert.equal(second.messages[1].content, note);
    assert.match(second.messages[2].content, /the daemon resumes a session after sleep/);
  } finally {
    server.close();
  }
});

test('an AI note that leaves out a feature twice falls back', async () => {
  const note = FULL_NOTE.replace(/\n- \*\*Resume after sleep[^\n]*/, '');
  const server = await stub(() => note);
  try {
    const { code, stderr } = await run(
      ['--tag', 'v1.1.0', '--cloud', cloud, '--ai-strict'],
      aiEnv(server),
    );
    assert.equal(code, 1);
    assert.match(stderr, /ai failed: .*the daemon resumes a session after sleep/);
  } finally {
    server.close();
  }
});

test('an AI note that leaves out a public fix falls back', async () => {
  const note = FULL_NOTE.replace(/\n- \*\*One question[^\n]*/, '');
  const server = await stub(() => note);
  try {
    const { code, stderr } = await run(
      ['--tag', 'v1.1.0', '--cloud', cloud, '--ai-strict'],
      aiEnv(server),
    );
    assert.equal(code, 1);
    assert.match(stderr, /ai failed: .*brainstorming asks one question at a time/);
  } finally {
    server.close();
  }
});

test('an AI bullet with neither a link nor a marker falls back even with private changes', async () => {
  const server = await stub(() => FULL_NOTE.replace(' [p2]', ''));
  try {
    const { code, stderr } = await run(
      ['--tag', 'v1.1.0', '--cloud', cloud, '--ai-strict'],
      aiEnv(server),
    );
    assert.equal(code, 1);
    assert.match(stderr, /ai failed: bullet without a link/);
  } finally {
    server.close();
  }
});

test('an AI marker for a commit it was not given falls back', async () => {
  const server = await stub(() => FULL_NOTE.replace('[p4]', '[p4, p9]'));
  try {
    const { code, stderr } = await run(
      ['--tag', 'v1.1.0', '--cloud', cloud, '--ai-strict'],
      aiEnv(server),
    );
    assert.equal(code, 1);
    assert.match(stderr, /ai failed: unknown private marker p9/);
  } finally {
    server.close();
  }
});

test('an AI note cut off at the token limit falls back', async () => {
  const server = await stub(() => ({ content: FULL_NOTE, stop_reason: 'max_tokens' }));
  try {
    const { code, stderr } = await run(
      ['--tag', 'v1.1.0', '--cloud', cloud, '--ai-strict'],
      aiEnv(server),
    );
    assert.equal(code, 1);
    assert.match(stderr, /ai failed: .*token limit/);
  } finally {
    server.close();
  }
});

test('the last commit keeps its diff after large ones earlier in the range', async () => {
  const server = await stub(() => '');
  try {
    await run(['--tag', 'v1.2.0', '--ai'], aiEnv(server));
    const commits = JSON.parse(server.requests[0].messages[0].content).commits;
    const late = commits.find((c) => c.sha === shas.late);
    assert.match(late.diff, /late fix marker/);
    const total = commits.reduce((sum, c) => sum + c.diff.length, 0);
    assert.ok(total <= 40000, 'diffs total ' + total);
  } finally {
    server.close();
  }
});

test('a fallback in Actions is written to the step summary', async () => {
  const summary = path.join(root, 'summary.md');
  const server = await stub(
    () =>
      '## Agent plugin\n\n- **One question** — Asked one at a time.\n\n---\n\n## Agent 插件\n\n- **逐个提问** — 每次只问一个问题。',
  );
  try {
    const { code } = await run(['--tag', 'v1.1.0', '--ai'], {
      ...aiEnv(server),
      GITHUB_STEP_SUMMARY: summary,
    });
    assert.equal(code, 0);
    assert.match(
      fs.readFileSync(summary, 'utf8'),
      /AI release notes failed.*bullet without a link/s,
    );
  } finally {
    server.close();
  }
});

test('an AI note that links a private commit falls back to the template note', async () => {
  const server = await stub(
    () =>
      '## Hub & CLI\n\n- **Hub restarts** — It comes back. ([x](https://github.com/Innei/ryugi/commit/' +
      shas.hub +
      '))',
  );
  try {
    const { code, stdout, stderr } = await run(['--tag', 'v1.1.0', '--cloud', cloud, '--ai'], {
      RELEASE_NOTES_API_URL: server.url,
      RELEASE_NOTES_API_KEY: 'test-key',
    });
    assert.equal(code, 0);
    assert.match(stderr, /ai failed/);
    assert.match(stdout, /^- \*\*New\*\* — The hub restarts itself after an update$/m);
  } finally {
    server.close();
  }
});

test('an AI note with an unlinked bullet and no private changes falls back', async () => {
  const server = await stub(
    () =>
      '## Agent plugin\n\n- **One question** — Asked one at a time.\n\n---\n\n## Agent 插件\n\n- **逐个提问** — 每次只问一个问题。',
  );
  try {
    const { stdout, stderr } = await run(['--tag', 'v1.1.0', '--ai'], {
      RELEASE_NOTES_API_URL: server.url,
      RELEASE_NOTES_API_KEY: 'test-key',
    });
    assert.match(stderr, /ai failed: bullet without a link/);
    assert.ok(stdout.includes('/commit/' + shas.skills + ')'));
  } finally {
    server.close();
  }
});

test('an AI note without the bilingual Chinese half falls back', async () => {
  const englishOnly = FULL_NOTE.split('\n\n---\n\n')[0];
  const server = await stub(() => englishOnly);
  try {
    const { code, stderr } = await run(
      ['--tag', 'v1.1.0', '--cloud', cloud, '--ai-strict'],
      aiEnv(server),
    );
    assert.equal(code, 1);
    assert.match(stderr, /ai failed: missing bilingual separator/);
  } finally {
    server.close();
  }
});

test('an AI note with mismatched Chinese sections falls back', async () => {
  const badSections = FULL_NOTE.replace('## 本地服务', '## 后台进程');
  const server = await stub(() => badSections);
  try {
    const { code, stderr } = await run(
      ['--tag', 'v1.1.0', '--cloud', cloud, '--ai-strict'],
      aiEnv(server),
    );
    assert.equal(code, 1);
    assert.match(stderr, /ai failed: unknown section 后台进程/);
  } finally {
    server.close();
  }
});

test('an AI note that leaves out a commit in the Chinese half falls back', async () => {
  const missingInZh = FULL_NOTE.replace(/\n- \*\*休眠后自动恢复会话[^\n]*/, '');
  const server = await stub(() => missingInZh);
  try {
    const { code, stderr } = await run(
      ['--tag', 'v1.1.0', '--cloud', cloud, '--ai-strict'],
      aiEnv(server),
    );
    assert.equal(code, 1);
    assert.match(stderr, /ai failed: zh note leaves out .*the daemon resumes a session after sleep/);
  } finally {
    server.close();
  }
});

test('an AI note with no Chinese text in the second half falls back', async () => {
  const [en] = FULL_NOTE.split('\n\n---\n\n');
  const server = await stub(() => `${en}\n\n---\n\n${en}`);
  try {
    const { code, stderr } = await run(
      ['--tag', 'v1.1.0', '--cloud', cloud, '--ai-strict'],
      aiEnv(server),
    );
    assert.equal(code, 1);
    assert.match(stderr, /ai failed: Chinese version has no Chinese text/);
  } finally {
    server.close();
  }
});

test('a bilingual maintenance one-liner passes validation', async () => {
  commit(pub, 'chore: release 1.2.1', { 'package.json': '{"version":"1.2.1"}\n' });
  git(pub, 'tag', 'v1.2.1');
  const server = await stub(
    () => 'Version bump only.\n\n---\n\n仅版本号更新。',
  );
  try {
    const { code, stdout } = await run(['--tag', 'v1.2.1', '--ai-strict'], aiEnv(server));
    assert.equal(code, 0);
    assert.match(stdout, /^Version bump only\.\n\n---\n\n仅版本号更新。\n\n\*\*Full Changelog\*\*:/);
  } finally {
    server.close();
    git(pub, 'tag', '-d', 'v1.2.1');
  }
});
