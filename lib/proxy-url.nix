/*
  libnet.proxyUrl

  The address of a proxy server, in URL form: `<scheme>://<authority>`
  (`<scheme>://[userinfo@]host:port`) — e.g. `socks5://127.0.0.1:1080`,
  `http://user:pass@proxy.corp:8080`. A bounded composition of a proxy
  scheme and a `libnet.authority`, *not* a general URL parser.

  Schemes (closed registry): `http` / `https` (an HTTP proxy, reached
  plain or over TLS), `socks4` / `socks4a`, `socks5` / `socks5h` (the
  `a` / `h` variants resolve DNS at the proxy). Every scheme runs over
  TCP. Schemes match case-insensitively, are emitted lowercase, and sort
  by name. The port is required — proxy default ports are not
  standardized. Nothing may follow the authority but a path of exactly
  `/`, which `parse` accepts and `toString` drops (ADR 0013).

    { _type = "proxyUrl"; scheme = <scheme>; authority = <authority>; }

  Example:
    libnet.proxyUrl.parse "socks5://user:pass@10.0.0.1:1080"
    => { _type = "proxyUrl"; scheme = "socks5"; authority = <authority>; }
*/
let
  errors = import ./internal/errors.nix;
  parsing = import ./internal/parse.nix;
  types = import ./internal/types.nix;
  urlForm = import ./internal/url-form.nix;
  authority = import ./authority.nix;
  dnsEndpoint = import ./dns-endpoint.nix;
  dnsName = import ./dns-name.nix;
  ipEndpoint = import ./ip-endpoint.nix;
  transport = import ./transport.nix;
  urlHost = import ./url-host.nix;

  # Closed registry of proxy schemes, `scheme -> { transport; secure; }`.
  # `secure` covers the client-to-proxy hop: only `https` encrypts it;
  # `socks5h`'s `h` means remote DNS, not encryption.
  mkScheme = secure: {
    transport = "tcp";
    inherit secure;
  };
  schemes = {
    http = mkScheme false;
    https = mkScheme true;
    socks4 = mkScheme false;
    socks4a = mkScheme false;
    socks5 = mkScheme false;
    socks5h = mkScheme false;
  };

  form = urlForm.authorityForm {
    typeName = "proxyUrl";
    inherit
      dnsEndpoint
      dnsName
      ipEndpoint
      schemes
      transport
      urlHost
      ;
  };

  mk =
    schemeValue: authorityValue:
    types.mkStrict "proxyUrl" {
      scheme = schemeValue;
      authority = authorityValue;
    };

  # ===== Parsing =====

  /*
    Parse a proxy URL: the detail parser of the parsing suite.

    `input`: `<scheme>://[userinfo@]host:port` text, optionally followed
    by a path of exactly `/`; the scheme is matched case-insensitively.

    Returns a tryResult holding a proxyUrl value, or the detail of the
    failure: an unknown scheme, an invalid authority, anything but `/`
    after the authority, or a missing port.
  */
  tryParseDetail =
    input:
    let
      schemeResult = form.splitKnownScheme input;
      canonicalScheme = schemeResult.value.scheme;
      inherit (schemeResult.value) rest;
    in
    if !schemeResult.success then
      schemeResult
    else
      let
        # No authority character is `/`, `?` or `#`, so the authority
        # ends at the first of them.
        authorityText = builtins.head (builtins.split "[/?#]" rest);
        after = parsing.stripPrefix authorityText rest;
        authorityResult = parsing.redactAuthorityError after (authority.tryParseDetail authorityText);
      in
      if !authorityResult.success then
        authorityResult
      else if after != "" && after != "/" then
        types.tryErr "nothing may follow the authority${
          parsing.quoteUnlessAt {
            separator = ": ";
            value = input;
          }
        }"
      else if authority.port authorityResult.value == null then
        types.tryErr "a proxy URL requires an explicit port${
          parsing.quoteUnlessAt {
            separator = ": ";
            value = input;
          }
        }"
      else
        types.tryOk (mk canonicalScheme authorityResult.value);

  parsers = form.parsingSuite tryParseDetail;

  /*
    Render a proxy URL as `<scheme>://<authority>`.

    `proxyUrl`: a proxyUrl value.

    Returns the text with the lowercase scheme.
  */
  toString =
    proxyUrl:
    let
      checked = form.argument "toString" proxyUrl;
    in
    "${checked.scheme}://${authority.toString checked.authority}";

  # ===== Construction =====

  /*
    Build a proxy URL from a scheme and an existing authority value.

    `schemeName`: a key of `schemes`, matched case-insensitively.
    `authorityValue`: an authority value that carries an explicit port.

    Returns a proxyUrl value with the scheme lowercased; throws on a
    non-string or unknown scheme, a non-authority value, or a missing port.
  */
  make =
    schemeName: authorityValue:
    let
      caller = "proxyUrl.make";
      canonicalScheme = form.resolveScheme caller schemeName;
      checked = errors.expectKind caller "authority" authorityValue;
    in
    builtins.seq canonicalScheme (
      if checked.port == null then
        errors.fail caller "a proxy URL requires an explicit port"
      else
        mk canonicalScheme checked
    );

  # ===== Comparison =====

  ordering = form.comparisonSuite (
    left: right: [ (authority.compare left.authority right.authority) ]
  );

  /*
    Test two proxy URLs for equality.

    `a`, `b`: values to compare.

    Returns true when the schemes match exactly (`socks5` differs from
    `socks5h`) and the authorities are equal, including userinfo; false
    for any other value.
  */
  eq = form.eqWith (a: b: authority.eq a.authority b.authority);
in
form.public
// {
  inherit
    eq
    make
    toString
    ;
}
// parsers
// ordering
