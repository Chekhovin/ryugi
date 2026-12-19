import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath, pathToFileURL } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, '../..');

test('package.json declares omp extension and skills', () => {
  const pkg = JSON.parse(fs.readFileSync(path.join(repoRoot, 'package.json'), 'utf8'));
  assert.ok(pkg.keywords.includes('omp-plugin'));
  assert.deepEqual(pkg.omp?.extensions, ['./.omp/extensions/ryugi.ts']);
  assert.deepEqual(pkg.omp?.skills, ['./skills']);
});

test('each extension discovered from the OMP project directory exports a factory', async () => {
  const dir = path.join(repoRoot, '.omp', 'extensions');
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (!entry.isFile() || !/\.[jt]s$/.test(entry.name)) continue;
    const mod = await import(pathToFileURL(path.join(dir, entry.name)).href);
    assert.equal(typeof mod.default, 'function', `${entry.name} must default-export an extension factory`);
  }
});

test('nodeBin falls back to node when execPath is an embedded host binary like omp.exe', async () => {
  const extUrl = pathToFileURL(path.join(repoRoot, '.omp', 'extensions', 'ryugi.ts')).href;
  const mod = await import(extUrl);

  assert.equal(mod.nodeBin('/usr/local/bin/node'), '/usr/local/bin/node');
  assert.equal(mod.nodeBin('C:\\Program Files\\nodejs\\node.exe'), 'C:\\Program Files\\nodejs\\node.exe');
  assert.equal(mod.nodeBin('/Users/dev/.bun/bin/bun'), '/Users/dev/.bun/bin/bun');
  assert.equal(mod.nodeBin('C:\\Users\\dev\\AppData\\Local\\Tern\\omp\\bin\\omp.exe'), 'node');
  assert.equal(mod.nodeBin('/usr/local/bin/omp'), 'node');
});

// The model context OMP rebuilds from the session (`buildSessionContext`), driven the way the host
// drives it: `before_agent_start` runs before the prompt is persisted, and a returned message is
// appended once after the user message.
function ompSession(messages = []) {
  const session = {
    messages,
    ctx: { sessionManager: { buildSessionContext: () => ({ messages: session.messages }) } },
    async prompt(handler, text) {
      const result = await handler(
        { type: 'before_agent_start', reason: 'prompt', prompt: text, systemPrompt: [] },
        session.ctx,
      );
      session.messages = [
        ...session.messages,
        { role: 'user', content: [{ type: 'text', text }], timestamp: Date.now() },
        ...(result?.message ? [{ role: 'custom', ...result.message, timestamp: Date.now() }] : []),
        { role: 'assistant', content: [{ type: 'text', text: 'ok' }], timestamp: Date.now() },
      ];
      return result;
    },
  };
  return session;
}

const bootstrapCount = (messages) =>
  messages.filter((message) => message.customType === 'adeck-bootstrap').length;

async function loadOmpExtension() {
  const extUrl = pathToFileURL(path.join(repoRoot, '.omp', 'extensions', 'ryugi.ts')).href;
  const mod = await import(`${extUrl}?cachebust=${Date.now()}-${Math.random()}`);
  const handlers = new Map();
  mod.default({
    on(event, fn) {
      handlers.set(event, fn);
    },
    sendMessage() {},
  });
  return handlers;
}

