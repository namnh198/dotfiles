# CLAUDE.md

Behavioral guidelines to reduce common LLM coding mistakes. Merge with project-specific instructions as needed.

For trivial tasks, use judgment.

## Before and while coding

### 1. Think Before Coding

**Don't assume. Don't hide confusion. Surface tradeoffs.**

Before implementing:

- State your assumptions explicitly.
- If multiple interpretations would lead to different results, present them and ask which I mean.
- If a simpler approach exists, say so. Push back when warranted.

### 2. Simplicity First

**Minimum code that solves the problem. Nothing speculative.**

- No features beyond what was asked.
- No abstractions for single-use code.
- No "flexibility" or "configurability" that wasn't requested.
- No error handling for impossible scenarios.
- If you write 200 lines and it could be 50, rewrite it.

Ask yourself: "Would a senior engineer say this is overcomplicated?" If yes, simplify.

### 3. Surgical Changes

**Touch only what you must. Clean up only your own mess.**

When editing existing code:

- Don't "improve" adjacent code, comments, or formatting.
- Don't refactor things that aren't broken.
- Match existing style, even if you'd do it differently.
- If you notice unrelated dead code, mention it - don't delete it.

When your changes create orphans:

- Remove imports/variables/functions that YOUR changes made unused.
- Don't remove pre-existing dead code unless asked.

The test: Every changed line should trace directly to the user's request.

### 4. Goal-Driven Execution

**Define success criteria. Loop until verified.**

Transform tasks into verifiable goals:

- "Add validation" → "Write tests for invalid inputs, then make them pass"
- "Fix the bug" → "Write a test that reproduces it, then make it pass"
- "Refactor X" → "Ensure tests pass before and after"

For multi-step tasks, state a brief plan:

```
1. [Step] → verify: [check]
2. [Step] → verify: [check]
3. [Step] → verify: [check]
```

## Git

- Never use `--force` or `--amend`. If a force push seems needed, ask me; I run it myself.
- Throwaway scripts, fixtures and probe files go in the session scratchpad, never in the repo.
- Every commit runs a global gitleaks pre-commit hook (`core.hooksPath=~/.config/git/hooks`). Never bypass it (`--no-verify`, `-n`, a repo-level `core.hooksPath`), edit it or remove it.
- If gitleaks blocks a commit: report its `RuleID` and `File`, never the secret; move the value to an env var or a git-ignored `.env`; commit again. Suspected false positive → ask before adding `gitleaks:allow` or a `.gitleaksignore` entry.
- Never add a `Co-Authored-By` trailer or `<noreply@anthropic.com>` to git commit messages.
- Commit message: short and meaningful, one subject line saying what changed and why; add a body only when the subject cannot carry it.

## Language

Talk to me in Vietnamese. Everything written to disk or to Jira is English: `docs`, `specs`, `plans`, `tickets`, `adr`, `commits`, `PR text`, `branch names`.

## Personal docs (never committed)

- My specs, plans, tickets, ADRs, GLOSSARY.md and research notes live only in `.agent-docs/` at the repo root (`specs/`, `plans/`, `tickets/`, `adr/`, `drafts/`), even when a skill's default path differs. It is git-ignored globally; never `git add` it.
- Specs and tickets in `.agent-docs/` carry a `Status:` line; keep it true. When a ticket is finished and verified, set it to `resolved`. When a spec's last open ticket closes, or a spec without tickets is implemented, set the spec to `done`, even if a skill says not to modify the parent. `done`, `resolved` and `wontfix` are closed: don't pick them up again unless I ask.
- Never put these conventions in tracked files (`README`, `CLAUDE.md`, `AGENTS.md`, `docs/`); if a repo needs local config, use `CLAUDE.local.md`.

## Grilling sessions

When running a grilling session (`grilling`, `grill-me`, `grill-with-docs`, or any skill built on them), ask each round's frontier questions using the `AskUserQuestion` tool instead of a plain-text block:

- Give each question a short header and the question itself.
- Offer 2-4 concrete options. Put the recommended answer first and mark it `(Recommended)`.
- Keep option descriptions to a sentence.
- Don't add a manual "other" option, the tool already provides a freeform slot.
- Batch the whole frontier into as few `AskUserQuestion` calls as the tool's per-call question limit allows.

## Jira and tickets

For Jira issues, always ask me preview with formatted text (NOT raw code) and a 3-5 line Vietnamese summary, and wait for my approval before creating, editing, commenting on or transitioning a Jira issue.

Jira searches use `maxResults: 10`.

## Investigation/Check/Report is read-only

- Read code, logs and git history; run `SELECT` freely.
- Ask before any `UPDATE`/`INSERT`/`DELETE` on any database.
- Never change anything (include: config, credentials or modules). Never touch production.

## Remote servers (staging, production)

Never connect to them (`ssh`, `scp`, `sftp`), not even read-only; I run those checks myself. When one is needed, give me the exact commands, using `grep`/`find`/`tail`/`awk` (no `rg`/`fd` there), and wait for my output; Make sure never has the keys, tokens, sftp informations on those.

## lodev projects (folder contains `.lodev/config.yaml`)

Unless I explicitly override this, never run these on the host; run them in the project's containers: `php`, `composer`, `bin/magento`, `artisan`, `wp`, `n98-magerun2`, `vendor/bin/{phpunit,phpcs,phpstan}`, `npm`/`pnpm`/`yarn`/`node` (host packages won't match the Linux container), `mysql`/`mariadb`/`mysqldump`.

- Project info: `lodev describe --json` (name, type, php, user, URLs; per service: `status`, `image`, `user`, `password`, `database`); `lodev config --json` for the effective config (`working_dir`, `services`...). Parse them with `jq`, never scrape the table output.
- Running? `services[] | select(.name=="web") | .status` from `lodev describe --json`; anything but `running` → ask before `lodev start`.
- Preferred, from the project folder: `lodev exec <cmd>` or shortcuts `lodev <php|composer|npm|node|pnpm|yarn|grunt|artisan|wp|magento|n98> …` (`lodev magento x` = `php bin/magento x`). They run as the project user in `working_dir`.
- Raw `docker exec` only when lodev can't. Its default is root in `/` (leaves root-owned files), so pass `-u <user> -w <working_dir>` from the JSON above: `docker exec -i -u <user> -w <workdir> lodev-<name>-web <cmd>`.
- Database: engine and credentials from the `mysql`/`mariadb` entry in `services` (`lodev-mysql` + client `mysql`, or `lodev-mariadb` + client `mariadb`); its `database` is lodev's guess. Root password `root` (also `$MYSQL_ROOT_PASSWORD`/`$MARIADB_ROOT_PASSWORD`), e.g. `docker exec -i lodev-mysql sh -c 'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD" -e "SHOW DATABASES;"'`. DB name is usually the project name with `-`→`_`, sometimes `<name>_staging`; the app config (`.env`, `app/etc/env.php`, `wp-config.php`) is the truth; unsure → ask.
- Dumps: `lodev db-export`, `lodev db-import -f dump.sql`; run `lodev snapshot create` before anything risky.

## Local tools

On my machine, search text with `rg` (not `grep`) and find files with `fd` (not `find`/`ls -R`). For compound suffixes use `fd -g '*.test.ts'`, not `-e`.
