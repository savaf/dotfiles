import { execSync } from 'node:child_process';
import { mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { runGuards } from './guardrails.js';

const hooksDir = path.join(path.dirname(fileURLToPath(import.meta.url)), '../../../../claude/.claude/hooks');
const cwd = mkdtempSync(path.join(tmpdir(), 'oc-guard-'));
execSync('git init -q -b feat', { cwd });
const opts = { hooksDir, cwd, env: { PATH: process.env.PATH, AI_GUARD_PROTECT_BRANCHES: 'main' } };

let fail = 0;
const check = (label, reason, expected) => {
    const ok = expected ? Boolean(reason) : !reason;
    if (!ok) { fail++; }
    console.log(`${ok ? 'ok  ' : 'FAIL'}  ${label}`);
};
const g = (tool, input) => runGuards(tool, input, opts);
const dotenv = '/p/.' + 'env';

console.log('--- shell destructivo ---');
check('rm -rf', g('shell', { command: 'rm -rf build' }), true);
check('reset --hard', g('shell', { command: 'git reset --hard' }), true);
check('force push', g('shell', { command: 'git push -f origin feat' }), true);
check('git -C . push a main', g('shell', { command: 'git -C . push origin main' }), true);
check('comando inocuo', g('shell', { command: 'git status && ls' }), false);

console.log('--- secretos ---');
check('read dotenv', g('read', { path: dotenv }), true);
check('read normal', g('read', { path: '/p/a.ts' }), false);
check('shell lee clave ssh', g('shell', { command: 'cat ~/.ssh/id_rsa' }), true);
check('write con clave', g('write', { path: 'a.js', content: 'sk-ant-' + 'a'.repeat(30) }), true);
check('edit con clave', g('edit', { path: 'a.js', oldString: 'x', newString: 'AKIA' + 'A'.repeat(16) }), true);
check('write normal', g('write', { path: 'a.js', content: 'hola' }), false);

console.log('--- rama protegida (repo temporal en main) ---');
const mainCwd = mkdtempSync(path.join(tmpdir(), 'oc-guard-main-'));
execSync('git init -q -b main', { cwd: mainCwd });
const onMain = (tool, input) => runGuards(tool, input, { ...opts, cwd: mainCwd });
check('commit directo en main', onMain('shell', { command: 'git commit -m x' }), true);
check('push sin refspec desde main', onMain('shell', { command: 'git push' }), true);
check('push origin main desde feature', g('shell', { command: 'git push origin main' }), true);
check('commit en feature pasa', g('shell', { command: 'git commit -m x' }), false);
check('push de feature pasa', g('shell', { command: 'git push origin feat' }), false);
check('push origin HEAD desde main', onMain('shell', { command: 'git push origin HEAD' }), true);
check('push +feat:main', g('shell', { command: 'git push origin +feat:main' }), true);
check('git -C . push sin refspec', g('shell', { command: 'git -C . push' }), true);
check('push -u origin savaf/x pasa', g('shell', { command: 'git push -u origin savaf/x' }), false);
check('push origin savaf/x pasa', g('shell', { command: 'git push origin savaf/x' }), false);

console.log('--- fallo cerrado ---');
check('hooks ausentes deniegan', runGuards('shell', { command: 'ls' }, { ...opts, hooksDir: '/no/existe' }), true);

console.log(`\n${fail === 0 ? 'TODOS OK' : fail + ' FALLOS'}`);
process.exit(fail ? 1 : 0);