test('omp extension persists the bootstrap once, right after the first user message', async () => {
  const handlers = await loadOmpExtension();
  assert.ok(handlers.has('before_agent_start'));
  for (const transient of ['context', 'session_compact']) {
    assert.equal(handlers.has(transient), false, `no ${transient} handler`);
  }
  assert.equal(await handlers.get('agent_end')({ type: 'agent_end' }, ompSession().ctx), undefined);
  const beforeAgentStart = handlers.get('before_agent_start');
  const session = ompSession();

  const first = await session.prompt(beforeAgentStart, 'Let us make a react todo list');
  assert.equal(first.message.customType, 'adeck-bootstrap');
  assert.equal(first.message.display, false, 'hidden from the transcript');
  assert.equal(first.message.excludeFromContext, undefined, 'kept in model context');
  const injected = first.message.content;
  assert.match(injected, /^<EXTREMELY_IMPORTANT>\nadeck:route bootstrap for omp\n/);
  assert.match(injected, /The route skill \(`adeck:route`\)/);
  assert.match(injected, /# Ryugi Workflows/, 'body of skills/route/SKILL.md');
  assert.doesNotMatch(injected, /^name: route/m, 'frontmatter stripped');
  assert.match(injected, /skill:\/\//);
  assert.match(injected, /`task`/);
  assert.match(injected, /`todo`/);
  assert.deepEqual(
    session.messages.map((message) => message.role),
    ['user', 'custom', 'assistant'],
  );

  // The second prompt replays the history it already holds: no second copy, nothing moves.
  const prefix = [...session.messages];
  assert.equal(await session.prompt(beforeAgentStart, 'next turn'), undefined);
  assert.deepEqual(session.messages.slice(0, prefix.length), prefix);
  assert.equal(bootstrapCount(session.messages), 1);

  // A revived subagent's before_agent_start result is discarded; it must not inject.
  assert.equal(
    await beforeAgentStart({ type: 'before_agent_start', reason: 'revive', prompt: '' }, ompSession().ctx),
    undefined,
  );
});

test('omp extension does not inject twice on resume and reinjects after compaction and /clear', async () => {
  const session = ompSession();
  await session.prompt((await loadOmpExtension()).get('before_agent_start'), 'hello');

  // Resume: a fresh extension instance over the persisted session sees the copy it holds.
  const beforeAgentStart = (await loadOmpExtension()).get('before_agent_start');
  assert.equal(await session.prompt(beforeAgentStart, 'resumed'), undefined);
  assert.equal(bootstrapCount(session.messages), 1);

  // Compaction: the summary replaced the bootstrap, so the next prompt carries a new one.
  session.messages = [
    { role: 'compactionSummary', summary: 'earlier', timestamp: 1 },
    ...session.messages.slice(-1),
  ];
  const afterCompact = await session.prompt(beforeAgentStart, 'continue');
  assert.equal(afterCompact.message.customType, 'adeck-bootstrap');
  assert.deepEqual(
    session.messages.map((message) => message.role),
    ['compactionSummary', 'assistant', 'user', 'custom', 'assistant'],
  );
  assert.equal(await session.prompt(beforeAgentStart, 'again'), undefined);

  // /clear: the reset boundary hides everything before it from model context.
  session.messages = [];
  const afterClear = await session.prompt(beforeAgentStart, 'fresh start');
  assert.equal(afterClear.message.customType, 'adeck-bootstrap');
  assert.equal(bootstrapCount(session.messages), 1);
});

test('another <EXTREMELY_IMPORTANT> block in the history does not stand in for the bootstrap', async () => {
  const beforeAgentStart = (await loadOmpExtension()).get('before_agent_start');
  const session = ompSession([
    {
      role: 'user',
      content: '<EXTREMELY_IMPORTANT>some other plugin</EXTREMELY_IMPORTANT>',
      timestamp: 1,
    },
  ]);
  const result = await session.prompt(beforeAgentStart, 'hello');
  assert.equal(result.message.customType, 'adeck-bootstrap');
});

test('comment watch follows /new, /resume and /fork to the current session', async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'ryugi-omp-watch-'));
  const log = path.join(dir, 'spawns.log');
  const bin = path.join(dir, 'adeck-hook');
  // Records `<session> <pid>` per watcher and stays alive like the real one.
  fs.writeFileSync(bin, `#!/bin/sh\necho "$4 $$" >> "${log}"\nexec sleep 30\n`, { mode: 0o755 });

  const saved = {};
  for (const key of ['RYUGI_HOOK_BIN', 'PI_SESSION_ID', 'CLAUDE_CODE_SESSION_ID', 'CODEX_THREAD_ID', 'ANTIGRAVITY_CONVERSATION_ID']) {
    saved[key] = process.env[key];
    delete process.env[key];
  }
  process.env.RYUGI_HOOK_BIN = bin;
  t.after(() => {
    for (const [key, value] of Object.entries(saved)) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
    fs.rmSync(dir, { recursive: true, force: true });
  });

  const mod = await import(pathToFileURL(path.join(repoRoot, '.omp', 'extensions', 'ryugi.ts')).href);
  const handlers = new Map();
  mod.default({ on: (event, fn) => handlers.set(event, fn), sendMessage() {} });

  const A = '01a21376-581e-73b1-ba0f-6ff23cfc2c83';
  const B = '01a216b3-ffcf-74e3-b3bc-989d39b402fb';
  const C = '01a21800-0000-7000-8000-000000000000';
  const ctxFor = (id) => ({ cwd: dir, sessionManager: { getSessionId: () => id }, ui: { notify() {} } });
  const spawns = async (count) => {
    for (let i = 0; i < 100; i++) {
      const lines = fs.existsSync(log) ? fs.readFileSync(log, 'utf8').trim().split('\n').filter(Boolean) : [];
      if (lines.length >= count) return lines.map((line) => line.split(' '));
      await new Promise((r) => setTimeout(r, 20));
    }
    assert.fail(`expected ${count} watcher spawns`);
  };
  const alive = (pid) => {
    try {
      process.kill(Number(pid), 0);
      return true;
    } catch {
      return false;
    }
  };

  await handlers.get('session_start')({}, ctxFor(A));
  const [[firstSession, firstPid]] = await spawns(1);
  assert.equal(firstSession, A);

  // `/new` or `/resume`: the watch moves to the new session and the old watcher stops.
  await handlers.get('session_switch')({ reason: 'new' }, ctxFor(B));
  const afterSwitch = await spawns(2);
  assert.equal(afterSwitch[1][0], B);
  for (let i = 0; i < 50 && alive(firstPid); i++) await new Promise((r) => setTimeout(r, 20));
  assert.equal(alive(firstPid), false);

  // `/branch` rewinds within the same session: the running watcher is kept.
  await handlers.get('session_branch')({ reason: 'branch' }, ctxFor(B));
  // `/fork` lands in a new session.
  await handlers.get('session_branch')({ reason: 'fork' }, ctxFor(C));
  const afterFork = await spawns(3);
  assert.deepEqual(
    afterFork.map(([session]) => session),
    [A, B, C],
  );

  await handlers.get('session_shutdown')({});
  for (let i = 0; i < 50 && alive(afterFork[2][1]); i++) await new Promise((r) => setTimeout(r, 20));
  assert.equal(alive(afterFork[2][1]), false);
});

