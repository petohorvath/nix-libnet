/*
  libnet.secureSocketUrl

  A TLS-secured socket address in URL form: `<scheme>://<endpoint>`.
  The secured peer of `socketUrl` — same `scheme://host:port` shape, but
  every scheme implies TLS. Not a general URL parser (no userinfo, path,
  query, fragment, or percent-encoding; see `url` for that).

  Schemes (a closed registry, every one TLS-secured):
  - `tls` — TLS over TCP (`tls://1.2.3.4:443`). `ssl` is accepted on
    input as another spelling and canonicalizes to `tls`.
  - `dtls` — DTLS over UDP (`dtls://[::1]:5684`).
  - `quic` — QUIC over UDP (`quic://example.com:443`); QUIC mandates
    TLS 1.3, so it has no plaintext form.

  The scheme is the stored identity (with `transport` derived from it),
  because `dtls` and `quic` are both "UDP + TLS" and a transport-plus-flag
  representation could not tell them apart. There is no `unix` scheme and
  no scheme-default port — the endpoint always carries an explicit port.

    { _type = "secureSocketUrl"; scheme = <"tls" | "dtls" | "quic">;
      endpoint = <ipEndpoint | dnsEndpoint>; }

  Example:
    libnet.secureSocketUrl.parse "tls://1.2.3.4:443"
    => { _type = "secureSocketUrl"; scheme = "tls"; endpoint = <ipEndpoint>; }

    libnet.secureSocketUrl.toString (libnet.secureSocketUrl.parse "ssl://h:443")
    => "tls://h:443"
*/
let
  urlForm = import ./internal/url-form.nix;
  endpoint = import ./endpoint.nix;
  transport = import ./transport.nix;

  # Closed registry of secured schemes, `scheme -> { transport; secure; }`.
  # Every scheme's protocol encrypts the connection with TLS.
  schemes = {
    dtls = {
      transport = "udp";
      secure = true;
    };
    quic = {
      transport = "udp";
      secure = true;
    };
    tls = {
      transport = "tcp";
      secure = true;
    };
  };
in
urlForm.targetForm {
  typeName = "secureSocketUrl";
  inherit schemes transport;
  inputSpellings = {
    ssl = "tls";
  };
  schemeHint = "expected tls/ssl, dtls, or quic";
  targetField = "endpoint";
  target = endpoint;
  networkTargetDescription = "ipEndpoint or dnsEndpoint value";
  networkParseShape = "host:port";
}
