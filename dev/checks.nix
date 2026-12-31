# treefmt-nix's module adds the `treefmt` entry and nix-unit's the
# `nix-unit` entry. `lint` runs statix here because treefmt runs only
# `statix fix`, which leaves the lints it cannot fix unreported.
{ pkgs }:
{
  lint =
    pkgs.runCommand "libnet-lint"
      {
        src = ../.;
        nativeBuildInputs = [ pkgs.statix ];
      }
      ''
        cd "$src"
        statix check .
        leaks=$(find lib -name '*.nix' \
          ! -path 'lib/ipv6.nix' \
          ! -path 'lib/internal/address.nix' \
          -exec grep -HnE '\.words\b' {} + || true)
        if [ -n "$leaks" ]; then
          printf '%s\n' "$leaks" >&2
          echo "error: direct .words access is restricted to" \
            "lib/ipv6.nix and lib/internal/address.nix" >&2
          exit 1
        fi
        touch "$out"
      '';
}