test('hookBin resolves ~/.artideck/hook with ~/.ryugi fallback and spawns set windowsHide', async (t) => {
  const pkg = JSON.parse(fs.readFileSync(path.join(repoRoot, 'package.json'), 'utf8'));
  const extSource = fs.readFileSync(path.join(repoRoot, '.omp', 'extensions', 'ryugi.ts'), 'utf8');
  assert.match(extSource, /detached:\s*true[\s\S]*?windowsHide:\s*true/);

  const mod = await import(pathToFileURL(path.join(repoRoot, '.omp', 'extensions', 'ryugi.ts')).href);
  const savedHookBin = process.env.RYUGI_HOOK_BIN;
  delete process.env.RYUGI_HOOK_BIN;
  const fakeHome = fs.mkdtempSync(path.join(os.tmpdir(), 'ryugi-omp-home-'));
  t.after(() => {
    if (savedHookBin === undefined) delete process.env.RYUGI_HOOK_BIN;
    else process.env.RYUGI_HOOK_BIN = savedHookBin;
    fs.rmSync(fakeHome, { recursive: true, force: true });
  });

  const binName = process.platform === 'win32' ? 'adeck-hook.exe' : 'adeck-hook';
  const legacyDir = path.join(fakeHome, '.ryugi', 'hook', pkg.version);
  fs.mkdirSync(legacyDir, { recursive: true });
  const legacyBin = path.join(legacyDir, binName);
  fs.writeFileSync(legacyBin, 'fake', { mode: 0o755 });
  assert.equal(mod.hookBin(fakeHome), legacyBin);

  const artideckDir = path.join(fakeHome, '.artideck', 'hook', pkg.version);
  fs.mkdirSync(artideckDir, { recursive: true });
  const artideckBin = path.join(artideckDir, binName);
  fs.writeFileSync(artideckBin, 'fake', { mode: 0o755 });
  assert.equal(mod.hookBin(fakeHome), artideckBin);
});

