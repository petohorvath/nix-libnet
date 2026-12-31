/*
  libnet.ip

  Unified IPv4/IPv6 dispatch. Auto-detects the family from input
  (strings containing ':' go to ipv6) and forwards predicates,
  comparisons, and arithmetic to the underlying family module.

  Example:
    libnet.ip.parse "192.0.2.1"    # tagged ipv4
    libnet.ip.parse "2001:db8::1"  # tagged ipv6

    libnet.ip.version (libnet.ip.parse "::1")
    => 6
*/
let
  address = import ./internal/address.nix;
  comparison = import ./internal/comparison.nix;
  errors = import ./internal/errors.nix;
  ipv4 = import ./ipv4.nix;
  ipv6 = import ./ipv6.nix;
  parsing = import ./internal/parse.nix;
  types = import ./internal/types.nix;

  # An address argument of `function`, which throws for any other kind.
  ipArgument = function: errors.expect "ip.${function}" "ipv4 or ipv6 value" types.isIp;

  # Call the family's implementation for the public function `function`,
  # which throws for an argument that is not an address.
  dispatch =
    function: onIpv4: onIpv6: ip:
    if types.isIpv4 (ipArgument function ip) then onIpv4 ip else onIpv6 ip;

  # ===== Parsing =====

  /*
    Parse an address of either family when the family is not known in
    advance: the detail parser of the parsing suite.

    `input`: address string; any ':' selects IPv6, otherwise IPv4.

    Returns a tryResult whose `value` is an ipv4 or ipv6 value, or whose
    `error` is the detail of the family parser. Colon text that is not
    plausibly IPv6 names the syntax it belongs to instead: a bracketed
    literal, or a host other than an IPv6 group followed by a port.
  */
  tryParseDetail =
    input:
    if parsing.countOccurrences ":" input > 0 then
      let
        ipv6Result = ipv6.tryParseDetail input;
        parts = parsing.splitOn ":" input;
        isHostAndPort =
          builtins.length parts == 2
          && parsing.hexGroup (builtins.head parts) == null
          && parsing.isRepetitionOf "[0-9]" (builtins.elemAt parts 1);
      in
      if ipv6Result.success then
        ipv6Result
      else if parsing.startsWith "[" input then
        types.tryErr "\"${input}\" is bracketed, which is URL and endpoint syntax"
      else if isHostAndPort then
        types.tryErr "\"${input}\" reads as host:port, which is endpoint syntax"
      else
        ipv6Result
    else
      ipv4.tryParseDetail input;

  parsers = parsing.suite "ip" tryParseDetail;

  /*
    Format an address of either family in its canonical text form.

    `ip`: ipv4 or ipv6 value.

    Returns the family's canonical string; throws for any other value.
  */
  toString = dispatch "toString" ipv4.toString ipv6.toString;

  /*
    Report the family of an address.

    `ip`: ipv4 or ipv6 value.

    Returns 4 or 6; throws for any other value.
  */
  version = dispatch "version" (_: 4) (_: 6);

  # ===== Bytes =====

  /*
    Split an address of either family into its bytes, most significant
    first.

    `ip`: ipv4 or ipv6 value.

    Returns 4 bytes for IPv4 or 16 for IPv6, each in [0, 255]; throws for
    any other value.
  */
  toBytes = dispatch "toBytes" ipv4.toBytes ipv6.toBytes;

  /*
    Build an address from its bytes, most significant first, picking the
    family from the length. Sixteen bytes always build an IPv6 address,
    an IPv4-mapped one included, so `fromBytes (toBytes ip)` returns `ip`;
    `ipv6.toIpv4` unmaps one.

    `bytes`: list of 4 or 16 integers, each in [0, 255].

    Returns an IPv4 value for 4 bytes or an IPv6 value for 16; throws on
    any other length or an invalid byte.
  */
  fromBytes =
    bytes:
    let
      length = builtins.length (errors.expectType "ip.fromBytes" "list" bytes);
    in
    if length == 4 then
      address.ipv4.fromBytes "ip.fromBytes" bytes
    else if length == 16 then
      address.ipv6.fromBytes "ip.fromBytes" bytes
    else
      errors.fail "ip.fromBytes" "expected 4 or 16 bytes, got ${builtins.toString length}";

  /*
    Structural check for a tagged address of either family.

    `value`: any value.

    Returns true for ipv4 and ipv6 values.
  */
  is = value: types.isIp value;

  /*
    Structural check for a tagged IPv4 address.

    `value`: any value.

    Returns true only for ipv4 values.
  */
  isIpv4 = value: types.isIpv4 value;

  /*
    Structural check for a tagged IPv6 address.

    `value`: any value.

    Returns true only for ipv6 values.
  */
  isIpv6 = value: types.isIpv6 value;

  # ===== Forwarded predicates =====

  # The seven address-classification predicates forwarded by `ip` and by
  # address-bearing namespaces (`interfaceAddress`, `ipEndpoint`,
  # `ipBindpoint`).
  predicateNames = [
    "isBogon"
    "isDocumentation"
    "isGlobal"
    "isLinkLocal"
    "isLoopback"
    "isMulticast"
    "isUnspecified"
  ];

  /*
    Classification predicates dispatched to the address's family:
    `isLoopback`, `isUnspecified`, `isLinkLocal`, `isMulticast`,
    `isDocumentation`, `isGlobal`, and `isBogon`.

    `ip`: ipv4 or ipv6 value.

    Each returns a Boolean using the family's rules; throws for any other
    value.
  */
  predicates = builtins.listToAttrs (
    map (name: {
      inherit name;
      value = dispatch name ipv4.${name} ipv6.${name};
    }) predicateNames
  );

  /*
    Format an address as its reverse-DNS name.

    `ip`: ipv4 or ipv6 value.

    Returns an in-addr.arpa or ip6.arpa name; throws for any other value.
  */
  toArpa = dispatch "toArpa" ipv4.toArpa ipv6.toArpa;

  /*
    Not public API: address-bearing namespaces (`interfaceAddress`,
    `ipEndpoint`, `ipBindpoint`) call this to forward the seven
    classification predicates and `toArpa` through `ip`, and `default.nix`
    removes it from `libnet` (ADR 0024).

    `typeName`: tag and public namespace name used in argument-kind
    errors.
    `nullable`: when true, a null `.address` returns false for the seven
    classification predicates and throws for `toArpa`.
  */
  forwardAddressPredicates =
    {
      typeName,
      nullable ? false,
    }:
    let
      argument = function: errors.expectKind "${typeName}.${function}" typeName;
      forwardPredicate =
        name: value:
        let
          checked = argument name value;
          inherit (checked) address;
        in
        if nullable && address == null then false else predicates.${name} address;
      forwardedPredicates = builtins.listToAttrs (
        map (name: {
          inherit name;
          value = forwardPredicate name;
        }) predicateNames
      );
    in
    forwardedPredicates
    // {
      toArpa =
        value:
        let
          checked = argument "toArpa" value;
          inherit (checked) address;
        in
        if nullable && address == null then
          errors.fail "${typeName}.toArpa" "null address has no reverse-DNS form"
        else
          toArpa address;
    };

  # ===== Comparison (lenient cross-family) =====

  # IPv4 before IPv6, then by address. The operands are checked first, so
  # the family comparison cannot fail and name itself.
  compareFor =
    function: a: b:
    comparison.byRank (address: if types.isIpv4 address then 0 else 1) (
      left: right: if types.isIpv4 left then ipv4.compare left right else ipv6.compare left right
    ) (ipArgument function a) (ipArgument function b);

  ordering = comparison.suite compareFor;

  /*
    Test two addresses for equality; different families are never equal.

    `a`, `b`: ipv4 or ipv6 values.

    Returns a Boolean.
  */
  eq =
    a: b:
    if types.isIpv4 a && types.isIpv4 b then
      ipv4.eq a b
    else if types.isIpv6 a && types.isIpv6 b then
      ipv6.eq a b
    else
      false;

  # ===== Arithmetic (dispatched) =====

  # The families share their arithmetic with `ip`, which runs it under
  # the `ip` function's name so its errors name the function the caller
  # called.

  /*
    Offset an address within its family.

    `n`: integer offset; may be negative.
    `ip`: ipv4 or ipv6 value.

    Returns an address of the same family; throws on overflow, underflow,
    or a non-address value.
  */
  add = n: dispatch "add" (address.ipv4.add "ip.add" n) (address.ipv6.add "ip.add" n);

  /*
    Offset an address downward within its family.

    `n`: integer to subtract; may be negative.
    `ip`: ipv4 or ipv6 value.

    Returns an address of the same family; throws on overflow, underflow,
    or a non-address value.
  */
  sub = n: dispatch "sub" (address.ipv4.sub "ip.sub" n) (address.ipv6.sub "ip.sub" n);

  /*
    Step to the following address in the same family.

    `ip`: ipv4 or ipv6 value.

    Returns an address of the same family; throws past the family's highest
    address or for a non-address value.
  */
  next = dispatch "next" (address.ipv4.add "ip.next" 1) (address.ipv6.add "ip.next" 1);

  /*
    Step to the preceding address in the same family.

    `ip`: ipv4 or ipv6 value.

    Returns an address of the same family; throws below the family's lowest
    address or for a non-address value.
  */
  prev = dispatch "prev" (address.ipv4.sub "ip.prev" 1) (address.ipv6.sub "ip.prev" 1);

  /*
    Measure the distance between two addresses of the same family.

    `a`, `b`: ipv4 or ipv6 values of one family.

    Returns `b - a` as an integer; throws when the families differ or the
    distance does not fit in a Nix int.
  */
  diff =
    a: b:
    let
      left = ipArgument "diff" a;
      right = ipArgument "diff" b;
    in
    if left._type != right._type then
      errors.fail "ip.diff" "cross-family difference is undefined"
    else if types.isIpv4 left then
      address.ipv4.diff "ip.diff" left right
    else
      address.ipv6.diff "ip.diff" left right;
in
{
  inherit
    add
    diff
    eq
    fromBytes
    is
    isIpv4
    isIpv6
    next
    prev
    sub
    toArpa
    toBytes
    toString
    version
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
  # Not public API: the namespaces built on this one call these to report
  # parse failures under their own names and forward address predicates
  # through `ip`; `default.nix` removes both from `libnet` (ADR 0024).
  inherit
    forwardAddressPredicates
    tryParseDetail
    ;
}
// predicates
