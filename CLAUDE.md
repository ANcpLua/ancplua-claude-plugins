<!--
  CLAUDE.md is the canonical, hand-maintained guide for this repo.
  .cursor/rules/project-config.mdc and .windsurf/rules/project-config.md are
  hand-maintained COPIES — keep them in sync by hand on every change.
  .github/copilot-instructions.md is a SEPARATE hand-maintained doc, not a copy.
-->

# ancplua-claude-plugins

A Claude Code **plugin marketplace** — a git repo that distributes plugins
(commands, agents, skills, hooks, MCP servers) through a `marketplace.json`
manifest. Claude Code only — no other CLI mirrors, no non-Claude models. The
plugin inventory and install steps live in [`README.md`](README.md); this file
is the **contributor / dev guide**.

## Repo structure

```
.claude-plugin/marketplace.json   # Claude Code marketplace manifest (lists every plugin)
plugins/<name>/                   # one directory per plugin (17 today)
.github/workflows/ci.yml          # JSON + manifest validation, ShellCheck, hook behaviour — the only gate
tests/hooks/                      # race-test.sh + expected.txt: three guard hooks, small and ~470 KB inputs
automation/                       # cron cleanup runner — IGNORE for dev (see automation/policy.md)
README.md                         # user-facing: what each plugin does + how to install
```

## Plugin layout

Each plugin under `plugins/<name>/`:

```
.claude-plugin/plugin.json   # required: name, version, description
commands/  agents/  skills/  hooks/   # all optional
README.md                    # per-plugin docs
```

**Manifest path rule:** component/source paths in `plugin.json` and
`marketplace.json` must start with `./` (agent paths also end in `.md`). A bare
path fails recent CLIs with `<field>: Invalid input`.

## Adding or changing a plugin

1. Create/edit `plugins/<name>/` with a valid `.claude-plugin/plugin.json`.
2. Register it in `.claude-plugin/marketplace.json`. Each entry needs `name`,
   `source` (`./plugins/<name>`), `description`.
3. **Bump the plugin's `version`** on any behavioral change (see next section).
4. Validate, commit to `main`, and push at once (no PR required since 2026-12-05; as of 2026-12-07 GitHub branch protection on `main` blocks force-pushes and deletions, with `enforce_admins: false` and no required PR reviews).

## Version bumps reach the cache; edits don't

Installed plugins run from `~/.claude/plugins/cache/<marketplace>/<plugin>/<version>/`,
pinned to the installed commit — **not** from this working tree. `/plugin update`
re-syncs the cache **only when the version string changes**; on an equal version it
reports *"already at the latest"* and keeps running the old code. A fix committed
**without a version bump never reaches the running plugin.**

| Rule | Why |
|------|-----|
| Bump `plugin.json` `version` (+ matching `marketplace.json` entries) on any change under `hooks/ scripts/ agents/ commands/ skills/` | The version string is the sole update signal. |
| After it lands: `make release PLUGIN=<name>` does bump, commit, push, marketplace refresh and plugin update in one step; then restart Claude Code | Hooks load only at session start. |
| To see what actually runs: `diff -rq` / `md5` the cache install vs the source | Editing the repo proves nothing about the executing copy. |
| Don't hand-patch the cache as the fix | It's a managed artifact the next reinstall clobbers. Durable = bump + publish. |

**Hook-symptom triage:** `Not logged in · Please run /login` is **session auth**
(run `/login`), never a hook. "haiku" errors come only from `type: prompt` hooks or
the background model — a `type: command` hook (plain bash/python, no model call)
cannot produce one.

## Validate

CI (`.github/workflows/ci.yml`) is the gate; run the same checks locally:

```bash
# every JSON parses
find . -name '*.json' -not -path '*/.git/*' -print0 | xargs -0 -I{} jq . {} >/dev/null
# every plugin.json has name/version/description
find . -path '*/.claude-plugin/plugin.json' -print0 \
  | xargs -0 -I{} jq -e '.name and .version and .description' {} >/dev/null
# epistemic-guard, ralph-loop and check-hades-idle.sh behave as recorded; after an
# intended change, regenerate: bash tests/hooks/race-test.sh > tests/hooks/expected.txt
diff -u tests/hooks/expected.txt <(bash tests/hooks/race-test.sh)
```

When a pull request is open (for example from Renovate, Dependabot, or an explicit review request), it is reviewed by three independent bots: Claude, Copilot, CodeRabbit. Any of
them may produce or implement fixes. If a review comment cannot be posted inline
because it is outside the PR diff, translate it into a concrete source task:
target file, line or symbol when possible, plus the behavior to change. Do not
copy reviewer prose into the repo as the fix; apply the root change in source.
Parallel agents may work the same review point. Treat overlapping findings as a
strong signal and converge on the common root cause.

## Conventions

- Less code is better; remove unused now. Prefer boring over clever.
- Fix the root cause, not one instance — understand *why* before changing.
- Fail loudly; silent failures are debugging nightmares.
- Document non-obvious decisions in the commit message (and in the PR description when a PR is used).

## Keep the mirrors in sync

Edited this file? Hand-update `.cursor/rules/project-config.mdc` and
`.windsurf/rules/project-config.md` (verbatim body copies, each with its own
frontmatter). Touch `.github/copilot-instructions.md` only if the change is
relevant there.
