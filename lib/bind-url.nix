/*
  libnet.bindUrl

  A bind address in URL form: `<scheme>://<bindpoint>`. The bind-side
  peer of `socketUrl` — a bounded composition of a socket scheme and a
  `bindpoint`, *not* a general URL parser (no userinfo, query, fragment,
  percent-encoding, or relative resolution; see docs/adr/0011).

  Where `socketUrl` tags a connect `endpoint` (concrete host, single
  port), `bindUrl` tags a `bindpoint` — so it keeps the bind-side
  affordances `endpoint` lacks: an optional/wildcard address (`:8080`)
  and port ranges (`8000-8100`).

  Schemes:
  - `tcp` / `udp` / `sctp` → an IP bindpoint follows (optional address;
    single port or range): `tcp://:8080`, `udp://0.0.0.0:53`,
    `tcp://[::]:8000-8100`.
  - `unix` → a socket path follows (`unix:///run/foo.sock`,
    `unix://@abstract`); no port.

  Schemes match case-insensitively and are emitted lowercase, and sort
  by name (sctp < tcp < udp < unix).

  Stored as the canonical scheme and the bindpoint, like every URL form;
  `transport` derives from the scheme:

    { _type = "bindUrl"; scheme = <"sctp" | "tcp" | "udp" | "unix">;
      bindpoint = <bindpoint>; }

  Invariant: `scheme == "unix"` iff `bindpoint` is a `unixSocket`. A
  Unix socket has no L4 transport.

  Example:
    libnet.bindUrl.parse "tcp://:8080"
    => { _type = "bindUrl"; scheme = "tcp"; bindpoint = <ipBindpoint>; }

    libnet.bindUrl.toString (libnet.bindUrl.parse "unix:///run/foo.sock")
    => "unix:///run/foo.sock"
*/
let
  urlForm = import ./internal/url-form.nix;
  bindpoint = import ./bindpoint.nix;
  transport = import ./transport.nix;
in
urlForm.targetForm {
  typeName = "bindUrl";
  schemes = urlForm.socketSchemes;
  schemeHint = urlForm.socketSchemeHint;
  targetField = "bindpoint";
  target = bindpoint;
  unixCoupling = true;
  anyTargetDescription = "ipBindpoint or unixSocket value";
  networkTargetDescription = "ipBindpoint value";
  networkParseShape = "[addr]:port";
  inherit transport;
}
