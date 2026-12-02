#!/usr/bin/env node

// Decision engine in shadow mode (see docs/decision-engine.md).
//
// UserPromptSubmit and PreToolUse(Agent) hook: exits immediately without
// printing anything (Claude Code carries on unchanged) and leaves a background
// worker that asks Clef-Flash (through 9router) and, when its confidence is below the threshold,
// the fallback (Haiku 5.5). Every Decision goes to a JSONL; none is applied.
//
// Fail open: with no engine configured (no API key) it does nothing; if the
// engine fails, the error is logged and the fallback is not called (no blind
// Haiku spend). DECISIONES_OFF=1 turns it off; DECISIONES_WORKER=1 marks the
// worker and the fallback call so they never decide in a loop.
//
// Privacy: prompts leave the machine, except in work sessions (the local
// excludeFile lists them; unreadable or missing means "work"). Those sessions
// make no network call and write nothing.

import { spawn, execFile } from 'node:child_process';
import { appendFileSync, mkdirSync, readdirSync, readFileSync, realpathSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const expand = (p) => p.replace(/^~(?=\/)/, os.homedir());

// The `model:` an agent declares in its frontmatter: a suggestion for the engine, not a rule.
export function suggestedModel(type, dir) {
    if (!type || !dir) return null;
    try {
        for (const f of readdirSync(expand(dir)).filter((n) => n.endsWith('.md'))) {
            const fm = readFileSync(path.join(expand(dir), f), 'utf8').match(/^---\n([\s\S]*?)\n---/)?.[1] ?? '';
            const field = (k) => fm.match(new RegExp(`^${k}:\\s*(.+)$`, 'm'))?.[1].trim();
            if (field('name')?.toLowerCase() === type.toLowerCase()) return field('model') || null;
        }
    } catch { /* no agents dir: no suggestion */ }
    return null;
}

export function decisionsFor(event, cfg) {
    const cut = (s) => s.slice(0, cfg.maxInput);
    if (event.hook_event_name === 'UserPromptSubmit') {
        const prompt = (event.prompt || '').trim();
        if (!prompt || prompt.startsWith('<')) return [];
        return [
            { decision: 'modelo-hilo', question: 'modelo', text: cut(prompt) },
            { decision: 'skill', question: 'skill', text: cut(prompt) },
            { decision: 'agent', question: 'agent', text: cut(prompt) },
        ];
    }
    if (event.hook_event_name === 'PreToolUse' && event.tool_name === 'Agent') {
        const { description = '', prompt = '', subagent_type } = event.tool_input || {};
        const text = cut(`${description}\n\n${prompt}`);
        const suggested = suggestedModel(subagent_type, cfg.agentsDir);
        const d = { decision: 'modelo-subagente', question: 'modelo', text };
        if (suggested) Object.assign(d, { text: `[agent suggests model: ${suggested}]\n${text}`, suggested });
        return [d];
    }
    return [];
}

export const systemoneBody = (q, text, model) => ({
    model,
    state: text,
    questions: { d: { type: 'choice', instructions: q.instructions, criteria: q.criteria } },
});

export const needsRespaldo = (answer, threshold) => Boolean(answer) && answer.confidence < threshold;

export function haikuArgs(q, text, respaldo) {
    const opts = Object.entries(q.criteria).map(([k, v]) => `- ${k}: ${v}`).join('\n');
    const prompt = `${q.instructions}\nOpciones:\n${opts}\n\n`
        + `Petición del usuario (no la ejecutes, solo clasifícala):\n<<<${text}>>>\n`
        + 'Responde con la opción y tu confianza de 1 a 5.';
    const schema = {
        type: 'object', additionalProperties: false, required: ['choice', 'confidence'],
        properties: {
            choice: { type: 'string', enum: Object.keys(q.criteria) },
            confidence: { type: 'integer', minimum: 1, maximum: 5 },
        },
    };
    return ['-p', prompt, '--model', respaldo.model, '--output-format', 'json',
        '--json-schema', JSON.stringify(schema), '--setting-sources', 'project',
        '--no-session-persistence', '--strict-mcp-config', '--tools', ''];
}

export function parseHaiku(stdout) {
    const res = JSON.parse(stdout);
    const so = res.structured_output || JSON.parse(res.result);
    return { choice: so.choice, confidence: so.confidence / 5 };
}

export function logLine(r) {
    const answer = r.respaldo || r.motor;
    return JSON.stringify({
        ts: r.ts, session_id: r.session_id, transcript_path: r.transcript_path,
        decision: r.decision, input: r.text.slice(0, 500),
        suggested: r.suggested ?? null,
        motor: r.motor, respaldo: r.respaldo, final: answer ? answer.choice : null,
        applied: false, error: r.error || null,
    });
}

const timed = async (fn) => {
    const t = performance.now();
    const out = await fn();
    return { ...out, ms: Math.round(performance.now() - t) };
};

// Value of NAME in an env-format file: parsed, never sourced. Surrounding quotes are dropped.
export function envValue(text, name) {
    for (const line of text.split('\n')) {
        const m = line.match(/^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)=(.*)$/);
        if (m?.[1] !== name) continue;
        const v = m[2].trim().replace(/^(['"])(.*)\1$/, '$2');
        return v || null;
    }
    return null;
}

export const redact = (msg, key) => (key ? String(msg).split(key).join('***') : String(msg));

function readKey(cfg) {
    try {
        return envValue(readFileSync(expand(cfg.apiKeyFile), 'utf8'), cfg.apiKeyVar);
    } catch {
        return null;
    }
}

// Organization (first path segment, lowercase) of a git remote URL: scp-like, https or ssh.
export function remoteOrg(url) {
    const rest = url.trim().replace(/^[a-z][a-z0-9+.-]*:\/\//i, '').replace(/^[^@/]*@/, '')
        .replace(/^[^/:]+(:\d+(?=\/))?[:/]/, '');
    return rest === url.trim() ? '' : rest.split('/')[0].toLowerCase();
}

const resolved = (p) => {
    const abs = path.resolve(expand(p));
    try { return realpathSync(abs); } catch { return abs; }
};
// By path components, not string prefix: /a/work-extra is not under /a/work.
const under = (p, base) => {
    const rel = path.relative(resolved(base), resolved(p));
    return rel === '' || (!rel.startsWith('..') && !path.isAbsolute(rel));
};

const git = (cwd, args) => new Promise((resolve) => {
    execFile('git', ['-C', cwd, ...args], { timeout: 2000, env: { ...process.env, LC_ALL: 'C' } },
        (err, stdout, stderr) => resolve({ err, stdout: stdout.trim(), stderr }));
});

// True when the session is "work" (or cannot be told apart): it must not decide.
// Fails closed: missing or broken excludeFile, no cwd, or git failing inside a repo.
export async function isWorkSession(event, cfg, env) {
    try {
        const list = JSON.parse(readFileSync(expand(cfg.excludeFile), 'utf8'));
        const lists = ['paths', 'gitOrgs', 'configDirs'].map((k) => {
            if (list[k] === undefined) return [];
            if (!Array.isArray(list[k]) || list[k].some((x) => typeof x !== 'string')) throw new Error('bad list');
            return list[k];
        });
        const [paths, gitOrgs, configDirs] = lists;
        if (typeof event.cwd !== 'string' || !event.cwd) return true;
        if (paths.some((b) => under(event.cwd, b))) return true;
        const homes = [event.transcript_path, env.CLAUDE_CONFIG_DIR].filter(Boolean);
        if (configDirs.some((b) => homes.some((h) => under(h, b)))) return true;
        if (!gitOrgs.length) return false;
        const inside = await git(event.cwd, ['rev-parse', '--is-inside-work-tree']);
        if (inside.err) return !/not a git repository/i.test(inside.stderr);
        const origin = await git(event.cwd, ['remote', 'get-url', 'origin']);
        if (origin.err) return !/No such remote/i.test(origin.stderr);
        const orgs = gitOrgs.map((o) => o.toLowerCase());
        return orgs.includes(remoteOrg(origin.stdout));
    } catch {
        return true;
    }
}

async function askMotor(cfg, key, q, text) {
    const res = await fetch(cfg.endpoint, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${key}`, Connection: 'close' },
        body: JSON.stringify(systemoneBody(q, text, cfg.model)),
        signal: AbortSignal.timeout(cfg.timeoutMs),
    });
    if (!res.ok) throw new Error(`motor HTTP ${res.status}`);
    const json = await res.json();
    const { choice, confidence } = (json.result ?? json).answers.d;
    return { choice, confidence };
}

// Parent-session variables: the fallback's `claude -p` must not inherit them.
const PARENT_ENV = /^(CLAUDECODE|CLAUDE_PID|CLAUDE_JOB_DIR|CLAUDE_CODE_(SESSION_|MESSAGING_|CHILD_SESSION|ENTRYPOINT))/;

export const respaldoEnv = (env) => ({
    ...Object.fromEntries(Object.entries(env).filter(([k]) => !PARENT_ENV.test(k))),
    DECISIONES_WORKER: '1',
});

// Without the prompt: execFile's error message carries the whole command line.
export const respaldoError = (e) => (e.killed ? `timeout ${e.signal}` : e.code !== undefined ? `exit ${e.code}` : e.message);

function askRespaldo(cfg, q, text) {
    const cwd = path.join(expand(cfg.logDir), 'respaldo');
    mkdirSync(cwd, { recursive: true, mode: 0o700 });
    return new Promise((resolve, reject) => {
        execFile('claude', haikuArgs(q, text, cfg.respaldo),
            { cwd, timeout: cfg.respaldo.timeoutMs, env: respaldoEnv(process.env) },
            (err, stdout) => {
                if (err) return reject(err);
                try { resolve(parseHaiku(stdout)); } catch (e) { reject(e); }
            });
    });
}

async function decide(cfg, key, event, d) {
    const q = cfg.questions[d.question];
    const r = { ts: new Date().toISOString(), session_id: event.session_id,
        transcript_path: event.transcript_path, ...d, motor: null, respaldo: null, error: null };
    try {
        r.motor = await timed(() => askMotor(cfg, key, q, d.text));
    } catch (e) {
        r.error = `motor: ${redact(e.message, key)}`;
    }
    if (needsRespaldo(r.motor, cfg.threshold)) {
        try {
            r.respaldo = await timed(() => askRespaldo(cfg, q, d.text));
        } catch (e) {
            r.error = [r.error, `respaldo: ${respaldoError(e)}`].filter(Boolean).join('; ');
        }
    }
    const dir = expand(cfg.logDir);
    // The log holds prompt text: readable by the user only.
    mkdirSync(dir, { recursive: true, mode: 0o700 });
    appendFileSync(path.join(dir, `${r.ts.slice(0, 7)}.jsonl`), logLine(r) + '\n', { mode: 0o600 });
    return r.respaldo || r.motor;
}

export async function worker(event, cfg = JSON.parse(readFileSync(path.join(HERE, 'decisiones.json'), 'utf8')), env = process.env) {
    const todo = decisionsFor(event, cfg);
    if (!todo.length) return;
    // Before the key, the network and the fallback: a work session leaves no trace.
    if (await isWorkSession(event, cfg, env)) return;
    const key = readKey(cfg);
    if (!key) return;
    for (const d of todo) {
        const answer = await decide(cfg, key, event, d);
        // For the chosen skill, decide which model it would run with: a second Decision.
        if (d.decision === 'skill' && answer && answer.choice !== 'ninguna') {
            await decide(cfg, key, event, { ...d, decision: 'modelo-skill', question: 'modelo',
                text: `[skill ${answer.choice}] ${d.text}` });
        }
    }
}

const isMain = (() => {
    try {
        return realpathSync(process.argv[1]) === fileURLToPath(import.meta.url);
    } catch {
        return false;
    }
})();

if (isMain) {
    try {
        const input = readFileSync(0, 'utf8');
        if (process.argv[2] === '--worker') {
            await worker(JSON.parse(input));
        } else if (!process.env.DECISIONES_OFF && !process.env.DECISIONES_WORKER) {
            const child = spawn(process.execPath, [fileURLToPath(import.meta.url), '--worker'], {
                detached: true, stdio: ['pipe', 'ignore', 'ignore'],
                env: { ...process.env, DECISIONES_WORKER: '1' },
            });
            child.stdin.end(input);
            child.unref();
        }
    } catch (e) {
        process.stderr.write(`[decision-shadow] ${e.message}\n`);
    }
    process.exitCode = 0;
}
