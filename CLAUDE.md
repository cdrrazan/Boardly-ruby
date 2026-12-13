# CLAUDE.md

Project instructions for Claude Code. Follow everything here unless Rajan says otherwise in the session. Personal, uncommitted overrides go in `CLAUDE.local.md` (gitignored).

*Standard sections come from `~/.claude/templates/CLAUDE.md`; the repo-specific sections below them are the source of truth for how Boardly works.*

## Project

- **Name:** Boardly (Ruby edition)
- **What it is:** a config-driven GitHub Action that automates GitHub Projects (v2) boards (sprint rollover and start, auto-assign, runway warnings, stale nudges, sub-issue gating, digests, standups, priority sort, Slack/email notifications) for teams that plan in Projects.
- **Repo:** `cdrrazan/Boardly-ruby` · **Visibility:** public
- **Stack:** Ruby 3.3 (≥ 3.1 supported) · stdlib `net/http`/`json`/`yaml` · `mail` 2.9 · Minitest 5 · Standard Ruby 1.57 · Docker container action · TypeScript reference edition (Node 22, `ncc`) in `src/` + `dist/`
- **Live / demo:** https://boardly-gh.pages.dev
- **Author:** Rajan Bhattarai (@cdrrazan) · github@rajan.dev

## Where planning lives

- **Tickets:** GitHub issues on `cdrrazan/Boardly-ruby`; roadmap in `ROADMAP.md`, shared with the upstream `cdrrazan/Boardly`.

Read freely, and follow links before acting. Creating, moving, completing or commenting needs Rajan's OK for that item.

## What this repo is

Boardly is a config-driven GitHub Action that automates **GitHub Projects (v2)**: sprint rollover, stale-card nudges, sub-issue Done-gating, digests, standups, priority sort, and Slack/email notifications — all driven by one YAML file.

This repository holds **two implementations of the same tool**:

- **`ruby/`** — the **Ruby port**, and the thing this repo actually ships. Almost all work happens here. It is a **Docker container action**, but its manifest and image build live at the **repo root** (`action.yml` → `Dockerfile`, whose `COPY` paths are `ruby/`-prefixed) — that is what makes `uses: cdrrazan/Boardly-ruby@v1` resolve to the Ruby port rather than the TypeScript reference.
- **root `src/`** (TypeScript, `dist/`, `package.json`, `tsconfig.json`) — the **upstream TypeScript original**, kept for reference and parity. The Ruby port is deliberately **byte-for-byte config-compatible** with it. Change TS only when explicitly porting a feature or checking parity; the canonical upstream lives at `github.com/cdrrazan/Boardly`.

When a task says "Boardly" without qualification, assume **`ruby/`**.

## Commands

Ruby port (run from `ruby/`):

```bash
bundle install                       # install deps (mail gem + dev: minitest, rake, standard)
rake test                            # run all tests (minitest)
bundle exec standardrb               # lint (Standard Ruby); CI fails on any offense
bundle exec standardrb --fix         # safe autocorrect
rake                                 # default task == test
ruby -Ilib -Itest test/config_test.rb          # run a single test file
ruby -Ilib -Itest test/config_test.rb -n /slack/   # single test by name pattern
```

Build the action image from the **repo root** (not `ruby/`) — that's where `action.yml` and the `Dockerfile` live, and the build context must match:

```bash
docker build -t boardly-ruby .       # from the repo root
```

Linting is **Standard Ruby** (`ruby/.standard.yml`, no custom rules beyond one scoped ignore), and there is **no `.gemspec`** — this is a script-style app run via `bin/boardly`, not a published gem. Tests are **Minitest**, not RSpec (unusual for this owner — do not "fix" it to RSpec).

TypeScript original (run from repo root):

```bash
npm run test        # node --test over test/*.test.ts
npm run typecheck   # tsc --noEmit
npm run build       # ncc bundle src/index.ts -> dist/
npm run all         # typecheck + test + build
```

## How the Ruby port runs

Entry point is `bin/boardly` → `Boardly.run` (`lib/boardly.rb`). It is **driven entirely by ENV vars**, which `action.yml` maps from Action inputs:

- `BOARDLY_TOKEN` (required) ← `token`
- `BOARDLY_CONFIG_PATH` ← `config-path` (default `.github/project-automation.yml`)
- `BOARDLY_ONLY` ← `only` (run a single feature)
- `BOARDLY_DRY_RUN` ← `dry-run`

