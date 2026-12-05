# Consuming this repository

Both products resolve this checkout at runtime. Neither vendors a copy, and
there is no sync step.

## Resolution

First match wins:

1. `DOTFILES_SHARED_DIR`, if set
2. a sibling of the consuming repository (`../dotfiles-shared`)
3. `$HOME/dotfiles-shared`

If none resolve, the consumer stops and prints the checkout it wanted and the
`git clone` that creates it. It does not fall through to a bare
`source: No such file` from whichever line happened to load first — which is
exactly what `agentbot/install.sh` would do, since it loads shared code on its
very first `source`.

Resolution happens twice, once per language:

| Consumer side | File | Publishes |
|---|---|---|
| Bash | `scripts/lib/shared_resolve.sh` (in each consumer) | `DOTFILES_SHARED_ROOT`, `DOTFILES_SHARED_LIB` |
| Python | `agentbot/src/shared_paths.py` | `shared_root()`, `shared_python_path()` |

`agentbot/tests/check_shared_contract.sh` fails if the two ever disagree about
the revision they require.

Both resolvers use only builtins and the standard library. An earlier version
used `dirname` and `tr`, and an isolated-`HOME` test with a stripped `PATH`
reported the resulting empty read as an unreadable `CONTRACT`.

## CONTRACT

`CONTRACT` holds one integer. Each consumer declares the revision it requires
and asserts during preflight that this checkout is **at least** that; a shared
checkout behind a consumer names both revisions and the pull that fixes it.

A shared checkout *ahead* of a consumer is accepted, because a raise means the
consumer gained a requirement this tree already satisfies. Requiring an exact
match deadlocked a self-update: a consumer older than the raise could not start,
so it could never reach the gate that would have updated it.

**Raise it whenever the pairing changes**, not only when something here is
removed or altered. Adding a file looks additive from this side, but the moment
a consumer loads it that consumer no longer works against an older checkout.
Three files were added before this was understood, each committed as "additive,
so the CONTRACT revision is unchanged"; pairing a current consumer with the
previous revision then died on `repo_gate.sh: No such file or directory`.

Raise it in the same batch, in three places:

| Where | What |
|---|---|
| `CONTRACT` | the integer |
| `scripts/lib/shared_resolve.sh` | `DOTFILES_SHARED_CONTRACT_REQUIRED`, in **both** consumers |
| `agentbot/src/shared_paths.py` | `CONTRACT_REQUIRED` |

## The binding pattern

Code here that differs per product takes a binding: the product sets what
differs, then calls the shared entry point. It does not branch on which product
is running.

| Shared | Binding supplies |
|---|---|
| `repo_update.sh` | recovery prefix, report breadcrumb, result vocabulary |
| `repo_gate.sh` | the runner that gates one repository, and the target order |
| `github_token_menu.sh` | breadcrumb root, width source, whether a TTY seam needs refreshing |

Each consumer's binding lives at the path it always used, so callers did not
change: `scripts/lib/repo_update.sh`, `scripts/menus/github_token.sh`.

## Changing shared code

This repository is canonical — edit here, not in a consumer. Then run both
suites, which exercise everything here through their own parity tests:

```bash
bash ../agentbot/tests/run.sh
bash ../dotfiles/scripts/validate.sh
```

`scripts/validate.sh` is the Dotfiles **full** gate; `tests/run.sh` there runs
the test files only.

CI checks out this repository beside each consumer, so a runner is laid out the
way a real machine is and exercises the same resolution an operator gets.

## What CI runs, and against which revision

| Repository | On push | Daily at 04:30 UTC |
|---|---|---|
| `dotfiles-shared` | lint this tree, CONTRACT agreement, both consumers' full gates | the same |
| `agentbot` | full gate on Python 3.10 | 3.10 and 3.12 with slow tests, plus the live GitHub descriptor gate when configured |
| `dotfiles` | full gate | the same, plus a fresh-machine bootstrap |

Agentbot and Dotfiles CI check out the default branch of this repository
(`main`). Dotfiles' bootstrap smoke test also downloads the published bootstrap
from Dotfiles `main`. In this repository's CI, the shared checkout is the run's
revision. The contract and consumer jobs pair it with each consumer's
`development` when the PR targets `development` or the run is on that branch.
Other runs use each consumer's `main`. These pairings surface drift independently
of the workspace's submodule pins.

When the selected consumer provides `.github/scripts/fetch-shfmt.sh`, the
consumer job runs it and puts the verified formatter first on the gate's
`PATH`. Older consumer branches use the runner's distribution package.

It has a consequence worth knowing. A push here can turn a consumer red without
that consumer changing, and the failure appears on both. That is the intended
signal — the pairing broke, and the pairing is what `CONTRACT` describes — but
it means a red consumer is not always the consumer's fault.
