let
  # Internal helpers shared between namespaces (`tryParseDetail` for
  # nested parse errors, `forwardAddressPredicates` on `ip` for
  # address-bearing wrappers) are not public API (ADR 0024).
  public =
    namespace:
    removeAttrs namespace [
      "forwardAddressPredicates"
      "tryParseDetail"
    ];

  core = builtins.mapAttrs (_: public) {
    ipv4 = import ./lib/ipv4.nix;
    ipv6 = import ./lib/ipv6.nix;
    ip = import ./lib/ip.nix;
    mac = import ./lib/mac.nix;
    cidr = import ./lib/cidr.nix;
    port = import ./lib/port.nix;
    portRange = import ./lib/port-range.nix;
    ipEndpoint = import ./lib/ip-endpoint.nix;
    dnsEndpoint = import ./lib/dns-endpoint.nix;
    endpoint = import ./lib/endpoint.nix;
    unixSocket = import ./lib/unix-socket.nix;
    socketUrl = import ./lib/socket-url.nix;
    bindUrl = import ./lib/bind-url.nix;
    secureSocketUrl = import ./lib/secure-socket-url.nix;
    url = import ./lib/url.nix;
    urlHost = import ./lib/url-host.nix;
    regName = import ./lib/reg-name.nix;
    authority = import ./lib/authority.nix;
    proxyUrl = import ./lib/proxy-url.nix;
    ipBindpoint = import ./lib/ip-bindpoint.nix;
    bindpoint = import ./lib/bindpoint.nix;
    ipRange = import ./lib/ip-range.nix;
    interfaceAddress = import ./lib/interface-address.nix;
    interfaceName = import ./lib/interface-name.nix;
    transport = import ./lib/transport.nix;
    hostname = import ./lib/hostname.nix;
    domain = import ./lib/domain.nix;
    dnsName = import ./lib/dns-name.nix;
    host = import ./lib/host.nix;
    vlanId = import ./lib/vlan-id.nix;
    mtu = import ./lib/mtu.nix;
    icmpType = import ./lib/icmp-type.nix;
    registry = import ./lib/registry.nix;
  };
in
core // { withLib = import ./lib/with-lib.nix core; }