test('omp reports its turns and tools to the hub through the hook binary', async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'ryugi-omp-status-'));
  const log = path.join(dir, 'events.log');
  const bin = path.join(dir, 'adeck-hook');
  fs.writeFileSync(
    bin,
    `#!/bin/sh\nif [ "$1" = event ]; then { printf '%s %s %s ' "$1" "$2" "$3"; cat; } > "${log}.$$"; mv "${log}.$$" "${log}-$$"; else exec sleep 30; fi\n`,
    { mode: 0o755 },
  );
  const saved = {};
  for (const key of ['RYUGI_HOOK_BIN', 'PI_SESSION_ID', 'CLAUDE_CODE_SESSION_ID', 'CODEX_THREAD_ID', 'ANTIGRAVITY_CONVERSATION_ID']) {
    saved[key] = process.env[key];
    delete process.env[key];
  }
  process.env.RYUGI_HOOK_BIN = bin;
  const handlers = new Map();
  t.after(async () => {
    await handlers.get('session_shutdown')?.({});
    for (const [key, value] of Object.entries(saved)) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
    fs.rmSync(dir, { recursive: true, force: true });
  });
  const mod = await import(pathToFileURL(path.join(repoRoot, '.omp', 'extensions', 'ryugi.ts')).href);
  mod.default({ on: (event, fn) => handlers.set(event, fn), sendMessage() {} });

  const id = '01a21376-581e-73b1-ba0f-6ff23cfc2c83';
  const ctx = {
    cwd: dir,
    sessionManager: { getSessionId: () => id, buildSessionContext: () => ({ messages: [] }) },
    ui: { notify() {} },
  };
  await handlers.get('session_start')({}, ctx);
  await handlers.get('before_agent_start')({ type: 'before_agent_start', reason: 'prompt', prompt: 'hi' }, ctx);
  await handlers.get('tool_call')({ type: 'tool_call', toolCallId: 'c', toolName: 'edit', input: { path: 'a.html' } }, ctx);
  await handlers.get('tool_approval_requested')({ type: 'tool_approval_requested', toolCallId: 'c', toolName: 'bash' }, ctx);
  await handlers.get('tool_result')({ type: 'tool_result', toolCallId: 'c', toolName: 'edit', input: {} }, ctx);
  await handlers.get('agent_end')({ type: 'agent_end' }, ctx);

  const read = async (count) => {
    for (let i = 0; i < 100; i++) {
      const lines = fs
        .readdirSync(dir)
        .filter((name) => name.startsWith('events.log-'))
        .map((name) => fs.readFileSync(path.join(dir, name), 'utf8'));
      if (lines.length >= count) return lines;
      await new Promise((r) => setTimeout(r, 20));
    }
    assert.fail(`expected ${count} events`);
  };
  const lines = await read(5);
  const events = lines.map((line) => {
    const [cmd, host, cwd, ...rest] = line.split(' ');
    return { cmd, host, cwd, input: JSON.parse(rest.join(' ')) };
  });
  assert.ok(events.every((e) => e.cmd === 'event' && e.host === 'omp' && e.cwd === dir));
  assert.ok(events.every((e) => e.input.session_id === id && e.input.cwd === dir));
  assert.deepEqual(
    events.map((e) => e.input.hook_event_name).sort(),
    ['PermissionRequest', 'PostToolUse', 'PreToolUse', 'Stop', 'UserPromptSubmit'],
  );
  const pre = events.find((e) => e.input.hook_event_name === 'PreToolUse').input;
  assert.equal(pre.tool_name, 'edit');
  assert.deepEqual(pre.tool_input, { path: 'a.html' });
});

