import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { checkDestructive, deny, evaluate, parseRuntime } from './git-guardrails.mjs';

let fail = 0;
const check = (label, actual, expected) => {
    const ok = expected ? Boolean(actual) : !actual;
    if (!ok) { fail++; }
    console.log(`${ok ? 'ok  ' : 'FAIL'}  ${label}`);
};
const denies = (label, cmd, env) => check(label, checkDestructive(cmd, env), true);
const allows = (label, cmd, env) => check(label, checkDestructive(cmd, env), false);

console.log('--- SAFETY: deben denegar ---');
denies('rm -rf', 'rm -rf build');
denies('rm -r -f separados', 'rm -r -f build');
denies('reset --hard', 'git reset --hard HEAD~1');
denies('clean -fd', 'git clean -fd');
denies('force push main', 'git push --force-with-lease origin main');
denies('push -f sin lease', 'git push -f origin feature');
denies('force push +main', 'git push origin +main');
denies('branch -D', 'git branch -D feature');
denies('reflog expire', 'git reflog expire --expire=now --all');
denies('checkout .', 'git checkout .');
denies('restore .', 'git restore .');
denies('destructivo en 2o segmento', 'npm test && rm -rf dist');

console.log('\n--- FALSOS POSITIVOS: deben pasar ---');
allows('rm -r con [ -f ] en heredoc', 'cat > f <<EOF\n[ -f "$x" ] || exit 0\nEOF\nrm -r /tmp/dir');
allows('rm sin flags', 'rm /tmp/uno.txt');
allows('rm -r solo', 'rm -r /tmp/dir');
allows('grep -rf en linea distinta a rm', 'grep -rf patrones.txt src/\nrm archivo.txt');
allows('push a rama normal con lease', 'git push --force-with-lease origin mi-rama');
allows('reset suave', 'git reset HEAD~1');
allows('checkout de archivo', 'git checkout -- src/app.ts');
allows('comandos inocuos', 'git status && npm test');
allows('branch -d normal', 'git branch -d feature');

console.log('\n--- POLICY: off por defecto, on con AI_GUARD_ENABLE ---');
allows('git add -A off', 'git add -A', {});
denies('git add -A on', 'git add -A', { AI_GUARD_ENABLE: 'git-add-all' });
denies('policy all', 'git commit --amend', { AI_GUARD_ENABLE: 'all' });
allows('amend off', 'git commit --amend', {});

console.log('\n--- AI_GUARD_DISABLE ---');
allows('rm-rf desactivada', 'rm -rf x', { AI_GUARD_DISABLE: 'rm-rf' });
denies('otra sigue activa', 'git reset --hard', { AI_GUARD_DISABLE: 'rm-rf' });

console.log('\n--- rama protegida ---');
check('commit en main sin env', evaluate('git commit -m x', 'main', {}), false);
check('commit en main con env', evaluate('git commit -m x', 'main', { AI_GUARD_PROTECT_BRANCHES: 'main' }), true);
check('commit en feature con env', evaluate('git commit -m x', 'feat', { AI_GUARD_PROTECT_BRANCHES: 'main' }), false);
check('git -C otro repo permitido', evaluate('git -C ../otro commit -m x', 'main', { AI_GUARD_PROTECT_BRANCHES: 'main' }), false);
check('comando vacio deniega', evaluate('', null, {}), true);

console.log('\n--- push a rama protegida (Conuco) ---');
const prot = { AI_GUARD_PROTECT_BRANCHES: 'main' };
check('push origin main', evaluate('git push origin main', 'feat', prot), true);
check('push HEAD:main', evaluate('git push origin HEAD:main', 'feat', prot), true);
check('push refs/heads/main', evaluate('git push origin feat:refs/heads/main', 'feat', prot), true);
check('push sin refspec desde main', evaluate('git push', 'main', prot), true);
check('push -u origin desde main', evaluate('git push -u origin', 'main', prot), true);
check('push en 2o segmento', evaluate('npm test && git push origin main', 'feat', prot), true);
check('push de rama de feature', evaluate('git push -u origin feat/x', 'feat/x', prot), false);
check('push sin refspec desde feature', evaluate('git push', 'feat/x', prot), false);
check('rama que contiene main en el nombre', evaluate('git push origin main-fix', 'main-fix', prot), false);
check('push a main sin env', evaluate('git push origin main', 'feat', {}), false);
check('git -C otro repo push a main', evaluate('git -C ../otro push origin main', 'feat', prot), true);
check('git -C otro repo push de feature', evaluate('git -C ../otro push origin feat/x', 'main', prot), false);
check('git -C otro repo sin refspec', evaluate('git -C ../otro push', 'main', prot), true);
check('git -C otro repo push -u sin refspec', evaluate('git -C ../otro push -u origin', 'feat', prot), true);
check('push origin HEAD desde main', evaluate('git push origin HEAD', 'main', prot), true);
check('push -u origin HEAD desde main', evaluate('git push -u origin HEAD', 'main', prot), true);
check('push +main', evaluate('git push origin +main', 'feat', prot), true);
check('push +feat:main', evaluate('git push origin +feat:main', 'feat', prot), true);
check('push --all', evaluate('git push --all origin', 'feat', prot), true);
check('push --mirror', evaluate('git push --mirror', 'feat', prot), true);
check('push varias refs', evaluate('git push origin feat main', 'feat', prot), true);
check('push origin HEAD desde feature', evaluate('git push origin HEAD', 'feat/x', prot), false);
check('push -u origin savaf/x', evaluate('git push -u origin savaf/x', 'savaf/x', prot), false);
check('push --set-upstream origin savaf/x', evaluate('git push --set-upstream origin savaf/x', 'savaf/x', prot), false);
check('push --force-with-lease a feature', evaluate('git push --force-with-lease origin savaf/x', 'savaf/x', prot), false);
check('push --tags', evaluate('git push --tags', 'feat', prot), false);
check('push --all sin ramas protegidas', evaluate('git push --all origin', 'feat', {}), false);

console.log('\n--- runtime opencode ---');
check('parseRuntime opencode', parseRuntime(['--runtime=opencode']) === 'opencode', true);
check('deny opencode es {decision,reason}', JSON.parse(deny('x', 'opencode')).decision === 'deny', true);

const bad = spawnSync('node', [fileURLToPath(new URL('./git-guardrails.mjs', import.meta.url)), '--runtime=opencode'], { input: 'no json', encoding: 'utf8' });
check('opencode: entrada invalida deniega', bad.stdout.includes('"decision":"deny"'), true);
check('opencode: entrada invalida sale != 0', bad.status !== 0, true);

console.log(`\n${fail === 0 ? 'TODOS OK' : fail + ' FALLOS'}`);
process.exit(fail ? 1 : 0);
