# Isolate development inputs in `dev/_inputs/`

Move `nix-unit` and `treefmt-nix` out of root `flake.nix` into `dev/_inputs/flake.nix`, loaded through `partitions.dev.extraInputsFlake = ./dev/_inputs;`. This updates [ADR 0018](0018-nix-unit-flake-module.md) and [ADR 0019](0019-treefmt-nix.md), which kept both inputs in the root flake.

## Consequences

- Flake consumers lock only `nixpkgs` and `flake-parts` and no longer need `follows = ""` overrides to drop `nix-unit` or `treefmt-nix`.
- `dev/_inputs/flake.lock` tracks development inputs separately from root `flake.lock`; `nix-unit` and `treefmt-nix` leave their own `nixpkgs` inputs empty because their flake-parts modules take packages from the root flake's `perSystem`.
- `perSystem.nix-unit` filters `inputs` to root flake inputs (`builtins.intersectAttrs (import ../flake.nix).inputs inputs`) and enables `allowNetwork = true` so `flake-compat` can fetch the locked `dev/_inputs/` sources inside the build sandbox.
