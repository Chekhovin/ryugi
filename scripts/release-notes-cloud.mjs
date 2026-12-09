export const CLOUD_SHIPPED_PATHS = [
  'packages/artifacts',
  'packages/shared',
  'packages/document-engine',
  'packages/extension',
  'daemon',
  'web',
  'src',
];
export const CLOUD_HIDDEN_SCOPES = new Set([
  'admin',
  'analytics',
  'campaigns',
  'db',
  'design',
  'growth',
  'landing',
  'legal',
  'lifecycle',
  'lifecycle-mail',
  'mail',
  'maintenance',
  'monitor',
  'og',
  'seo',
  'waitlist',
  'worker',
]);

const INTERNAL_PATH =
  /^(?:src\/(?:admin|analytics|campaigns|lifecycle|maintenance|monitor|og|waitlist)\/|(?:web|packages\/[^/]+)\/(?:test|tests)\/)/;

function pathArea(file) {
  if (!CLOUD_SHIPPED_PATHS.some((p) => file.startsWith(`${p}/`))) return null;
  if (INTERNAL_PATH.test(file)) return null;
  if (file.startsWith('daemon/')) return 'Daemon';
  if (file.startsWith('web/') || file.startsWith('src/')) return 'Artideck Cloud';
  if (/^packages\/artifacts\/src\/core\/(?:cli|server)\/.*(?:cloud|publish|share|relay)/.test(file))
    return 'Artideck Cloud';
  if (file.startsWith('packages/artifacts/src/core/cli/')) return 'CLI';
  if (file.startsWith('packages/artifacts/src/core/server/')) return 'Daemon';
  return /^packages\/artifacts\/[^/]+$/.test(file) ? 'CLI' : 'Artifacts';
}

export function privateArea(parsed, files, scopeArea) {
  const counts = new Map();
  for (const f of files) {
    const area = pathArea(f);
    if (area) counts.set(area, (counts.get(area) ?? 0) + 1);
  }
  if (!counts.size) return null;
  if (parsed.scope !== 'artifacts' && scopeArea[parsed.scope]) return scopeArea[parsed.scope];
  return [...counts].sort((a, b) => b[1] - a[1])[0][0];
}
