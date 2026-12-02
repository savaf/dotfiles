import {
    decisionsFor,
    envValue,
    haikuArgs,
    isWorkSession,
    logLine,
    needsRespaldo,
    parseHaiku,
    redact,
    remoteOrg,
    respaldoEnv,
    respaldoError,
    suggestedModel,
    systemoneBody,
    worker,
} from './decision-shadow.mjs';
import { execFileSync } from 'node:child_process';
import http from 'node:http';
import { chmodSync, existsSync, mkdtempSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';

let fail = 0;
const check = (label, actual, expected) => {
    const ok = JSON.stringify(actual) === JSON.stringify(expected);
    if (!ok) { fail++; console.log(`      got ${JSON.stringify(actual)}`); }
    console.log(`${ok ? 'ok  ' : 'FAIL'}  ${label}`);
};

const cfg = {
    maxInput: 10,
    threshold: 0.6,
    respaldo: { model: 'claude-haiku-5-5' },
    questions: {
        modelo: { instructions: '¿Modelo?', criteria: { haiku: 'h', opus: 'o', ninguna: 'n' } },
        skill: { instructions: '¿Skill?', criteria: { tdd: 't', ninguna: 'n' } },
    },
};

console.log('--- qué se decide ---');
check('user prompt: thread, skill and agent',
    decisionsFor({ hook_event_name: 'UserPromptSubmit', prompt: 'arregla x' }, cfg).map((d) => d.decision),
    ['modelo-hilo', 'skill', 'agent']);
const agents = mkdtempSync(path.join(os.tmpdir(), 'agents-'));
writeFileSync(path.join(agents, 'builder.md'), '---\nname: builder\nmodel: sonnet\n---\nbody');
writeFileSync(path.join(agents, 'nomodel.md'), '---\nname: Nomodel\ntools: Read\n---\nbody');
check('suggestion: the model from the agent frontmatter', suggestedModel('builder', agents), 'sonnet');
check('suggestion: the name is case-insensitive', suggestedModel('BUILDER', agents), 'sonnet');
check('suggestion: agent without a model', suggestedModel('nomodel', agents), null);
check('suggestion: unknown agent or missing dir', [suggestedModel('x', agents), suggestedModel('builder', '/no/existe')], [null, null]);
check('subagent with a suggestion: it goes in the text and in the Decision',
    decisionsFor({ hook_event_name: 'PreToolUse', tool_name: 'Agent', tool_input: { description: 'a', prompt: 'b', subagent_type: 'builder' } }, { ...cfg, agentsDir: agents }),
    [{ decision: 'modelo-subagente', question: 'modelo', text: '[agent suggests model: sonnet]\na\n\nb', suggested: 'sonnet' }]);
check('lanzar un agente: modelo del subagente',
    decisionsFor({ hook_event_name: 'PreToolUse', tool_name: 'Agent', tool_input: { description: 'busca', prompt: 'todo' } }, cfg),
    [{ decision: 'modelo-subagente', question: 'modelo', text: 'busca\n\ntod' }]);
check('notificaciones y comandos internos no se deciden',
    decisionsFor({ hook_event_name: 'UserPromptSubmit', prompt: '<task-notification>x' }, cfg), []);
check('prompt vacío no se decide',
    decisionsFor({ hook_event_name: 'UserPromptSubmit', prompt: '   ' }, cfg), []);
check('otra tool no se decide',
    decisionsFor({ hook_event_name: 'PreToolUse', tool_name: 'Bash', tool_input: {} }, cfg), []);
check('el texto se recorta a maxInput',
    decisionsFor({ hook_event_name: 'UserPromptSubmit', prompt: '0123456789abc' }, cfg)[0].text, '0123456789');

console.log('\n--- contrato con el Motor ---');
check('cuerpo de /v1/systemone',
    systemoneBody(cfg.questions.skill, 'hola', 'cf/@cf/acme/clef-flash'),
    { model: 'cf/@cf/acme/clef-flash', state: 'hola', questions: { d: { type: 'choice', instructions: '¿Skill?', criteria: { tdd: 't', ninguna: 'n' } } } });
check('confianza bajo el umbral pide Respaldo', needsRespaldo({ choice: 'tdd', confidence: 0.59 }, 0.6), true);
check('confianza en el umbral no pide Respaldo', needsRespaldo({ choice: 'tdd', confidence: 0.6 }, 0.6), false);
check('Motor caído: Fallo abierto, sin Respaldo', needsRespaldo(null, 0.6), false);

console.log('\n--- Respaldo (Haiku) ---');
const args = haikuArgs(cfg.questions.skill, 'hola', cfg.respaldo);
check('usa el modelo del Respaldo', args[args.indexOf('--model') + 1], 'claude-haiku-5-5');
check('no carga settings de usuario (evita recursión)', args[args.indexOf('--setting-sources') + 1], 'project');
check('el enum del schema son las opciones',
    JSON.parse(args[args.indexOf('--json-schema') + 1]).properties.choice.enum, ['tdd', 'ninguna']);
check('parsea structured_output y normaliza la confianza',
    parseHaiku('{"structured_output":{"choice":"tdd","confidence":4}}'), { choice: 'tdd', confidence: 0.8 });

check('Haiku sin tools ni MCP', args.slice(-3), ['--strict-mcp-config', '--tools', '']);
const env = respaldoEnv({ PATH: '/bin', CLAUDE_CONFIG_DIR: '/c', CLAUDECODE: '1', CLAUDE_CODE_SESSION_ID: 's', CLAUDE_CODE_MESSAGING_TOKEN: 't' });
check('no hereda la sesión padre, conserva el perfil', env, { PATH: '/bin', CLAUDE_CONFIG_DIR: '/c', DECISIONES_WORKER: '1' });
check('el error del Respaldo no incluye el prompt', respaldoError({ code: 1, message: 'Command failed: claude -p secreto' }), 'exit 1');
check('timeout del Respaldo', respaldoError({ killed: true, signal: 'SIGTERM', message: 'claude -p secreto' }), 'timeout SIGTERM');

console.log('\n--- registro ---');
const line = JSON.parse(logLine({
    ts: 't', session_id: 's', transcript_path: 'p', decision: 'skill', text: 'x'.repeat(600),
    motor: { choice: 'tdd', confidence: 0.4, ms: 80 }, respaldo: { choice: 'ninguna', confidence: 1, ms: 3000 }, error: null,
}));
check('final = Respaldo cuando lo hubo', line.final, 'ninguna');
check('nunca aplicado en sombra', line.applied, false);
check('input recortado a 500', line.input.length, 500);
check('final = Motor sin Respaldo',
    JSON.parse(logLine({ decision: 'skill', text: 'x', motor: { choice: 'tdd', confidence: 0.9 }, respaldo: null })).final, 'tdd');
check('final null si nadie respondió',
    JSON.parse(logLine({ decision: 'skill', text: 'x', motor: null, respaldo: null, error: 'down' })).final, null);

console.log('\n--- configuración ---');
const real = JSON.parse(readFileSync(new URL('./decisiones.json', import.meta.url), 'utf8'));
check('endpoint y modelo de 9router', [real.endpoint, real.model],
    ['https://9router.savaf.cloud/v1/systemone', 'cf/@cf/cloudflare/clef-flash']);
check('clave y lista de exclusión fuera del repo', [real.apiKeyFile, real.apiKeyVar, real.excludeFile],
    ['~/.config/9router.env', 'ANTHROPIC_AUTH_TOKEN', '~/.config/decisiones/excluir.json']);
const options = Object.values(real.questions).flatMap((q) => Object.keys(q.criteria));
check('27 opciones', options.length, 27);
check('las opciones son válidas para Clef', options.filter((o) => !/^[A-Za-z0-9_-]+$/.test(o)), []);

console.log('\n--- clave y organización ---');
check('env: sin comillas', envValue('A=1\nANTHROPIC_AUTH_TOKEN=abc\nB=2', 'ANTHROPIC_AUTH_TOKEN'), 'abc');
check('env: comillas simples', envValue("ANTHROPIC_AUTH_TOKEN='abc'", 'ANTHROPIC_AUTH_TOKEN'), 'abc');
check('env: comillas dobles', envValue('ANTHROPIC_AUTH_TOKEN="abc"', 'ANTHROPIC_AUTH_TOKEN'), 'abc');
check('env: export', envValue('export ANTHROPIC_AUTH_TOKEN=abc', 'ANTHROPIC_AUTH_TOKEN'), 'abc');
check('env: no ejecuta nada', envValue('ANTHROPIC_AUTH_TOKEN=$(touch /tmp/x)', 'ANTHROPIC_AUTH_TOKEN'), '$(touch /tmp/x)');
check('env: otra variable o vacía', [envValue('OTHER=1', 'ANTHROPIC_AUTH_TOKEN'), envValue('ANTHROPIC_AUTH_TOKEN=', 'ANTHROPIC_AUTH_TOKEN')], [null, null]);
check('redact quita la clave', redact('fallo con KEY123 dentro', 'KEY123'), 'fallo con *** dentro');
for (const u of ['git@host.test:Acme-Corp/repo.git', 'https://host.test/acme-corp/repo', 'https://user@host.test/ACME-CORP/repo.git',
    'ssh://git@host.test:2222/acme-corp/repo.git', 'git@host.test:acme-corp/repo']) {
    check(`org de ${u}`, remoteOrg(u), 'acme-corp');
}
check('remoto sin org', [remoteOrg('/srv/repo.git'), remoteOrg('')], ['', '']);

console.log('\n--- worker contra 9router falso ---');
const SENTINEL = 'sentinel-key-4f9a2c';
const seen = { n: 0, authOk: 0, models: [] };
const mode = { v: 'wrapped', conf: 0.9 };
const server = http.createServer((req, res) => {
    let body = '';
    req.on('data', (c) => { body += c; });
    req.on('end', () => {
        seen.n++;
        if (req.headers.authorization === `Bearer ${SENTINEL}`) seen.authOk++;
        else { res.writeHead(401).end('{}'); return; }
        seen.models.push(JSON.parse(body).model);
        if (mode.v === 'error') { res.writeHead(500).end('{}'); return; }
        const answers = { d: { choice: 'ninguna', confidence: mode.conf } };
        res.writeHead(200, { 'Content-Type': 'application/json' })
            .end(JSON.stringify(mode.v === 'plain' ? { answers } : { result: { answers } }));
    });
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const port = server.address().port;

const mk = (over = {}) => {
    const dir = mkdtempSync(path.join(os.tmpdir(), 'ds-'));
    writeFileSync(path.join(dir, '9router.env'), `OTHER=1\nANTHROPIC_AUTH_TOKEN='${SENTINEL}'\n`);
    writeFileSync(path.join(dir, 'excluir.json'), JSON.stringify({ paths: [], gitOrgs: [], configDirs: [] }));
    return {
        dir, ...cfg, maxInput: 1000, timeoutMs: 2000,
        endpoint: `http://127.0.0.1:${port}/v1/systemone`, model: 'cf/@cf/acme/clef-flash',
        apiKeyFile: path.join(dir, '9router.env'), apiKeyVar: 'ANTHROPIC_AUTH_TOKEN',
        excludeFile: path.join(dir, 'excluir.json'), logDir: path.join(dir, 'log'),
        questions: { ...cfg.questions, agent: cfg.questions.skill },
        respaldo: { model: 'claude-haiku-5-5', timeoutMs: 5000 }, ...over,
    };
};
const setExclude = (c, o) => writeFileSync(c.excludeFile, typeof o === 'string' ? o : JSON.stringify(o));
const ev = (cwd, extra = {}) => ({ hook_event_name: 'UserPromptSubmit', prompt: 'hola', session_id: 's', cwd, ...extra });
const logText = (c) => (existsSync(c.logDir) ? readdirSync(c.logDir).filter((f) => f.endsWith('.jsonl'))
    .map((f) => readFileSync(path.join(c.logDir, f), 'utf8')).join('') : '');
const run = async (c, event, env = process.env) => {
    const before = seen.n;
    let out = '';
    const o = process.stdout.write, e = process.stderr.write;
    process.stdout.write = (x) => { out += x; return true; };
    process.stderr.write = (x) => { out += x; return true; };
    try { await worker(event, c, env); } catch (err) { out += `THROW ${err.message}`; } finally { process.stdout.write = o; process.stderr.write = e; }
    return { calls: seen.n - before, log: logText(c), out };
};
const silentNone = (label, r) => check(label, [r.calls, r.log, r.out], [0, '', '']);

let c = mk();
let r = await run(c, ev('/tmp/x/play'));
check('decisión normal: 3 llamadas y 3 líneas de log', [r.calls, r.log.trim().split('\n').length, r.out], [3, 3, '']);
check('usa el modelo de la configuración y la clave del env', [seen.models.at(-1), seen.authOk > 0], ['cf/@cf/acme/clef-flash', true]);
check('el log no contiene la clave', r.log.includes(SENTINEL), false);
check('el log registra la decisión', JSON.parse(r.log.split('\n')[0]).final, 'ninguna');

mode.v = 'plain';
r = await run(mk(), ev('/tmp/x/play'));
check('respuesta sin envoltorio también sirve', r.calls, 3);
mode.v = 'wrapped';

console.log('\n--- sesiones de trabajo ---');
c = mk(); setExclude(c, { paths: ['/tmp/x/work'], gitOrgs: [], configDirs: [] });
silentNone('ruta: sesión de trabajo no decide', await run(c, ev('/tmp/x/work')));
silentNone('ruta: subdirectorio', await run(c, ev('/tmp/x/work/sub/deep')));
silentNone('ruta: normaliza ..', await run(c, ev('/tmp/x/work/sub/../a')));
check('ruta: work-extra no coincide por prefijo de cadena', (await run(c, ev('/tmp/x/work-extra'))).calls, 3);
const home = mkdtempSync(path.join(os.tmpdir(), 'home-'));
const oldHome = process.env.HOME;
process.env.HOME = home;
c = mk(); setExclude(c, { paths: ['~/work'] });
silentNone('ruta: expande ~', await run(c, ev(path.join(home, 'work', 'a'))));
process.env.HOME = oldHome;

const repo = (url) => {
    const d = mkdtempSync(path.join(os.tmpdir(), 'repo-'));
    execFileSync('git', ['init', '-q', d]);
    if (url) execFileSync('git', ['-C', d, 'remote', 'add', 'origin', url]);
    return d;
};
c = mk(); setExclude(c, { paths: [], gitOrgs: ['Acme-Corp'], configDirs: [] });
for (const u of ['git@host.test:acme-corp/repo.git', 'https://host.test/ACME-CORP/repo', 'https://host.test/acme-corp/repo.git']) {
    silentNone(`origen ${u}: sesión de trabajo`, await run(c, ev(repo(u))));
}
check('origen de otra org (acme-corp-two) decide', (await run(c, ev(repo('git@host.test:acme-corp-two/repo.git')))).calls, 3);
check('repo sin origin decide', (await run(c, ev(repo(null)))).calls, 3);
check('cwd que no es repo decide', (await run(c, ev(mkdtempSync(path.join(os.tmpdir(), 'plain-'))))).calls, 3);

c = mk(); setExclude(c, { paths: [], gitOrgs: [], configDirs: ['/tmp/x/acct'] });
silentNone('cuenta: transcript_path bajo configDirs', await run(c, ev('/tmp/x/play', { transcript_path: '/tmp/x/acct/projects/a.jsonl' })));
silentNone('cuenta: CLAUDE_CONFIG_DIR bajo configDirs', await run(c, ev('/tmp/x/play'), { ...process.env, CLAUDE_CONFIG_DIR: '/tmp/x/acct' }));
check('cuenta: acct-extra no coincide', (await run(c, ev('/tmp/x/play', { transcript_path: '/tmp/x/acct-extra/a.jsonl' }), { ...process.env, CLAUDE_CONFIG_DIR: '' })).calls, 3);

console.log('\n--- falla cerrado ---');
c = mk(); setExclude(c, { paths: ['/tmp/x/work'] });
silentNone('sin cwd: no decide', await run(c, ev(undefined)));
c = mk(); setExclude(c, '{rota');
silentNone('excluir.json roto: no decide', await run(c, ev('/tmp/x/play')));
c = mk(); setExclude(c, { paths: 'no-es-lista' });
silentNone('excluir.json con tipos erróneos: no decide', await run(c, ev('/tmp/x/play')));
c = mk(); c.excludeFile = path.join(c.dir, 'no-existe.json');
silentNone('sin excluir.json: no decide', await run(c, ev('/tmp/x/play')));
c = mk(); setExclude(c, { gitOrgs: ['acme-corp'] });
const broken = repo('git@host.test:other/repo.git');
writeFileSync(path.join(broken, '.git', 'config'), '[remote "origin\n garbage');
silentNone('git falla dentro de un repo: no decide', await run(c, ev(broken)));
check('isWorkSession: falla cerrado sin archivo', await isWorkSession(ev('/tmp/x/play'), { excludeFile: '/no/existe' }, {}), true);

console.log('\n--- clave ---');
c = mk(); c.apiKeyFile = path.join(c.dir, 'no-existe.env');
silentNone('sin archivo de clave: no hace nada', await run(c, ev('/tmp/x/play')));
c = mk(); writeFileSync(c.apiKeyFile, 'OTHER=1\n');
silentNone('sin la variable: no hace nada', await run(c, ev('/tmp/x/play')));
mode.v = 'error';
c = mk(); r = await run(c, ev('/tmp/x/play'));
check('error HTTP registrado sin la clave', [JSON.parse(r.log.split('\n')[0]).error, r.log.includes(SENTINEL), r.out], ['motor: motor HTTP 500', false, '']);
mode.v = 'wrapped';
c = mk({ endpoint: 'http://127.0.0.1:1/v1/systemone' }); r = await run(c, ev('/tmp/x/play'));
check('servidor caído: error en el log, sin la clave ni salida', [JSON.parse(r.log.split('\n')[0]).error.startsWith('motor: '), r.log.includes(SENTINEL), r.out], [true, false, '']);

console.log('\n--- el Respaldo no recibe sesiones de trabajo ---');
const bin = mkdtempSync(path.join(os.tmpdir(), 'bin-'));
const marker = path.join(bin, 'llamado');
writeFileSync(path.join(bin, 'claude'), `#!/bin/sh\ntouch ${marker}\necho '{}'\n`);
chmodSync(path.join(bin, 'claude'), 0o755);
const oldPath = process.env.PATH;
process.env.PATH = `${bin}:${oldPath}`;
mode.conf = 0.2;
c = mk(); setExclude(c, { paths: ['/tmp/x/work'] });
silentNone('confianza baja en sesión de trabajo', await run(c, ev('/tmp/x/work')));
check('Haiku no se lanzó', existsSync(marker), false);
await run(c, ev('/tmp/x/play'));
check('control: fuera de trabajo sí se lanza', existsSync(marker), true);
process.env.PATH = oldPath;
mode.conf = 0.9;
server.close();

console.log(fail ? `\n${fail} FAIL` : '\ntodo ok');
process.exit(fail ? 1 : 0);
