// Plugin de opencode (v2): ejecuta en execute.before los mismos hooks que Claude Code
// (git-guardrails.mjs y guard-secrets.mjs, con --runtime=opencode) y lanza una excepcion
// cuando uno niega. Solo cubre las llamadas de herramienta; el shell indirecto
// (`bash -c`, `git -C` a otro repo) lo cubre el contenedor, no este plugin.
import { spawnSync } from 'node:child_process';
import os from 'node:os';
import path from 'node:path';

const HOOKS = ['git-guardrails.mjs', 'guard-secrets.mjs'];

// Devuelve el motivo si algun hook niega; undefined si pasa. Falla cerrado: si un hook
// no corre o no responde JSON valido, se deniega.
export const runGuards = (tool, input, { hooksDir, cwd, env } = {}) => {
    const dir = hooksDir || process.env.AI_GUARD_HOOKS_DIR || path.join(os.homedir(), '.claude', 'hooks');
    const hookEnv = { ...(env || process.env) };
    hookEnv.AI_GUARD_PROTECT_BRANCHES ??= 'main,master';
    for (const hook of HOOKS) {
        const res = spawnSync('node', [path.join(dir, hook), '--runtime=opencode'], {
            input: JSON.stringify({ tool, input }),
            cwd: cwd || process.cwd(),
            env: hookEnv,
            encoding: 'utf8',
            timeout: 5000,
        });
        if (res.error || res.status !== 0) {
            return `${hook} did not run (${res.error?.message || `exit ${res.status}`}); denying for safety.`;
        }
        if (res.stdout.trim()) {
            try {
                const out = JSON.parse(res.stdout);
                if (out.decision === 'deny') {
                    return out.reason;
                }
            } catch {
                return `${hook} returned invalid output; denying for safety.`;
            }
        }
    }
};

export default {
    id: 'guardrails',
    async setup(ctx) {
        await ctx.tool.hook('execute.before', (event) => {
            const reason = runGuards(event.tool, event.input);
            if (reason) {
                throw new Error(`guardrails: ${reason}`);
            }
        });
    },
};
