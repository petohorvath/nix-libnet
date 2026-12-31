# nix-unit entry point for the unit suites. `dev/default.nix` passes the
# flake's `nixpkgs` input and `lib` output, or `null` for both in the
# `unit-core` suites; the module-type, `withLib` and flake `lib` suites then
# have no tests.
{ nixpkgs, flakeLib }:
let
  testContext = import ../test-context.nix { inherit flakeLib nixpkgs; };
in
# Suite names are the kebab-case file names, unlike the camelCase library
# attributes, so an attribute path such as `internal.dns-label` reads as
# the file path.
{
  authority = import ./authority.nix testContext;
  bind-url = import ./bind-url.nix testContext;
  bindpoint = import ./bindpoint.nix testContext;
  cidr = import ./cidr.nix testContext;
  compare-agrees-with-eq = import ./compare-agrees-with-eq.nix testContext;
  cross-type-equality = import ./cross-type-equality.nix testContext;
  dns-endpoint = import ./dns-endpoint.nix testContext;
  dns-name = import ./dns-name.nix testContext;
  domain = import ./domain.nix testContext;
  endpoint = import ./endpoint.nix testContext;
  flake-lib = import ./flake-lib.nix testContext;
  host = import ./host.nix testContext;
  hostname = import ./hostname.nix testContext;
  icmp-type = import ./icmp-type.nix testContext;
  interface-address = import ./interface-address.nix testContext;
  interface-name = import ./interface-name.nix testContext;
  internal = {
    address = import ./internal/address.nix testContext;
    bits = import ./internal/bits.nix testContext;
    bounded-int = import ./internal/bounded-int.nix testContext;
    comparison = import ./internal/comparison.nix testContext;
    dns-label = import ./internal/dns-label.nix testContext;
    errors = import ./internal/errors.nix testContext;
    format = import ./internal/format.nix testContext;
    parse = import ./internal/parse.nix testContext;
    types = import ./internal/types.nix testContext;
    url-form = import ./internal/url-form.nix testContext;
  };
  ip = import ./ip.nix testContext;
  ip-bindpoint = import ./ip-bindpoint.nix testContext;
  ip-endpoint = import ./ip-endpoint.nix testContext;
  ip-range = import ./ip-range.nix testContext;
  ipv4 = import ./ipv4.nix testContext;
  ipv6 = import ./ipv6.nix testContext;
  long-input = import ./long-input.nix testContext;
  mac = import ./mac.nix testContext;
  mtu = import ./mtu.nix testContext;
  port = import ./port.nix testContext;
  port-range = import ./port-range.nix testContext;
  proxy-url = import ./proxy-url.nix testContext;
  reg-name = import ./reg-name.nix testContext;
  registry = import ./registry.nix testContext;
  secure-socket-url = import ./secure-socket-url.nix testContext;
  socket-url = import ./socket-url.nix testContext;
  transport = import ./transport.nix testContext;
  types = import ./types.nix testContext;
  unix-socket = import ./unix-socket.nix testContext;
  url = import ./url.nix testContext;
  url-host = import ./url-host.nix testContext;
  vlan-id = import ./vlan-id.nix testContext;
  with-lib = import ./with-lib.nix testContext;
  wrong-kind = import ./wrong-kind.nix testContext;
}
