/*
  libnet.url

  Absolute hierarchical URL — `<scheme>://<authority>[/path][?query]
  [#fragment]`, where the authority is `[userinfo@]<host>[:port]`. The
  application-layer superset of `socketUrl`: `socketUrl` is an L4 socket
  address; `url` adds scheme-default ports, the path/query/fragment, and
  userinfo.

  Bounded: absolute hierarchical URLs only — no relative references, no
  opaque URIs (`mailto:`, `urn:`). Components are validated against their
  RFC 3986 grammars and stored as written, except that the hex digits of
  percent-encodings are uppercased (RFC 3986 §6.2.2.1, ADR 0020): no
  percent-decoding, other normalization, or relative resolution
  (`lib.escapeURL` exists for the encode direction). The host is the
  URL-authority host (RFC 3986 reg-name / IP-literal), looser than
  `libnet.host` — see `libnet.urlHost`. `userinfo` is kept opaque; note
  it may carry credentials. The authority is stored as a
  `libnet.authority` value, and `host`, `port` and `userinfo` read
  through it.

  Example:
    libnet.url.parse "https://user@example.com/p?q=1#f"
    => { _type = "url"; scheme = "https";
         authority = <authority user@example.com>; path = "/p";
         query = "q=1"; fragment = "f"; }
*/
let
  comparison = import ./internal/comparison.nix;
  errors = import ./internal/errors.nix;
  parsing = import ./internal/parse.nix;
  types = import ./internal/types.nix;
  urlForm = import ./internal/url-form.nix;
  authority = import ./authority.nix;
  dnsEndpoint = import ./dns-endpoint.nix;
  dnsName = import ./dns-name.nix;
  ipEndpoint = import ./ip-endpoint.nix;
  port = import ./port.nix;
  registry = import ./registry.nix;
  transport = import ./transport.nix;
  urlHost = import ./url-host.nix;

  mkPort = port.fromInt;
  wellKnownPorts = registry.ports;
  inherit (parsing) uppercasePercentEncodings;

  # Closed registry of URL schemes. Default ports are sourced from
  # registry.ports (the single source of truth for port numbers); this
  # table adds only the L4 transport and whether the scheme's protocol
  # encrypts the connection (`secure`). Schemes that ride another
  # service's port reference it (ws → http, wss → https, sftp → ssh).
  mkScheme = portNumber: transportName: secure: {
    defaultPort = portNumber;
    transport = transportName;
    inherit secure;
  };
  schemes = {
    http = mkScheme wellKnownPorts.tcp.http "tcp" false;
    https = mkScheme wellKnownPorts.tcp.https "tcp" true;
    ws = mkScheme wellKnownPorts.tcp.http "tcp" false;
    wss = mkScheme wellKnownPorts.tcp.https "tcp" true;
    ftp = mkScheme wellKnownPorts.tcp.ftp "tcp" false;
    ftps = mkScheme wellKnownPorts.tcp.ftps "tcp" true;
    sftp = mkScheme wellKnownPorts.tcp.ssh "tcp" true;
    tftp = mkScheme wellKnownPorts.udp.tftp "udp" false;
    ssh = mkScheme wellKnownPorts.tcp.ssh "tcp" true;
    telnet = mkScheme wellKnownPorts.tcp.telnet "tcp" false;
    rdp = mkScheme wellKnownPorts.tcp.rdp "tcp" false;
    vnc = mkScheme wellKnownPorts.tcp.vnc "tcp" false;
    ldap = mkScheme wellKnownPorts.tcp.ldap "tcp" false;
    ldaps = mkScheme wellKnownPorts.tcp.ldaps "tcp" true;
    postgres = mkScheme wellKnownPorts.tcp.postgres "tcp" false;
    mysql = mkScheme wellKnownPorts.tcp.mysql "tcp" false;
    mongodb = mkScheme wellKnownPorts.tcp.mongodb "tcp" false;
    redis = mkScheme wellKnownPorts.tcp.redis "tcp" false;
    amqp = mkScheme wellKnownPorts.tcp.amqp "tcp" false;
    amqps = mkScheme wellKnownPorts.tcp.amqps "tcp" true;
    mqtt = mkScheme wellKnownPorts.tcp.mqtt "tcp" false;
    mqtts = mkScheme wellKnownPorts.tcp.mqtts "tcp" true;
    git = mkScheme wellKnownPorts.tcp.git "tcp" false;
    svn = mkScheme wellKnownPorts.tcp.svn "tcp" false;
    rsync = mkScheme wellKnownPorts.tcp.rsync "tcp" false;
    coap = mkScheme wellKnownPorts.udp.coap "udp" false;
    coaps = mkScheme wellKnownPorts.udp.coaps "udp" true;
    irc = mkScheme wellKnownPorts.tcp.irc "tcp" false;
    ircs = mkScheme wellKnownPorts.tcp.ircs "tcp" true;
    xmpp = mkScheme wellKnownPorts.tcp.xmpp "tcp" false;
  };

  # The default and effective ports of a checked url.
  defaultPortOf = url: mkPort schemes.${url.scheme}.defaultPort;
  effectivePortOf = url: if url.authority.port != null then url.authority.port else defaultPortOf url;

  form = urlForm.authorityForm {
    typeName = "url";
    inherit
      dnsEndpoint
      dnsName
      ipEndpoint
      schemes
      transport
      urlHost
      ;
    effectivePort = effectivePortOf;
  };

  # Build a url from validated components, uppercasing the hex digits of
  # their percent-encodings (ADR 0020).
  mk =
    schemeValue: authorityValue: pathValue: queryValue: fragmentValue:
    types.mkStrict "url" {
      scheme = schemeValue;
      authority = authorityValue;
      path = uppercasePercentEncodings pathValue;
      query = uppercasePercentEncodings queryValue;
      fragment = uppercasePercentEncodings fragmentValue;
    };

  /*
    RFC 3986 grammars for the components after the authority. A pchar is
    unreserved / pct-encoded / sub-delims / ":" / "@"; a path is
    *( "/" *pchar ) (§3.3), and a query (§3.4) or fragment (§3.5) is
    *( pchar / "/" / "?" ). The bracket expressions admit only ASCII.
  */
  pchar = "[-A-Za-z0-9._~!$&'()*+,;=:@]|%[0-9A-Fa-f][0-9A-Fa-f]";

  isPath =
    text: text == "" || (parsing.startsWith "/" text && parsing.isRepetitionOf "${pchar}|/" text);
  isQuery = text: text == "" || parsing.isRepetitionOf "${pchar}|[/?]" text;

  # The detail for the first component outside its grammar, or null.
  # Omits the quoted value when the failing component or any later one
  # contains `@`, in case a raw `/`, `?` or `#` in userinfo ended the
  # authority early.
  componentError =
    pathValue: queryValue: fragmentValue:
    let
      fragmentTail = if fragmentValue == null then "" else fragmentValue;
      queryTail = (if queryValue == null then "" else queryValue) + fragmentTail;
      pathTail = pathValue + queryTail;
    in
    if !(isPath pathValue) then
      "invalid path${
        parsing.quoteUnlessAt {
          guarded = pathTail;
          separator = " ";
          value = pathValue;
        }
      }"
    else if queryValue != null && !(isQuery queryValue) then
      "invalid query${
        parsing.quoteUnlessAt {
          guarded = queryTail;
          separator = " ";
          value = queryValue;
        }
      }"
    else if fragmentValue != null && !(isQuery fragmentValue) then
      "invalid fragment${
        parsing.quoteUnlessAt {
          guarded = fragmentTail;
          separator = " ";
          value = fragmentValue;
        }
      }"
    else
      null;

  # ===== Parsing =====

  /*
    Parse an absolute URL: the detail parser of the parsing suite.

    `input`: `<scheme>://[userinfo@]host[:port][/path][?query][#fragment]`
    text; the scheme must be a key of `schemes` (matched
    case-insensitively).

    Returns a tryResult holding a url value, with the percent-encoding
    hex digits of its userinfo, path, query and fragment uppercase, or
    the detail of the failure, which keeps the detail of an authority
    failure unless text after the authority contains `@`.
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
        fragmentParts = parsing.splitOn "#" rest;
        beforeFragment = builtins.elemAt fragmentParts 0;
        fragmentValue =
          if builtins.length fragmentParts > 1 then
            builtins.concatStringsSep "#" (builtins.tail fragmentParts)
          else
            null;
        queryParts = parsing.splitOn "?" beforeFragment;
        beforeQuery = builtins.elemAt queryParts 0;
        queryValue =
          if builtins.length queryParts > 1 then
            builtins.concatStringsSep "?" (builtins.tail queryParts)
          else
            null;
        slashParts = parsing.splitOn "/" beforeQuery;
        authorityText = builtins.elemAt slashParts 0;
        pathValue =
          if builtins.length slashParts > 1 then
            "/" + builtins.concatStringsSep "/" (builtins.tail slashParts)
          else
            "";
        afterAuthority = parsing.stripPrefix authorityText rest;
        authorityResult = parsing.redactAuthorityError afterAuthority (
          authority.tryParseDetail authorityText
        );
        componentDetail = componentError pathValue queryValue fragmentValue;
      in
      if !authorityResult.success then
        authorityResult
      else if componentDetail != null then
        types.tryErr componentDetail
      else
        types.tryOk (mk canonicalScheme authorityResult.value pathValue queryValue fragmentValue);

  parsers = form.parsingSuite tryParseDetail;

  /*
    Render a URL back to text.

    `url`: a url value.

    Returns `<scheme>://<authority><path>[?query][#fragment]`, omitting the
    port when none was given, so parsed input round-trips.
  */
  toString =
    url:
    let
      checked = form.argument "toString" url;
      queryPart = if checked.query == null then "" else "?${checked.query}";
      fragmentPart = if checked.fragment == null then "" else "#${checked.fragment}";
    in
    "${checked.scheme}://${authority.toString checked.authority}${checked.path}${queryPart}${fragmentPart}";

  # ===== Construction =====

  /*
    Build a URL from its parts; pass a whole URL string to `parse`
    instead.

    `scheme`: a key of `schemes`, matched case-insensitively.
    `authority`: authority value; a null port means the scheme default.
    `path`: "" (default) or `/`-separated segments of RFC 3986 pchar,
    starting with `/`.
    `query`: query string without `?`, or null (default).
    `fragment`: fragment string without `#`, or null (default).

    The path, query and fragment must match the RFC 3986 grammars that
    `parse` checks, and are stored as `parse` stores them, with the hex
    digits of their percent-encodings uppercase.

    Returns a url value that `parse (toString …)` gives back; throws for
    a non-set argument, a missing or unexpected attribute, an unknown
    scheme, a non-authority authority, or a component that is not a
    string or is outside its grammar.
  */
  make =
    arguments:
    let
      caller = "url.make";
      checked = errors.expectFields caller {
        required = [
          "authority"
          "scheme"
        ];
        optional = [
          "fragment"
          "path"
          "query"
        ];
      } arguments;
      canonicalScheme = form.resolveScheme caller checked.scheme;
      authorityValue = errors.expectKind caller "authority" checked.authority;
      pathValue = errors.expectType caller "string" (checked.path or "");
      optionalString = errors.expect caller "string or null" (
        value: value == null || builtins.isString value
      );
      queryValue = optionalString (checked.query or null);
      fragmentValue = optionalString (checked.fragment or null);
      componentDetail = componentError pathValue queryValue fragmentValue;
    in
    builtins.seq canonicalScheme (
      if componentDetail != null then
        errors.fail caller componentDetail
      else
        mk canonicalScheme authorityValue pathValue queryValue fragmentValue
    );

  # ===== Accessors =====

  /*
    Get the default port of a URL's scheme.

    `url`: a url value.

    Returns the registry default as a port value.
  */
  defaultPort = url: defaultPortOf (form.argument "defaultPort" url);

  /*
    Get the port a URL connects to, filling in the scheme default.

    `url`: a url value.

    Returns the explicit port value, or the scheme's default port value.
  */
  effectivePort = url: effectivePortOf (form.argument "effectivePort" url);

  /*
    Get the path of a URL.

    `url`: a url value.

    Returns the path: "" or a string starting with `/`.
  */
  path = url: (form.argument "path" url).path;

  /*
    Get the query of a URL.

    `url`: a url value.

    Returns the query string without `?`, or null when absent.
  */
  query = url: (form.argument "query" url).query;

  /*
    Get the fragment of a URL.

    `url`: a url value.

    Returns the fragment string without `#`, or null when absent.
  */
  fragment = url: (form.argument "fragment" url).fragment;

  # ===== Comparison =====

  # The authority with the scheme default filled in, so `https://h` and
  # `https://h:443` compare alike.
  effectiveAuthority = url: url.authority // { port = effectivePortOf url; };

  # The path as compared: empty reads as `/` (RFC 3986 §6.2.3), so
  # `http://h` and `http://h/` compare alike.
  effectivePath = url: if url.path == "" then "/" else url.path;

  /*
    Test two URLs for equality. An omitted port equals the scheme
    default, so `https://h` equals `https://h:443`, and an empty path
    equals `/`, so `http://h` equals `http://h/`.

    `a`, `b`: values to compare.

    Returns true when the scheme, the authority with its effective port
    (userinfo exact), the path with empty read as `/`, query, and
    fragment all match; false for values of other kinds.
  */
  eq = form.eqWith (
    a: b:
    authority.eq (effectiveAuthority a) (effectiveAuthority b)
    && effectivePath a == effectivePath b
    && a.query == b.query
    && a.fragment == b.fragment
  );

  # Order by scheme, host, effective port, userinfo, path (empty read as
  # `/`), query, then fragment (null userinfo, query, or fragment first).
  # The operands are checked first, so the delegated comparison cannot
  # fail and name itself.
  ordering = form.comparisonSuite (
    left: right: [
      (authority.compare (effectiveAuthority left) (effectiveAuthority right))
      (comparison.order (effectivePath left) (effectivePath right))
      (comparison.optional comparison.order left.query right.query)
      (comparison.optional comparison.order left.fragment right.fragment)
    ]
  );
in
form.public
// {
  inherit
    defaultPort
    effectivePort
    eq
    fragment
    make
    path
    query
    toString
    ;
}
// parsers
// ordering
