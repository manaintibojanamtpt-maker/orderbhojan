import { execSync } from 'node:child_process';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const root = resolve(__dirname, '..');

const pkg = JSON.parse(readFileSync(resolve(root, 'package.json'), 'utf8'));
const viteConfig = readFileSync(resolve(root, 'vite.config.ts'), 'utf8');
const cacheMatch = viteConfig.match(/cacheId:\s*'([^']+)'/);
const pwaCacheVersion = cacheMatch ? cacheMatch[1] : 'orderbhojan-pwa-v19';

let commitSha = process.env.GITHUB_SHA?.trim() || '';
if (!commitSha) {
  try {
    commitSha = execSync('git rev-parse HEAD', { cwd: root, encoding: 'utf8' }).trim();
  } catch {
    commitSha = 'unknown';
  }
}

const buildInfo = {
  application: pkg.name || 'orderbhojan',
  version: pkg.version || '0.9.0-px2',
  commitSha,
  buildTimestampUtc: new Date().toISOString(),
  firebaseProjectId: 'orderbhojan',
  hostingTarget: 'orderbhojan',
  pwaCacheVersion,
};

const outPath = resolve(root, 'public', 'build-info.json');
mkdirSync(dirname(outPath), { recursive: true });
writeFileSync(outPath, `${JSON.stringify(buildInfo, null, 2)}\n`, 'utf8');
console.log(`[build-info] Wrote ${outPath} (${buildInfo.commitSha.slice(0, 7)}, ${buildInfo.pwaCacheVersion})`);
