/*
  Internal: shared implementation for bounded URL forms (ADR 0011, ADR
  0024).

  `targetForm` builds the 2-field `{ _type; scheme; <targetField>; }`
  namespaces (`socketUrl`, `bindUrl`, `secureSocketUrl`).
  `authorityForm` provides the shared core, forwarded authority
  accessors, and single-parse `toEndpoint` for `proxyUrl` and `url`.

  Imports only `lib/internal/` modules; public dependencies such as
  `transport`, `endpoint`, `bindpoint`, `ipEndpoint`, `dnsEndpoint`,
  `dnsName`, and `urlHost` are passed in by the caller.
*/
let
  comparison = import ./comparison.nix;
  errors = import ./errors.nix;
  parsing = import ./parse.nix;
  types = import ./types.nix;

  # Shared scheme registry for `socketUrl` and `bindUrl` so `bindUrl`
  # does not import `socketUrl`.
  socketSchemes = {
    sctp = {
      transport = "sctp";
      secure = false;
    };
    tcp = {
      transport = "tcp";
      secure = false;
    };
    udp = {
      transport = "udp";
      secure = false;
    };
    unix = {
      transport = null;
      secure = false;
    };
  };

  socketSchemeHint = "expected tcp, udp, sctp, or unix";

  defaultSchemeHint =
    schemes:
    let
      names = builtins.attrNames schemes;
      count = builtins.length names;
      lastIndex = count - 1;
    in
    if count == 0 then
      throw "libnet.internal.urlForm: schemes must not be empty"
    else if count == 1 then
      "expected ${builtins.head names}"
    else if count == 2 then
      "expected ${builtins.elemAt names 0} or ${builtins.elemAt names 1}"
    else
      "expected ${builtins.concatStringsSep ", " (builtins.genList (builtins.elemAt names) lastIndex)}, or ${builtins.elemAt names lastIndex}";

  # Build the shared scheme core for a URL form: scheme canonicalization,
  # splitting, constructor validation, predicates/accessors, and suite
  # wiring.
  mkCore =
    {
      typeName,
      schemes,
      inputSpellings ? { },
      schemeHint ? null,
      transport,
    }:
    let
      resolvedHint = if schemeHint != null then schemeHint else defaultSchemeHint schemes;

      canonicalizeScheme =
        schemeName:
        let
          lowered = parsing.toLowerAscii schemeName;
        in
        inputSpellings.${lowered} or lowered;

      argument = function: errors.expectKind "${typeName}.${function}" typeName;

      splitKnownScheme = parsing.splitKnownScheme {
        canonicalize = canonicalizeScheme;
        inherit schemes;
        hint = resolvedHint;
      };

      resolveScheme =
        caller: schemeName:
        let
          schemeText = errors.expectType caller "string" schemeName;
          canonicalScheme = canonicalizeScheme schemeText;
        in
        if schemes ? ${canonicalScheme} then
          canonicalScheme
        else
          errors.fail caller "unknown scheme${
            parsing.quoteUnlessAt {
              separator = " ";
              value = schemeText;
            }
          } (${resolvedHint})";

      parsingSuite = tryParseDetail: parsing.suite typeName tryParseDetail;

      comparisonSuite =
        compareRest:
        comparison.suite (
          function: a: b:
          let
            left = argument function a;
            right = argument function b;
          in
          comparison.lexicographic ([ (comparison.order left.scheme right.scheme) ] ++ compareRest left right)
        );

      eqWith =
        eqRest: a: b:
        types.bothHaveTag typeName a b && a.scheme == b.scheme && eqRest a b;

      /*
        Recognize a constructed value by its tag without forcing its
        fields.

        `value`: any value.

        Returns true when `value` carries the kind's `_type` tag.
      */
      is = value: types.hasTag typeName value;

      /*
        Get the canonical lowercase scheme of a URL-form value.

        `value`: value of the kind.

        Returns the scheme string.
      */
      scheme = value: (argument "scheme" value).scheme;

      /*
        Check whether the value's scheme is secure, per its scheme
        registry.

        `value`: value of the kind.

        Returns a Boolean.
      */
      isSecure = value: schemes.${(argument "isSecure" value).scheme}.secure;

      /*
        Get the transport derived from the value's scheme.

        `value`: value of the kind.

        Returns a transport value, or null when the scheme has no
        transport.
      */
      transportAccessor =
        value:
        let
          transportName = schemes.${(argument "transport" value).scheme}.transport;
        in
        if transportName == null then null else transport.parse transportName;
    in
    {
      inherit
        argument
        canonicalizeScheme
        comparisonSuite
        eqWith
        parsingSuite
        resolveScheme
        splitKnownScheme
        ;
      schemeHint = resolvedHint;
      public = {
        inherit
          is
          isSecure
          scheme
          schemes
          ;
        transport = transportAccessor;
      };
    };

  # Build a complete 2-field URL-form namespace (`{ _type; scheme;
  # <targetField>; }`), used by `socketUrl`, `bindUrl`, and
  # `secureSocketUrl`.
  targetForm =
    {
      typeName,
      schemes,
      inputSpellings ? { },
      schemeHint ? null,
      targetField,
      target,
      unixCoupling ? false,
      anyTargetDescription ? null,
      networkTargetDescription ? "ipEndpoint or dnsEndpoint value",
      networkParseShape ? "host:port",
      transport,
    }:
    let
      core = mkCore {
        inherit
          inputSpellings
          schemeHint
          schemes
          transport
          typeName
          ;
      };

      resolvedAnyTargetDescription =
        if anyTargetDescription != null then
          anyTargetDescription
        else
          "${networkTargetDescription} or unixSocket value";

      mk =
        canonicalScheme: targetValue:
        types.mkStrict typeName {
          scheme = canonicalScheme;
          ${targetField} = targetValue;
        };

      tryParseDetail =
        input:
        let
          schemeResult = core.splitKnownScheme input;
          canonicalScheme = schemeResult.value.scheme;
          inherit (schemeResult.value) rest;
        in
        if !schemeResult.success then
          schemeResult
        else
          let
            targetResult = target.tryParseDetail rest;
            targetValue = targetResult.value;
          in
          if !targetResult.success then
            targetResult
          else if unixCoupling && canonicalScheme == "unix" then
            if target.isUnixSocket targetValue then
              types.tryOk (mk canonicalScheme targetValue)
            else
              types.tryErr "'unix://' requires a socket path: \"${input}\""
          else if target.isUnixSocket targetValue then
            types.tryErr "'${canonicalScheme}://' requires ${networkParseShape}, not a socket path: \"${input}\""
          else
            types.tryOk (mk canonicalScheme targetValue);

      parsers = core.parsingSuite tryParseDetail;

      /*
        Render the URL-form value in canonical `<scheme>://<target>` form.

        `value`: value of the kind.

        Returns the canonical string.
      */
      toString =
        value:
        let
          checked = core.argument "toString" value;
        in
        "${checked.scheme}://${target.toString checked.${targetField}}";

      /*
        Build a value from a scheme string and an already-parsed target.

        `schemeName`: known scheme, matched case-insensitively.
        `targetValue`: compatible target value.

        Returns a tagged value; throws on invalid scheme or target.
      */
      make =
        schemeName: targetValue:
        let
          caller = "${typeName}.make";
          canonicalScheme = core.resolveScheme caller schemeName;
        in
        if unixCoupling then
          let
            checked = errors.expect caller resolvedAnyTargetDescription target.is targetValue;
            expectedForScheme =
              if canonicalScheme == "unix" then "unixSocket value" else networkTargetDescription;
          in
          if (canonicalScheme == "unix") != target.isUnixSocket checked then
            errors.fail caller "expected ${expectedForScheme} for scheme \"${canonicalScheme}\", got ${errors.describe checked}"
          else
            mk canonicalScheme checked
        else
          builtins.seq canonicalScheme (
            mk canonicalScheme (
              errors.expect caller networkTargetDescription (
                value: target.is value && !(target.isUnixSocket value)
              ) targetValue
            )
          );

      ordering = core.comparisonSuite (
        left: right: [ (target.compare left.${targetField} right.${targetField}) ]
      );

      /*
        Compare two values for equality of tag, scheme, and target.

        `a`, `b`: values to compare.

        Returns a Boolean; false across kinds.
      */
      eq = core.eqWith (a: b: target.eq a.${targetField} b.${targetField});

      unixExports =
        if unixCoupling then
          {
            /*
              Check whether the value uses the `unix` scheme.

              `value`: value of the kind.

              Returns a Boolean.
            */
            isUnix = value: (core.argument "isUnix" value).scheme == "unix";
          }
        else
          { };
    in
    core.public
    // {
      inherit
        eq
        make
        toString
        ;
      /*
        Get the target component of the value.

        `value`: value of the kind.

        Returns the target value (`endpoint` or `bindpoint`).
      */
      ${targetField} = value: (core.argument targetField value).${targetField};
    }
    // parsers
    // ordering
    // unixExports;

  # Build the shared core, forwarded authority accessors, and single-parse
  # `toEndpoint` for authority-bearing URL forms (`proxyUrl` and `url`).
  authorityForm =
    {
      typeName,
      schemes,
      transport,
      ipEndpoint,
      dnsEndpoint,
      dnsName,
      urlHost,
      effectivePort ? (value: value.authority.port),
    }:
    let
      core = mkCore {
        inherit
          schemes
          transport
          typeName
          ;
      };

      /*
        Get the authority component of the value.

        `value`: value of the kind.

        Returns an authority value.
      */
      authority = value: (core.argument "authority" value).authority;

      /*
        Get the raw userinfo string of the authority, or null when absent.

        `value`: value of the kind.

        Returns a string or null.
      */
      userinfo = value: (core.argument "userinfo" value).authority.userinfo;

      /*
        Get the host of the authority.

        `value`: value of the kind.

        Returns an ipv4, ipv6, or regName value.
      */
      host = value: (core.argument "host" value).authority.host;

      /*
        Get the explicit port of the authority, or null when omitted.

        `value`: value of the kind.

        Returns a port value or null.
      */
      port = value: (core.argument "port" value).authority.port;

      /*
        Convert the value to an endpoint using its host and effective
        port, parsing registered names as DNS names once.

        `value`: value of the kind.

        Returns an ipEndpoint or dnsEndpoint value; throws when a
        registered name is not a valid DNS name.
      */
      toEndpoint =
        value:
        let
          checked = core.argument "toEndpoint" value;
          hostValue = checked.authority.host;
          targetPort = effectivePort checked;
        in
        if urlHost.isIp hostValue then
          ipEndpoint.make hostValue targetPort
        else
          let
            nameText = urlHost.toString hostValue;
            dnsResult = dnsName.tryParse nameText;
          in
          if dnsResult.success then
            dnsEndpoint.make dnsResult.value targetPort
          else
            errors.fail "${typeName}.toEndpoint" "registered name \"${nameText}\" is not a valid DNS name";
    in
    {
      inherit (core)
        argument
        comparisonSuite
        eqWith
        parsingSuite
        resolveScheme
        splitKnownScheme
        ;
      public = core.public // {
        inherit
          authority
          host
          port
          toEndpoint
          userinfo
          ;
      };
    };
in
{
  inherit
    authorityForm
    socketSchemeHint
    socketSchemes
    targetForm
    ;
}
