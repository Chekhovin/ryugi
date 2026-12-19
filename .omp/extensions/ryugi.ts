import { spawn, spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, readFileSync, statSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { createInterface } from 'node:readline';
import { fileURLToPath } from 'node:url';

import type { ExtensionAPI, ExtensionContext } from '@oh-my-pi/pi-coding-agent';

import { type AgentSession, type HubEventName, reportAgentEvent, type ToolCall } from '../lib/agent-status.ts';

// `process.execPath` is only a JavaScript runtime under node/bun. omp.exe embeds bun and reports itself,
// so spawning it with a script path starts a whole new omp session that loads this extension again.
export function nodeBin(execPath = process.execPath): string {
  return /(?:^|[\\/])(?:node|bun)(?:\.exe)?$/i.test(execPath) ? execPath : 'node';
}

const UUID = /^[\da-f]{8}(?:-[\da-f]{4}){3}-[\da-f]{12}$/i;
const EXTREMELY_IMPORTANT_MARKER = '<EXTREMELY_IMPORTANT>';
const BOOTSTRAP_MARKER = 'adeck:route bootstrap for omp';
const BOOTSTRAP_CUSTOM_TYPE = 'adeck-bootstrap';
const CHANGES_CUSTOM_TYPE = 'adeck-changes';
const CHANGES_WAIT_MS = 8_000;

function changesByOthers(cwd: string | undefined, session: string | undefined): string {
  const bin = hookBin();
  if (!bin || !cwd || !session) return '';
  try {
    const run = spawnSync(bin, ['context'], {
      input: JSON.stringify({ hook_event_name: 'UserPromptSubmit', session_id: session, cwd }),
      env: { ...process.env, RYUGI_HOOK_HOST: 'omp' },
      encoding: 'utf8',
      timeout: CHANGES_WAIT_MS,
      windowsHide: true,
    });
    return run.status === 0 ? run.stdout.trim() : '';
  } catch {
    return '';
  }
}

const HOOK_WAIT_MS = 60_000;

const extensionDir = dirname(fileURLToPath(import.meta.url));
const packageRoot = resolve(extensionDir, '../..');
const skillsDir = resolve(packageRoot, 'skills');
// A plugin that adeck installs carries no skills; they live in ~/.agents/skills.
function bootstrapSkillPath(): string {
  const own = resolve(skillsDir, 'route', 'SKILL.md');
  const shared = join(homedir(), '.agents', 'skills', 'route', 'SKILL.md');
  return existsSync(own) || !existsSync(shared) ? own : shared;
}

let cachedBootstrap: string | null | undefined;

export default function ryugiOmpExtension(omp: ExtensionAPI) {
  let channel: { close: () => void } | undefined;
  let ownedSessionEnv: string | undefined;
  let session: string | undefined;
  let current: AgentSession | undefined;
  const report = (name: HubEventName, tool?: ToolCall) => reportAgentEvent(hookBin(), current, name, tool);

  const stopCommentWatch = () => {
    channel?.close();
    channel = undefined;
    if (ownedSessionEnv && process.env.PI_SESSION_ID === ownedSessionEnv) {
      delete process.env.PI_SESSION_ID;
    }
    ownedSessionEnv = undefined;
  };

  // `/new` and `/resume` (session_switch) and `/fork` (session_branch) change the session inside one omp
  // process without another session_start. The bash tool follows the new id, so `ryugi start` subscribes
  // it; the comment watch has to follow it too, or the new session's comments never arrive.
  const followSession = async (_event: unknown, ctx: ExtensionContext) => {
    const rawSessionId = ctx.sessionManager?.getSessionId?.();
    const sessionUuid = rawSessionId ? toSessionUuid(rawSessionId) : undefined;
    const key = sessionUuid ? `${ctx.cwd}\n${sessionUuid}` : undefined;
    if (key !== undefined && key === session) return;
    session = key;
    stopCommentWatch();
    current = sessionUuid ? { cwd: ctx.cwd, session: sessionUuid } : undefined;
    if (!sessionUuid) return;

    const hasOuterHost = Boolean(
      process.env.CLAUDE_CODE_SESSION_ID ||
        process.env.CODEX_THREAD_ID ||
        process.env.ANTIGRAVITY_CONVERSATION_ID ||
        process.env.PI_SESSION_ID,
    );

    // Expose session UUID to child bash calls (`ryugi.cjs start --artifact ...`) when OMP is the top host.
    if (!hasOuterHost) {
      process.env.PI_SESSION_ID = sessionUuid;
      ownedSessionEnv = sessionUuid;
      channel = watchComments(omp, ctx, ctx.cwd, sessionUuid);
    }
  };

  omp.on('session_start', followSession);
  omp.on('session_switch', followSession);
  omp.on('session_branch', followSession);

  omp.on('session_shutdown', async () => {
    report('SessionEnd');
    stopCommentWatch();
  });

  omp.on('tool_call', async (event) => report('PreToolUse', event));
  omp.on('tool_result', async (event) => report('PostToolUse', event));
  omp.on('tool_approval_requested', async () => report('PermissionRequest'));
  omp.on('agent_end', async () => report('Stop'));

  // Claude Code's SessionStart semantics: the bootstrap is persisted once, right after the first user
  // message, and replayed unchanged by every later request, so the prompt-cache prefix never moves.
  // Whether it is still in model context is read from the session itself, so a resumed session does
  // not get a second copy, and compaction, `/clear` and `/new`/`/resume`/`/fork` (which leave a context
  // without it) get a fresh one with the next prompt.
  omp.on('before_agent_start', async (event, ctx) => {
    if (event.reason === 'revive') return;
    report('UserPromptSubmit');
    const changes = changesByOthers(current?.cwd, current?.session);
    const injected = ctx.sessionManager.buildSessionContext().messages.some(messageContainsBootstrap);
    const bootstrap = injected ? null : getBootstrapContent();
    if (bootstrap) {
      return {
        message: {
          customType: BOOTSTRAP_CUSTOM_TYPE,
          content: changes ? `${bootstrap}\n\n${changes}` : bootstrap,
          display: false,
          attribution: 'agent' as const,
        },
      };
    }
    if (!changes) return;
    return {
      message: { customType: CHANGES_CUSTOM_TYPE, content: changes, display: false, attribution: 'agent' as const },
    };
  });
}

export function toSessionUuid(sessionId: string): string {
  if (UUID.test(sessionId)) return sessionId;
  const hash = createHash('sha256').update(`omp:${sessionId}`).digest('hex');
  return [
    hash.slice(0, 8),
    hash.slice(8, 12),
    `5${hash.slice(13, 16)}`,
    `8${hash.slice(17, 20)}`,
    hash.slice(20, 32),
  ].join('-');
}

function executable(file: string): boolean {
  try {
    const stat = statSync(file);
    if (!stat.isFile()) return false;
    return process.platform === 'win32' ? true : (stat.mode & 0o111) !== 0;
  } catch {
    return false;
  }
}

function resolveHookCandidate(basePath: string): string | null {
  if (executable(basePath)) return basePath;
  if (process.platform === 'win32' && !basePath.endsWith('.exe')) {
    const exe = `${basePath}.exe`;
    if (executable(exe)) return exe;
  }
  return null;
}

// ~/.artideck, or ~/.ryugi until the CLI moves it there.
function userStore(home = homedir()): string {
  const isDir = (dir: string) => {
    try {
      return statSync(dir).isDirectory();
    } catch {
      return false;
    }
  };
  const store = join(home, '.artideck');
  const legacy = join(home, '.ryugi');
  return !isDir(store) && isDir(legacy) ? legacy : store;
}

export function hookBin(home = homedir()): string | null {
  const override = process.env.RYUGI_HOOK_BIN;
  if (override) return resolveHookCandidate(override);
  const local = resolveHookCandidate(join(packageRoot, 'hook', 'target', 'release', 'adeck-hook'));
  if (local) return local;
  let version: string | undefined;
  try {
    version = JSON.parse(readFileSync(join(packageRoot, 'package.json'), 'utf8')).version;
  } catch {
    return null;
  }
  return resolveHookCandidate(join(userStore(home), 'hook', String(version), 'adeck-hook'));
}

function requestHookInstall() {
  try {
    spawn(nodeBin(), [join(skillsDir, 'artifacts', 'app', 'ryugi.cjs'), 'hook-install'], {
      detached: true,
      stdio: 'ignore',
      windowsHide: true,
    }).unref();
  } catch {}
}

function watchComments(omp: ExtensionAPI, ctx: ExtensionContext, cwd: string, session: string) {
  let reported: string | undefined;
  const report = (error: unknown) => {
    const message = `Ryugi comment watch: ${error instanceof Error ? error.message : String(error)}`;
    if (message === reported) return;
    reported = message;
    try {
      ctx.ui.notify(message, 'warning');
    } catch {
      console.error(message);
    }
  };

  let closed = false;
  let child: ReturnType<typeof spawn> | undefined;
  let timer: ReturnType<typeof setTimeout> | undefined;

  const start = (bin: string) => {
    const watcher = spawn(bin, ['watch', 'pi', cwd, session], {
      // omp marks only the shells it spawns with OMPCODE; the watcher needs it to name the agent OMP, not Pi.
      env: { ...process.env, OMPCODE: '1', RYUGI_PLUGIN_ROOT: packageRoot },
      stdio: ['pipe', 'pipe', 'ignore'],
      windowsHide: true,
    });
    child = watcher;
    watcher.on('error', report);
    watcher.stdin?.on('error', () => {});
    createInterface({ input: watcher.stdout! }).on('line', (line) => {
      let event: { id: unknown; type: string; content: string };
      try {
        event = JSON.parse(line);
      } catch {
        return;
      }
      try {
        Promise.resolve(
          omp.sendMessage(
            { customType: event.type, content: event.content, display: true },
            { triggerTurn: true, deliverAs: 'followUp' },
          ),
        ).then(() => watcher.stdin?.write(`${JSON.stringify({ delivered: event.id })}\n`), report);
      } catch (error) {
        report(error);
      }
    });
  };

  // OMP starts the watch once per session, so a first-run hook download is waited out rather than skipped.
  const deadline = Date.now() + HOOK_WAIT_MS;
  const attempt = (first: boolean) => {
    if (closed) return;
    const bin = hookBin();
    if (bin) return start(bin);
    if (first) requestHookInstall();
    if (Date.now() < deadline) timer = setTimeout(() => attempt(false), 1000);
  };
  attempt(true);

  return {
    close() {
      closed = true;
      if (timer) clearTimeout(timer);
      child?.kill();
    },
  };
}

export function getBootstrapContent(): string | null {
  if (cachedBootstrap !== undefined) return cachedBootstrap;

  try {
    const skillContent = readFileSync(bootstrapSkillPath(), 'utf8');
    const body = stripFrontmatter(skillContent);
    cachedBootstrap = `${EXTREMELY_IMPORTANT_MARKER}
${BOOTSTRAP_MARKER}

You have Artideck.

The route skill (\`adeck:route\`) content is included below and is already loaded for this OMP session. Follow it now. Do not try to load route again.

${body}

${ompToolMapping()}
</EXTREMELY_IMPORTANT>`;
    return cachedBootstrap;
  } catch {
    cachedBootstrap = null;
    return null;
  }
}

function stripFrontmatter(content: string): string {
  const match = content.match(/^---\r?\n[\s\S]*?\r?\n---\r?\n([\s\S]*)$/);
  return (match ? match[1] : content).trim();
}

export function ompToolMapping(): string {
  return `## OMP tool mapping

OMP discovers installed skills automatically but does not expose a separate \`Skill\` tool. When a Ryugi instruction says to invoke a skill (such as \`adeck:brainstorming\`, \`adeck:artifacts\`, \`adeck:executing-specs\`, or \`adeck:verifying\`), load it with \`read\` using \`skill://<name>\` (or read its \`SKILL.md\` path directly). Using \`read\` is the native skill-loading mechanism on OMP.

OMP's built-in coding tools are lowercase:
- Read a file, read a skill, or fetch a URL: \`read\` (supports local paths, \`skill://<name>\`, and \`http(s)://\` URLs)
- Create or edit a file: \`write\`, \`edit\` (and \`ast_edit\` for structural edits)
- Run a shell command: \`bash\`
- Search file contents / find files by name: \`grep\`, \`glob\` / \`find\` (and \`ast_grep\` for AST queries)
- Search the web: \`web_search\`
- Ask your human partner a structured question: \`ask\`
- Create / update todos (treat older \`TodoWrite\` references as this): \`todo\`
- Dispatch a subagent (\`Subagent (general-purpose):\` template): \`task\` (with \`wait\` when awaiting async subagents)`;
}

// Only this extension's own marker counts: another `<EXTREMELY_IMPORTANT>` block in the history must
// not keep the bootstrap out of a session.
function messageContainsBootstrap(message: unknown): boolean {
  if (!message || typeof message !== 'object' || !('content' in message)) return false;
  const { content } = message;
  if (typeof content === 'string') return content.includes(BOOTSTRAP_MARKER);
  return (
    Array.isArray(content) &&
    content.some(
      (part) =>
        part?.type === 'text' && typeof part.text === 'string' && part.text.includes(BOOTSTRAP_MARKER),
    )
  );
}