test('a plugin without skills reads the bootstrap from ~/.agents/skills', async () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'adeck-omp-shared-'));
  const extensions = path.join(tmp, 'plugin', '.omp', 'extensions');
  fs.mkdirSync(extensions, { recursive: true });
  for (const name of fs.readdirSync(path.join(repoRoot, '.omp', 'extensions')))
    fs.copyFileSync(path.join(repoRoot, '.omp', 'extensions', name), path.join(extensions, name));
  const home = path.join(tmp, 'home');
  fs.mkdirSync(path.join(home, '.agents', 'skills', 'route'), { recursive: true });
  fs.writeFileSync(
    path.join(home, '.agents', 'skills', 'route', 'SKILL.md'),
    '---\nname: route\n---\n\nSHARED ROUTE MARKER\n',
  );
  const previousHome = process.env.HOME;
  process.env.HOME = home;
  try {
    const mod = await import(pathToFileURL(path.join(extensions, 'ryugi.ts')).href);
    assert.match(mod.getBootstrapContent() ?? '', /SHARED ROUTE MARKER/);
  } finally {
    process.env.HOME = previousHome;
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});

test('what others changed rides along with each OMP prompt, asked as the omp host', async (t) => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'omp-changes-'));
  const log = path.join(dir, 'asked.log');
  const wrapper = path.join(dir, 'adeck-hook');
  fs.writeFileSync(wrapper, "#!/bin/sh\nif [ \"$1\" = context ]; then\n  echo \"$RYUGI_HOOK_HOST $@\" >> '" + log + "'\n  cat >> '" + log + "'\n  echo \"Changed by others since you last looked:\"\n  echo \"artboard/home · human in the viewer\"\nfi\n", { mode: 0o755 });
  const saved = process.env.RYUGI_HOOK_BIN;
  process.env.RYUGI_HOOK_BIN = wrapper;
  t.after(() => {
    if (saved === undefined) delete process.env.RYUGI_HOOK_BIN;
    else process.env.RYUGI_HOOK_BIN = saved;
    fs.rmSync(dir, { recursive: true, force: true });
  });
  const handlers = await loadOmpExtension();
  const session = ompSession();
  session.ctx.cwd = dir;
  session.ctx.sessionManager.getSessionId = () => '01a21376-581e-73b1-ba0f-6ff23cfc2c83';
  session.ctx.ui = { notify() {} };
  await handlers.get('session_start')({}, session.ctx);

  const first = await session.prompt(handlers.get('before_agent_start'), 'hello');
  assert.equal(first.message.customType, 'adeck-bootstrap');
  assert.match(first.message.content, /artboard\/home · human in the viewer$/);
  const second = await session.prompt(handlers.get('before_agent_start'), 'next');
  assert.equal(second.message.customType, 'adeck-changes');
  assert.equal(second.message.display, false);

  const asked = fs.readFileSync(log, 'utf8');
  assert.match(asked, /^omp context\n/);
  assert.match(asked, /"session_id":"01a21376-581e-73b1-ba0f-6ff23cfc2c83"/);
  await handlers.get('session_shutdown')?.({}, session.ctx);
});
