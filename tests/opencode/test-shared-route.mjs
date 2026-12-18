import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath, pathToFileURL } from 'node:url';

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');

test('a plugin without skills injects the route bootstrap from ~/.agents/skills', async () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'adeck-opencode-shared-'));
  const plugins = path.join(tmp, 'plugin', '.opencode', 'plugins');
  fs.mkdirSync(plugins, { recursive: true });
  fs.copyFileSync(path.join(repoRoot, '.opencode', 'plugins', 'ryugi.js'), path.join(plugins, 'ryugi.js'));
  const home = path.join(tmp, 'home');
  fs.mkdirSync(path.join(home, '.agents', 'skills', 'route'), { recursive: true });
  fs.writeFileSync(
    path.join(home, '.agents', 'skills', 'route', 'SKILL.md'),
    '---\nname: route\n---\n\nSHARED ROUTE MARKER\n',
  );
  const previousHome = process.env.HOME;
  process.env.HOME = home;
  try {
    const mod = await import(pathToFileURL(path.join(plugins, 'ryugi.js')).href);
    const plugin = await mod.RyugiPlugin({ client: {}, directory: '.' });
    const output = { messages: [{ info: { role: 'user' }, parts: [{ type: 'text', text: 'hi' }] }] };
    await plugin['experimental.chat.messages.transform']({}, output);
    assert.ok(output.messages[0].parts.some((part) => part.text.includes('SHARED ROUTE MARKER')));
  } finally {
    process.env.HOME = previousHome;
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});