Run sequence in `Boardly.run`:
1. Load + validate YAML config (`Config.load_file`).
2. Fetch the whole project **once** via GraphQL, paged, normalized into a `ProjectGraph` (`GitHub::Client#fetch_project`).
3. Build an `Audit` (the action trail) and a `Notifier` (external channels).
4. Assemble a single `RunContext` and run either the one feature named by `only` or every enabled feature, in `RUNNERS` order.
5. Each feature runs inside its own `::group::` and is isolated: a feature raising `StandardError` logs `::error::`, sets `failed`, and the run continues; process exits 1 at the end if any feature failed.
6. `audit.flush` writes a Markdown table to the job summary; `actions-count` is written to `GITHUB_OUTPUT`.

## Architecture (Ruby, `lib/boardly/`)

- **`model.rb`** — plain `Struct`s (`keyword_init`) that mirror the TS `types.ts` model: `ProjectGraph`, `ProjectItem`, `ProjectField`, `FieldValue`, `IssueContent`, `RunContext`, etc. This normalized model is the boundary — everything downstream of `fetch_project` works on these structs, never on raw GraphQL JSON.
- **`config.rb`** — hand-written validator mirroring the TS **zod** schema. Deep-symbolizes the YAML, accumulates errors, raises `ConfigError` with all of them at once. **Accepts both `snake_case` and `camelCase` keys** for every option (e.g. `only_statuses`/`onlyStatuses`) so configs are portable between the Ruby and TS editions. Defaults must match the TS version.
- **`github/`**
  - `client.rb` — **stdlib-only** (`net/http`, `json`, `uri`) wrapper over GitHub GraphQL + REST. No octokit. Sub-issue fields need the `GraphQL-Features: sub_issues` header (`SUB_ISSUE_HEADER`).
  - `queries.rb` — GraphQL query/mutation strings.
  - `normalize.rb` — raw GraphQL nodes → the `model.rb` structs.
- **`features/`** — one module per feature (`rollover`, `stale_nudge`, `sub_issue_gate`, `digest`, `standup`, `priority_sort`). Each is a `module_function` module exposing `run(ctx)`. Registered in the `RUNNERS` map in `lib/boardly.rb`; `Boardly.enabled?` decides whether config turned it on. **Adding a feature = add the file, add to `RUNNERS`, add an `enabled?` branch, add config validation.**
- **`notify/`** — `notifier.rb` fans a `Report` out to `SlackChannel` / `EmailChannel`. Never lets one channel's failure abort the run or other channels; records each delivery in the audit.
- **`audit.rb`** — records every intended mutation **before** it happens (so the trail is identical under dry-run) and renders the job-summary table.
- **`util/`** — `project.rb` (field lookup, status/iteration/done helpers over the model), `dates.rb`.

## Conventions specific to this codebase

- **Dry-run is first-class.** Features record every action through `ctx.audit`/`ctx.notifier` and check `ctx.dry_run?` before mutating. New mutating code must record its action to the audit *before* the API call and skip the call when dry-run.
- **Secrets come from ENV, never config.** Config only names the env var (e.g. `webhook_env`, `password_env`, `user_env`); the notifier reads the actual secret from `env`. Keep it that way.
- **Config parity with the TS edition is a hard requirement.** When changing config shape, defaults, or validation, mirror it in `src/` (or note the divergence) and keep dual snake/camel key support.
- **GitHub Actions log conventions** are used for control flow output: `::group::`/`::endgroup::`, `::warning::`, `::error::`. Preserve them — CI relies on them.
- Test doubles live in `ruby/test/test_helper.rb` (`FakeClient`, `FakeChannel`, `Builders`); write feature tests by building a `ctx` with these rather than hitting the network.

## How to work in this repo

