/*
  libnet.socketUrl

  A socket address in URL form: `<scheme>://<endpoint>`. A bounded
  composition of a socket scheme and an `endpoint`, *not* a general URL
  parser
  (no userinfo, query, fragment, percent-encoding, or relative
  resolution; see docs/adr/0011). For the TLS-secured peer
  (`tls`/`ssl`/`dtls`/`quic`), see `secureSocketUrl`.

  Schemes:
  - `tcp` / `udp` / `sctp` → an IP or DNS endpoint follows
    (`tcp://1.2.3.4:80`, `udp://[::]:53`, `sctp://pool.ntp.org:9999`).
  - `unix` → a socket path follows (`unix:///run/foo.sock`,
    `unix://@abstract`); no port.

  Schemes match case-insensitively and are emitted lowercase, and sort
  by name (sctp < tcp < udp < unix).

  Stored as the canonical scheme and the endpoint, like every URL form;
  `transport` derives from the scheme:

    { _type = "socketUrl"; scheme = <"sctp" | "tcp" | "udp" | "unix">;
      endpoint = <endpoint>; }

  Invariant: `scheme == "unix"` iff `endpoint` is a `unixSocket`. A
  Unix socket has no L4 transport.

  Example:
    libnet.socketUrl.parse "tcp://1.2.3.4:80"
    => { _type = "socketUrl"; scheme = "tcp"; endpoint = <ipEndpoint>; }

    libnet.socketUrl.toString (libnet.socketUrl.parse "unix:///run/foo.sock")
    => "unix:///run/foo.sock"
*/
let
  urlForm = import ./internal/url-form.nix;
  endpoint = import ./endpoint.nix;
  transport = import ./transport.nix;
in
urlForm.targetForm {
  typeName = "socketUrl";
  schemes = urlForm.socketSchemes;
  schemeHint = urlForm.socketSchemeHint;
  targetField = "endpoint";
  target = endpoint;
  unixCoupling = true;
  anyTargetDescription = "ipEndpoint, dnsEndpoint or unixSocket value";
  networkTargetDescription = "ipEndpoint or dnsEndpoint value";
  networkParseShape = "host:port";
  inherit transport;
}
