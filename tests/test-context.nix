# Build `testContext`, the single argument of every nix-unit suite. The
# library comes from source, as `flake.nix` imports it. Without nixpkgs,
# `lib` is null, so the suites prove that the core needs none.
# `flakeLib` is the flake's `lib` output, or null without nixpkgs.
{ nixpkgs, flakeLib }:
{
  inherit flakeLib;
  lib = if nixpkgs == null then null else nixpkgs.lib;
  libnet = import ../.;
  # `lib/internal/` is not public API, so `libnet` does not export it.
  internal = {
    address = import ../lib/internal/address.nix;
    bits = import ../lib/internal/bits.nix;
    boundedInt = import ../lib/internal/bounded-int.nix;
    comparison = import ../lib/internal/comparison.nix;
    dnsLabel = import ../lib/internal/dns-label.nix;
    errors = import ../lib/internal/errors.nix;
    format = import ../lib/internal/format.nix;
    parse = import ../lib/internal/parse.nix;
    types = import ../lib/internal/types.nix;
    urlForm = import ../lib/internal/url-form.nix;
  };
  helpers = import ./helpers/harness.nix;
}