1. **Test first, with Minitest.** This repo deliberately uses Minitest, not RSpec: write the failing test in `ruby/test/` first (build a `ctx` with `FakeClient` / `FakeChannel` / `Builders`), then the implementation, then refactor. No feature or bug fix lands without a test.
2. **Before finishing any task:** `bundle exec rake test` and `bundle exec standardrb` pass from `ruby/`, `docker build -t boardly-ruby .` still works from the root if `ruby/lib`, `ruby/bin`, the `Gemfile` or the `Dockerfile` changed, and docs are updated (README, `docs/`, CHANGELOG `Unreleased`, `.env.example`) if behaviour, config or commands changed.
3. **Commit only when Rajan asks** ("commit", "commit this"; an approved `/rsynk-dev-ship` plan counts), then in small, atomic commits. If Rajan says "don't commit", "I'll commit" or "review only", leave changes unstaged and hand back suggested commit messages instead. One concern per commit, using Conventional Commits:
   `feat:` `fix:` `refactor:` `test:` `docs:` `style:` `chore:` `build:` `ci:` `perf:`. PR titles are linted for this format too (`pr-lint.yml`).
4. **Branches:**
   - **Base branch:** `develop` if it exists on origin, else `main` (currently `main`).
     `BASE=$(git ls-remote --exit-code --heads origin develop >/dev/null 2>&1 && echo develop || echo main)`
   - **Never commit directly to `develop` or `main`.** Always: create branch → commit → push → open a PR into `$BASE`. Only exception: Rajan explicitly says "commit to main".
   - **Branch name:** `type/TICKET-desc`, or `type/desc` when there's no ticket.
   - **Push and PRs need Rajan's OK.** Never force-push, never merge a PR.
5. **Ask before:** adding a dependency, changing config shape/defaults, action inputs/outputs, `only:` feature keys or env var names (all public API), or any architectural change.
6. **Lead with one recommendation** and its reason; Rajan confirms decisions that shape scope or structure.
7. **Don't guess.** If context is missing, ask. Never invent URLs, credentials, version history or features in docs.

## Code standards

- **Naming:** `snake_case` methods/variables/files · `CamelCase` classes/modules · `SCREAMING_SNAKE_CASE` constants · predicates end in `?` · dangerous methods end in `!` · file paths match constants. User-facing feature keys are kebab-case (`sprint-start`).
- **Dependencies:** stdlib first; the only runtime gem is `mail`. Anything new needs Rajan's OK, and dev-only gems go in the `development` group so the action image stays lean.
- **YARD** on every class, module and public method: summary line, `@param`, `@return`, `@raise`, and `@example` for non-obvious APIs. Inline comments explain *why*, not *what*. No commented-out code. Update comments in the same commit as the code.
- **Autocorrect caution:** Standard once "fixed" the `#{'#'}` in `Notify.to_slack_mrkdwn`'s regex into an interpolation. That line is now exempt; after any `--fix`, run the tests before committing.

## Required repo files

Keep these present and accurate: `README.md`, `LICENSE` (MIT), `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `SECURITY.md`, `CHANGELOG.md` (Keep a Changelog + SemVer, add to `Unreleased` as you go), `.github/` (`pull_request_template.md`, `ISSUE_TEMPLATE/`, `CODEOWNERS`, `FUNDING.yml`, `workflows/`, `dependabot.yml`), `.editorconfig`, `.gitignore`, `.gitattributes`, `ruby/.ruby-version` (keep in step with the `Dockerfile`'s `FROM`), `.env.example`, and `docs/` (`ARCHITECTURE.md`, `CONFIGURATION.md`, `DEPLOYMENT.md`, `GETTING_STARTED.md`, `use-cases/`).

## Definition of done

- [ ] Tests written first (Minitest) and passing
- [ ] `standardrb` clean
- [ ] Public classes/modules/methods documented (YARD)
- [ ] README / `docs/` / `.env.example` updated if behaviour, config or commands changed
- [ ] `CHANGELOG.md` `Unreleased` entry for user-facing changes
- [ ] Config parity with the TypeScript edition checked (or the divergence noted)
- [ ] Atomic Conventional Commits, no secrets committed
- [ ] CI green (`PR ready to merge`)

## Never

- Commit secrets or `.env` files, or put a secret in the YAML config (config names env vars only)
- Force-push, or commit directly to `develop` / `main` (unless Rajan explicitly says "commit to main")
- Mix unrelated changes in one commit
- Add dependencies without asking
- Write placeholder images, fake badges, or invented docs content
- Rename config keys, action inputs, feature keys or env vars without explicit approval
- Convert the tests to RSpec
- Start, stop or restart apps, servers, Docker containers or background processes unless asked
