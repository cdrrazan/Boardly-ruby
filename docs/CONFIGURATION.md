# Configuration reference

Everything Boardly reads: the action inputs, the environment variables they map to, and every key in `.github/project-automation.yml`. The source of truth is [`ruby/lib/boardly/config.rb`](../ruby/lib/boardly/config.rb) (YAML) and [`ruby/lib/boardly.rb`](../ruby/lib/boardly.rb) (environment). Defaults match the [TypeScript edition](https://github.com/cdrrazan/Boardly).

For worked examples, see [`project-automation.example.yml`](../project-automation.example.yml), the [end-to-end sample](../examples) and the [use-case recipes](./use-cases).

## Action inputs and environment variables

`action.yml` maps each input to an environment variable, so you can also run `ruby ruby/bin/boardly` locally by exporting them (see [`.env.example`](../.env.example)).

| Input | Env var | Required | Default | What it does |
|---|---|---|---|---|
| `token` | `BOARDLY_TOKEN` | yes | — | Token with `project` (read/write) and `issues` access to the Project (v2). The run stops with `token input is required` when empty. |
| `config-path` | `BOARDLY_CONFIG_PATH` | no | `.github/project-automation.yml` | Path to the YAML config. |
| `only` | `BOARDLY_ONLY` | no | empty (all enabled features) | Run one feature: `rollover`, `sprint-start`, `sprint-runway`, `auto-assign`, `stale-nudge`, `sub-issue-gate`, `digest`, `standup`, `priority-sort`. Any other value fails the run. |
| `dry-run` | `BOARDLY_DRY_RUN` | no | `false` | `true`, `1` or `yes` (any case) records every intended action in the audit trail without making changes. |

Set by the GitHub Actions runner, read when present:

| Env var | Used for |
|---|---|
| `GITHUB_REPOSITORY` | `owner/repo` of the workflow's repo; where digest and standup reports are posted as issues or comments. |
| `GITHUB_STEP_SUMMARY` | Where the audit-trail table is written. |
| `GITHUB_OUTPUT` | Where the `actions-count` output is written. |

Notification secrets are read from whatever variable names the config gives in `webhookEnv`, `userEnv` and `passwordEnv` (below). **Secrets never go in the YAML itself.**

## Config file

Every key accepts **both `snake_case` and `camelCase`** (`only_statuses` / `onlyStatuses`), so the same file works with both editions. Validation collects every error and fails the run once, listing them all.

### `project` (required)

| Key | Type | Default | Notes |
|---|---|---|---|
| `owner` | string | — | Required. Org or user login that owns the Project. |
| `number` | integer > 0 | — | Required. The Project's number from its URL. |
| `type` | `org` \| `user` | `org` | Whether `owner` is an organization or a user. |

### `fields`

Names of the Project's custom fields, as they appear on the board.

| Key | Default |
|---|---|
| `status` | `Status` |
| `iteration` | `Iteration` |
| `priority` | `Priority` |
| `estimate` | none |
| `progress` | none (needed for the sub-issue progress roll-up) |

### `doneStatuses`

List of status names that count as finished. Default: `["Done"]`.

### `features`

Every feature is off unless `enabled: true`.

#### `rollover`

| Key | Type | Default | Notes |
|---|---|---|---|
| `enabled` | bool | `false` | |
| `onlyStatuses` | list | `[]` (all unfinished) | Restrict which statuses roll over. |
| `addSprintLabel` | bool | `false` | Label each rolled card with the new sprint's name (created once per repo if missing). |
| `sprintLabelColor` | 6-digit hex, no `#` | `772fd1` | Colour for created sprint labels. |
| `removeLabels` | list | `[]` | Labels stripped as a card carries over (e.g. `pulled-in`). |

#### `sprintStart`

| Key | Type | Default |
|---|---|---|
| `enabled` | bool | `false` |
| `fromStatuses` | list | `["Backlog"]` |
| `toStatus` | string | `Ready` |

#### `sprintRunway`

| Key | Type | Default | Notes |
|---|---|---|---|
| `enabled` | bool | `false` | |
| `minFuture` | integer > 0 | `1` | Warn when fewer future iterations than this are planned. |

#### `autoAssign`

| Key | Type | Default | Notes |
|---|---|---|---|
| `enabled` | bool | `false` | |
| `onlyStatuses` | list | `["Ready"]` | Only cards in these statuses are assigned. |
| `rules[].label` | string | — | Required. Matched case-insensitively. |
| `rules[].assignees` | list | — | At least one login. Existing assignees are never overridden. |

#### `staleNudge`

| Key | Type | Default | Notes |
|---|---|---|---|
| `enabled` | bool | `false` | |
| `rules[].status` | string | — | Required. |
| `rules[].days` | number > 0 | — | Required. Days in `status` before a nudge. |
| `rules[].notify` | `assignees` \| `reviewers` \| list | `assignees` | `reviewers` resolves to pending review requests on the linked PR, falling back to assignees. A list may mix logins and these tokens. |
| `rules[].message` | string | built-in | Custom nudge text. `{status}`, `{days}`, `{number}` and `{title}` are filled in. |

#### `subIssueGate`

| Key | Type | Default | Notes |
|---|---|---|---|
| `enabled` | bool | `false` | |
| `guardStatuses` | list | `["Done"]` | Statuses that require all sub-issues closed. |
| `action` | `comment` \| `revert` | `comment` | `revert` also moves the card back. |
| `revertStatus` | string | none | Status to move to when `action: revert`. |

#### `digest` and `standup`

| Key | Type | Default | Notes |
|---|---|---|---|
| `enabled` | bool | `false` | |
| `postTo.issue` | integer | — | Post as a comment on this issue… |
| `postTo.createIssueTitle` | string | — | …or open a new issue with this title. One of the two is required. |
| `postTo.labels` | list | `[]` | Labels for a created issue. |
| `sinceHours` (standup only) | number > 0 | `24` | Look-back window. |

#### `prioritySort`

| Key | Type | Default | Notes |
|---|---|---|---|
| `enabled` | bool | `false` | |
| `order` | list | — | At least one value, highest priority first. |

### `notifications`

Reports (digest, standup and the like) are also fanned out to these channels. One channel failing never stops the run or the others.

#### `slack`

| Key | Type | Default |
|---|---|---|
| `enabled` | bool | `false` |
| `webhookEnv` | string | `SLACK_WEBHOOK_URL` (name of the env var holding the Incoming Webhook URL) |

#### `email`

| Key | Type | Default | Notes |
|---|---|---|---|
| `enabled` | bool | `false` | |
| `host` | string | — | Required. SMTP host. |
| `port` | integer | `587` | |
| `secure` | bool | `false` | Implicit TLS (e.g. port 465). Otherwise STARTTLS is used when offered. |
| `userEnv` | string | none | Env var holding the SMTP username. |
| `passwordEnv` | string | none | Env var holding the SMTP password. |
| `from` | string | — | Required. |
| `to` | list | — | At least one address. |
