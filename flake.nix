{
  description = "libnet — pure-Nix IP, MAC, and network-address library (zero nixpkgs dependency in the core)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      imports = [ flake-parts.flakeModules.partitions ];

      # Development outputs and their inputs evaluate separately, so consumers
      # lock neither dev tools nor dev code.
      partitions.dev = {
        extraInputsFlake = ./dev/_inputs;
        module = ./dev;
      };
      partitionedAttrs = {
        checks = "dev";
        devShells = "dev";
        formatter = "dev";
        tests = "dev";
      };

      # The types follow the flake's nixpkgs, a consumer's own when it sets
      # `inputs.nix-libnet.inputs.nixpkgs.follows`; `withLib` rebuilds them.
      flake.lib = (import ./.).withLib inputs.nixpkgs.lib;
    };
}
