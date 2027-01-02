/*
  libnet.unixSocket

  A Unix domain socket address — a complete connection target with no
  port (the path IS the address). Symmetric: the same value is used to
  bind (listen) and to dial (connect). A peer of `ipEndpoint` /
  `dnsEndpoint` at the complete-target level, and a member of both the
  `endpoint` and `bindpoint` unions.

  Two forms:
  - pathname: an absolute filesystem path (`/run/foo.sock`), ≤ 107
    bytes (Linux `sun_path` is 108 bytes including the NUL terminator).
  - abstract: a Linux abstract-namespace name shown with a leading `@`
    (`@foo`); the `@` stands for the leading NUL byte, so the displayed
    form is ≤ 108 bytes.

  Both forms reject ASCII control characters (0x00–0x1f and 0x7f) so a
  validated value cannot break out of a line-based configuration file.
  Spaces and non-ASCII bytes stay valid and still need quoting by
  consumers that write the text into a shell or configuration format.

  No port, no arithmetic. Comparison is byte-wise on the path
  (case-sensitive — filesystem paths are).

  Example:
    libnet.unixSocket.parse "/run/postgresql/.s.PGSQL.5432"
    => { _type = "unixSocket"; value = "/run/postgresql/.s.PGSQL.5432"; }

    libnet.unixSocket.isAbstract (libnet.unixSocket.parse "@foo")
    => true
*/
let
  comparison = import ./internal/comparison.nix;
  errors = import ./internal/errors.nix;
  types = import ./internal/types.nix;
  parsing = import ./internal/parse.nix;

  # Linux sun_path is a 108-byte buffer. Pathname sockets need a NUL
  # terminator (path ≤ 107); an abstract socket spends the first byte
  # on the leading NUL the `@` represents (displayed form ≤ 108).
  pathnameMaxLength = 107;
  abstractMaxLength = 108;

  mk = value: {
    _type = "unixSocket";
    inherit value;
  };

  # Unwrap the socket argument of `function`, throwing for any other kind.
  valueOf =
    function: unixSocket: (errors.expectKind "unixSocket.${function}" "unixSocket" unixSocket).value;

  /*
    A control character, such as a newline, would end the line of the
    configuration that the socket is written into. `[[:cntrl:]]` in Nix
    uses the C locale, matching ASCII 0x00–0x1f and 0x7f without
    rejecting non-ASCII bytes.
  */
  hasControlCharacter = input: builtins.length (builtins.split "[[:cntrl:]]" input) > 1;

  hasPathnameShape =
    input:
    let
      length = builtins.stringLength input;
    in
    parsing.startsWith "/" input && length >= 2 && length <= pathnameMaxLength;

  hasAbstractShape =
    input:
    let
      length = builtins.stringLength input;
    in
    parsing.startsWith "@" input && length >= 2 && length <= abstractMaxLength;

  # ===== Parsing =====

  /*
    Parse a Unix socket address: the detail parser of the parsing suite.

    `input`: an absolute path `/...` (2–107 bytes) or an abstract name
    `@...` (2–108 bytes), with no ASCII control characters (0x00–0x1f,
    0x7f). Spaces and non-ASCII bytes are accepted; consumers still need
    to quote them where their output format requires it.

    Returns a tryResult holding a unixSocket value, or the detail of the
    failure.
  */
  tryParseDetail =
    input:
    if !(hasPathnameShape input || hasAbstractShape input) then
      types.tryErr "invalid socket \"${input}\" (expected an absolute path '/...' (<=107 bytes) or an abstract name '@...' (<=108 bytes))"
    else if hasControlCharacter input then
      types.tryErr "socket contains an ASCII control character: \"${input}\""
    else
      types.tryOk (mk input);

  parsers = parsing.suite "unixSocket" tryParseDetail;

  /*
    Render a Unix socket as its path.

    `unixSocket`: unixSocket value.

    Returns the path verbatim, with a leading `@` for abstract sockets;
    spaces and non-ASCII bytes are not escaped and still need quoting by
    the consumer.
  */
  toString = valueOf "toString";

  # ===== Predicates =====

  /*
    Check whether a value is a unixSocket value.

    `value`: any value; non-attrsets are accepted and yield false.

    Returns true for an attrset tagged `_type = "unixSocket"`, false
    otherwise; other fields are not checked.
  */
  is = value: types.hasTag "unixSocket" value;

  /*
    Check whether a Unix socket is a filesystem pathname socket.

    `unixSocket`: unixSocket value.

    Returns true when the path starts with `/`.
  */
  isPathname = unixSocket: parsing.startsWith "/" (valueOf "isPathname" unixSocket);

  /*
    Check whether a Unix socket is in the Linux abstract namespace.

    `unixSocket`: unixSocket value.

    Returns true when the path starts with `@`.
  */
  isAbstract = unixSocket: parsing.startsWith "@" (valueOf "isAbstract" unixSocket);

  # ===== Comparison =====
  #
  # Byte-wise on the path; case-sensitive (filesystem paths are). Each
  # ordering function passes its own name, which its errors report.

  compareFor =
    function: a: b:
    comparison.order (valueOf function a) (valueOf function b);

  ordering = comparison.suite compareFor;

  /*
    Compare two Unix sockets for equality.

    `a`, `b`: unixSocket values.

    Returns true when both carry the same type tag and path.
  */
  eq = a: b: types.bothHaveTag "unixSocket" a b && a.value == b.value;
in
{
  inherit
    eq
    is
    isAbstract
    isPathname
    toString
    ;
  inherit (parsers)
    isValid
    parse
    tryParse
    ;
  inherit (ordering)
    compare
    ge
    gt
    le
    lt
    max
    min
    ;
  # Not public API: the namespaces built on this one call it to report
  # its failures under their own names, and `default.nix` removes it
  # from `libnet` (ADR 0024).
  inherit tryParseDetail;
}
