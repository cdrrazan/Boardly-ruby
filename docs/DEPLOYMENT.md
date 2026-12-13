# Deployment

Boardly (Ruby edition) ships as a **Docker container action**. There is no server to deploy: GitHub builds the image from this repo each time a workflow runs `uses: cdrrazan/Boardly-ruby@<ref>`. "Deploying" means publishing a release that adopters can pin.

## How the action image is built

```mermaid
flowchart LR
    ref["uses: cdrrazan/Boardly-ruby@v1"] --> manifest[action.yml · repo root]
    manifest -->|runs.image| dockerfile[Dockerfile · repo root]
    dockerfile -->|FROM| base[ruby:3.3-slim]
    dockerfile -->|COPY| src["ruby/Gemfile · ruby/lib · ruby/bin"]
    dockerfile -->|ENTRYPOINT| entry["ruby /app/bin/boardly"]
```

- [`action.yml`](../action.yml) and the [`Dockerfile`](../Dockerfile) live at the **repo root**, so a bare `uses: cdrrazan/Boardly-ruby@…` resolves to the Ruby port, not the TypeScript reference in `src/` + `dist/`.
- The build context is the repo root; every source path in the `Dockerfile` is `ruby/`-prefixed. [`.dockerignore`](../.dockerignore) keeps docs, tests and the TypeScript edition out of the context.
- Gems install **without the `development` group**, so the image holds only the `mail` gem and its dependencies. Minitest, Rake and Standard never ship.
- The image's Ruby (`ruby:3.3-slim`) is the version pinned in [`ruby/.ruby-version`](../ruby/.ruby-version). Change them together.

Build and smoke-test it locally from the repo root:

```bash
docker build -t boardly-ruby .
docker run --rm boardly-ruby   # fails with "token input is required": the entrypoint booted
```

CI runs the same two steps (the `image` job in [`ci.yml`](../.github/workflows/ci.yml) and [`pr-checks.yml`](../.github/workflows/pr-checks.yml)) and fails if the container doesn't reach Boardly's own token check.

## Releasing a version

Adopters pin either a full version (`@v1.2.0`) or the moving major tag (`@v1`).

1. Land the changes on `main` through a PR, with the `CHANGELOG.md` `Unreleased` section filled in.
2. Move the `Unreleased` entries under a new `## [x.y.z] — YYYY-MM-DD` heading, following [SemVer](https://semver.org/): a breaking config or behaviour change is a major bump.
3. Publish a GitHub release with a `vX.Y.Z` tag on that commit.
4. [`major-tag.yml`](../.github/workflows/major-tag.yml) then moves `vX` to the release commit automatically. Pre-releases and non-`vX.Y.Z` tags leave it alone.

## Marketing site

The landing page in [`web/`](../web) is a static site with no build step, hosted on Cloudflare Pages through Cloudflare's Git integration. Its setup is documented in [`web/README.md`](../web/README.md). No GitHub Actions workflow deploys it.
