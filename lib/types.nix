/*
  libnet.types

  NixOS option-type integration. Exposes a `libnet.types.<name>`
  option type for each libnet value — backed by that value's
  parser and paired with a `.mk` coercer that validates its input.
  The `types` attrset below is the authoritative list.

  Requires `nixpkgs.lib`. This and `lib/with-lib.nix` are the only
  files allowed to consume injected lib; reach this module only
  through `libnet.withLib pkgs.lib`.

  Example:
    (libnet.withLib pkgs.lib).types.mac.mk "02-00-00-00-00-0A"
    => "02:00:00:00:00:0a"
*/
{ core, lib }:
let
  errors = import ./internal/errors.nix;
  parsing = import ./internal/parse.nix;
  internalTypes = import ./internal/types.nix;

  /*
    Give an option type the identity of a libnet type: its name, its
    documentation, and a functor under which two declarations of the same
    libnet type merge to that type, while two different types conflict.
    The default functor would look the type up as `lib.types.<name>`, and
    `coercedTo` refuses to merge at all.

    `typeName`: libnet type name, such as `vlanId`.
    `description`: article-less noun phrase, as nixpkgs writes its own,
    so that `listOf` reads "list of <description>".
    `type`: the option type, extended with `mk`.

    Returns `type` under that identity.
  */
  withIdentity =
    { typeName, description }:
    type:
    let
      self = type // {
        name = typeName;
        inherit description;
        descriptionClass = "noun";
        functor = lib.types.defaultFunctor typeName // {
          type = self;
        };
        typeMerge = lib.types.defaultTypeMerge self.functor;
      };
    in
    self;

  /*
    A namespace's `tryParse` with the `libnet.<namespace>.parse: ` prefix
    stripped from its error, so `mk` can report the detail under its own
    name. It wraps `tryParse` rather than `tryParseDetail` so that the
    empty and non-string inputs keep their shared wording.

    `namespaceName`: a key of `core`, such as `ipv4`.
    `input`: candidate string.

    Returns a tryResult.
  */
  detailParser =
    namespaceName: input:
    let
      result = core.${namespaceName}.tryParse input;
      prefix = errors.message "${namespaceName}.parse" "";
    in
    if result.success then result else result // { error = parsing.stripPrefix prefix result.error; };

  /*
    Restrict a detail parser to one address family, failing for a value
    of the other family.

    `kind`: what the namespace reads, such as `CIDR`.
    `namespaceName`: a key of `core` whose values have `version`,
    such as `cidr`.
    `version`: the accepted family, `4` or `6`.
    `input`: candidate string.

    Returns a tryResult.
  */
  restrictFamily =
    {
      kind,
      namespaceName,
      version,
    }:
    input:
    let
      result = detailParser namespaceName input;
      family = v: "IPv${toString v}";
      other = if version == 4 then 6 else 4;
    in
    if !result.success || core.${namespaceName}.version result.value == version then
      result
    else
      internalTypes.tryErr "\"${input}\" is an ${family other} ${kind}, not an ${family version} ${kind}";

  /*
    Build a string option type whose values a libnet parser accepts.
    Values merge to their canonical text (ADR 0023), so two spellings of
    one value merge and option values compare as strings; consumers parse
    them when they need structure.

    `typeName`: option type name, also used in `mk` error messages.
    `description`: article-less noun phrase for generated option
    documentation.
    `namespaceName`: the key of `core` that parses and prints the
    value; defaults to `typeName`.
    `family`: `{ kind, version }` to accept one address family only,
    through `restrictFamily`, or `null` to accept every value of the
    namespace.

    Returns a nixpkgs option type extended with `mk`.
  */
  mkStringType =
    typeName:
    {
      description,
      namespaceName ? typeName,
      family ? null,
    }:
    let
      parser =
        if family == null then
          detailParser namespaceName
        else
          restrictFamily (family // { inherit namespaceName; });
      # Only called on a definition that `check` has accepted.
      canonicalText = input: core.${namespaceName}.toString (parser input).value;
    in
    withIdentity { inherit typeName description; } (
      lib.types.mkOptionType {
        name = typeName;
        check = value: builtins.isString value && (parser value).success;
        # Merge to the canonical text that every definition shares. On a
        # conflict, `mergeEqualOption` reports the first definition and the
        # first that differs from it in canonical text, both as written.
        merge =
          loc: defs:
          let
            first = builtins.head defs;
            firstText = canonicalText first.value;
            conflict = lib.findFirst (def: canonicalText def.value != firstText) null (builtins.tail defs);
          in
          if conflict == null then
            firstText
          else
            lib.options.mergeEqualOption loc [
              first
              conflict
            ];
      }
      // {
        /*
          Validate a string against this option type, so `default` and
          `example` values fail early instead of during module evaluation.

          `input`: candidate string.

          Returns the canonical text of `input`, the value an option merges
          to; throws when it is not a string or does not parse, with the
          parser's detail.
        */
        mk =
          input:
          let
            caller = "types.${typeName}.mk";
            result = parser (errors.expectType caller "string" input);
          in
          if result.success then
            core.${namespaceName}.toString result.value
          else
            errors.fail caller result.error;
      }
    );

  /*
    Build an integer option type for a bounded integer. It accepts an
    integer or its decimal string and merges to an integer, validating
    both forms with the same `isValid` the core parsers use.

    `typeName`: option type name, used in `mk` error messages, and the
    key of its bounded-integer namespace in `core`, such as `vlanId`.
    `label`: what the integer is, such as `VLAN ID`, for the description.

    Returns a nixpkgs option type extended with `mk`.
  */
  mkIntType =
    typeName: label:
    let
      scalar = core.${typeName};
      # An integer is valid when its decimal text is, so text and
      # integer definitions share one validator.
      isValidInt = value: builtins.isInt value && scalar.isValid (toString value);
      parser = detailParser typeName;
      fromString = input: scalar.toInt (scalar.parse input);
    in
    withIdentity
      {
        inherit typeName;
        description = "${label} (${toString scalar.minValue}–${toString scalar.maxValue}, integer or decimal string)";
      }
      (
        lib.types.coercedTo
          (lib.types.addCheck lib.types.str scalar.isValid // { description = "decimal string"; })
          fromString
          (lib.types.addCheck (lib.types.ints.between scalar.minValue scalar.maxValue) isValidInt)
        // {
          /*
            Validate a value against this option type, so `default` and
            `example` values fail early instead of during module evaluation.

            `value`: integer within the scalar's inclusive bounds, or its
            decimal string.

            Returns the integer; throws on any other type or on an invalid
            or out-of-range value, with the parser's detail for a string.
          */
          mk =
            value:
            let
              caller = "types.${typeName}.mk";
              result = parser value;
            in
            if builtins.isInt value then
              (
                if isValidInt value then
                  value
                else
                  errors.fail caller "out of range [${toString scalar.minValue}, ${toString scalar.maxValue}]: ${toString value}"
              )
            else if builtins.isString value then
              (if result.success then scalar.toInt result.value else errors.fail caller result.error)
            else
              errors.fail caller "expected int or string, got ${errors.describe value}";
        }
      );

  stringTypeSpecs = {
    ipv4.description = "IPv4 address (dotted-quad)";
    ipv6.description = "IPv6 address";
    ip.description = "IP address (IPv4 or IPv6)";
    mac.description = "MAC address (EUI-48, colon/hyphen/dot/bare)";
    cidr.description = "CIDR block (address/prefix, host bits zero)";
    ipv4Cidr = {
      namespaceName = "cidr";
      description = "IPv4 CIDR block";
      family = {
        kind = "CIDR";
        version = 4;
      };
    };
    ipv6Cidr = {
      namespaceName = "cidr";
      description = "IPv6 CIDR block";
      family = {
        kind = "CIDR";
        version = 6;
      };
    };
    portRange.description = "port range (80 or 5500-6000)";
    ipEndpoint.description = "IP endpoint (addr:port or [ipv6]:port)";
    dnsEndpoint.description = "DNS-name endpoint (name:port; not an IP literal)";
    endpoint.description = "endpoint (IP or DNS name with port, or Unix socket)";
    unixSocket.description = "Unix domain socket (absolute path or @abstract name)";
    socketUrl.description = "socket URL (<scheme>://<endpoint>; scheme tcp/udp/sctp/unix)";
    bindUrl.description = "bind URL (<scheme>://<bindpoint>; scheme tcp/udp/sctp/unix)";
    secureSocketUrl.description = "TLS-secured socket URL (<scheme>://<endpoint>; scheme tls/ssl/dtls/quic)";
    url.description = "URL (<scheme>://<host>[:port][/path][?query][#fragment])";
    urlHost.description = "URL-authority host (RFC 3986 IP-literal or reg-name; looser than host)";
    regName.description = "RFC 3986 registered name (a URL host that is not an IP literal)";
    authority.description = "URL authority ([userinfo@]host[:port])";
    proxyUrl.description = "proxy URL (<scheme>://[user@]host:port; http/https/socks4/4a/5/5h)";
    ipBindpoint.description = "IP bind target ([addr]:port[-end])";
    bindpoint.description = "bind target (IP [addr]:port[-end] or Unix socket path)";
    ipRange.description = "IP address range (from-to)";
    interfaceAddress.description = "interface address (address/prefix)";
    ipv4InterfaceAddress = {
      namespaceName = "interfaceAddress";
      description = "IPv4 interface address";
      family = {
        kind = "interface address";
        version = 4;
      };
    };
    ipv6InterfaceAddress = {
      namespaceName = "interfaceAddress";
      description = "IPv6 interface address";
      family = {
        kind = "interface address";
        version = 6;
      };
    };
    interfaceName.description = "Linux interface name (ifname; kernel dev_valid_name parity)";
    transport.description = "transport protocol (tcp, udp, sctp)";
    hostname.description = "RFC 1123 hostname (single label, 1–63 chars)";
    domain.description = "DNS domain name (>=2 labels, RFC 1123 syntax, total <=253 chars)";
    dnsName.description = "DNS name (hostname or domain; not an IP literal)";
    host.description = "host (IP address, hostname or domain)";
  };

  intTypeSpecs = {
    port = "port";
    vlanId = "VLAN ID";
    mtu = "MTU";
    icmpType = "ICMP type";
  };
in
{
  types = builtins.mapAttrs mkStringType stringTypeSpecs // builtins.mapAttrs mkIntType intTypeSpecs;
}
