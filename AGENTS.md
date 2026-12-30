# AGENTS.md

## Repository structure

- `default.nix` defines the public `libnet` API.
- `lib/` contains implementations; `lib/internal/` is not public API.
- `tests/unit/` mirrors the library modules; register new suites in `tests/unit/default.nix`; `dev/default.nix` runs them on nix-unit's flake-parts module.
- `docs/reference/` is the authoritative API and behavior contract; read the page for any namespace you change.
- `GLOSSARY.md` defines the domain vocabulary, and `docs/adr/` records design decisions with their rationale.
- `docs/testing.md` holds the test suite conventions and coverage rules.
- `README.md` documents the user-facing overview and examples.
- `flake.nix` assembles the public outputs with flake-parts; the `dev` partition in `dev/` defines formatting and linting in `dev/treefmt.nix`, development tooling, the `tests` output, and CI checks.

## Contribution rules

- Keep the core library pure Nix builtins with zero `nixpkgs` dependency. `nixpkgs.lib` is allowed only through the `withLib`/module-type integration, which the flake's `lib` output applies to its `nixpkgs` input.
- Preserve pure evaluation: no evaluation-time network access, impure host inputs, or import-from-derivation unless explicitly designed, documented, and tested.
- Preserve the minimum supported Nix version, 2.18; do not use newer builtins without an explicit compatibility change.
- Treat public API changes as contract changes. Keep `default.nix`, `docs/reference/`, `README.md`, tests, and `CHANGELOG.md` consistent.
- Add focused tests for normal behavior, boundaries, invalid inputs, errors, and laziness where applicable.
- Preserve tagged-value shapes, established naming, error behavior, and cross-family/type semantics.
- Keep changes narrow; do not reformat, refactor, or update `flake.lock` unrelated to the task.

## Required checks

Run the checks for the contributor's supported host system. `nix flake check` builds `checks.<system>.nix-unit`, `treefmt`, and `lint`. `treefmt` runs nixfmt, deadnix, actionlint, and prettier, and `lint` runs `statix check`. Run `nix fmt` to fix a failing `treefmt` check and review its diff, since deadnix removes unused code. Fix `lint` findings by hand or with `statix fix` in the development shell:

```sh
nix fmt
nix flake check --print-build-logs
```

CI calls the [shared project policy](https://github.com/petohorvath/nixos-project-policy/blob/v0.6/POLICY.md) from [`.github/workflows/check.yml`](.github/workflows/check.yml). On `x86_64-linux` and `aarch64-linux`, the policy checks the inputs, public outputs, development shell, and formatter, and evaluates every output and builds every `checks` entry with the locked nixpkgs and with the policy's stable and unstable pins. To run the same checks locally from a clean checkout, the checker's `test` needs a Nix whose `nix derivation show` reports format version 4, such as Nix 2.34; the library's own minimum stays 2.18:

```sh
nix run github:petohorvath/nixos-project-policy/v0.6 -- check .
nix run github:petohorvath/nixos-project-policy/v0.6 -- test . --nixpkgs locked
nix run github:petohorvath/nixos-project-policy/v0.6 -- test . --nixpkgs stable
nix run github:petohorvath/nixos-project-policy/v0.6 -- test . --nixpkgs unstable
```

## Agent skills

Shared agent workflow conventions live in [petohorvath/meta](https://github.com/petohorvath/meta/tree/main/docs/agents) (`meta/docs/agents/` at the devnix-labs workspace root): [issue-tracker.md](https://github.com/petohorvath/meta/blob/main/docs/agents/issue-tracker.md), [triage-labels.md](https://github.com/petohorvath/meta/blob/main/docs/agents/triage-labels.md), and [domain.md](https://github.com/petohorvath/meta/blob/main/docs/agents/domain.md). Repository-specific settings:

- **Issue tracker**: GitHub Issues for `petohorvath/nix-libnet`; PRs as a request surface: no.
- **Triage labels**: the five default triage roles (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`).
- **Domain docs**: single-context layout with root `GLOSSARY.md` and `docs/adr/`.
