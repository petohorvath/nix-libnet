{ helpers, internal, ... }:
let
  inherit (helpers) throws;
  inherit (internal) comparison types urlForm;

  # Minimal stubs for testing url-form.nix independently of public
  # namespaces.
  stubTransport = {
    parse = name: {
      _type = "transport";
      value = name;
    };
  };

  # Target stub recognizing `unix:<path>` (or `/...`) as unixSocket and
  # `<host>:<port>` otherwise.
  stubTarget = {
    isUnixSocket = types.hasTag "unixSocket";
    is = value: types.hasTag "unixSocket" value || types.hasTag "netTarget" value;
    toString = value: value.text;
    eq = a: b: a._type == b._type && a.text == b.text;
    compare = a: b: comparison.order a.text b.text;
    tryParseDetail =
      input:
      if builtins.substring 0 1 input == "/" then
        types.tryOk {
          _type = "unixSocket";
          text = input;
        }
      else if input == "bad" then
        types.tryErr "invalid target \"bad\""
      else
        types.tryOk {
          _type = "netTarget";
          text = input;
        };
  };

  netVal = {
    _type = "netTarget";
    text = "h:80";
  };
  netValHigh = {
    _type = "netTarget";
    text = "h:90";
  };
  unixVal = {
    _type = "unixSocket";
    text = "/run/s.sock";
  };

  # Synthetic targetForm with unix coupling and auto-generated hint (3
  # schemes -> "expected alpha, beta, or unix").
  coupled = urlForm.targetForm {
    typeName = "synthSock";
    schemes = {
      beta = {
        transport = "udp";
        secure = true;
      };
      alpha = {
        transport = "tcp";
        secure = false;
      };
      unix = {
        transport = null;
        secure = false;
      };
    };
    targetField = "target";
    target = stubTarget;
    unixCoupling = true;
    anyTargetDescription = "netTarget or unixSocket value";
    networkTargetDescription = "netTarget value";
    networkParseShape = "host:port";
    transport = stubTransport;
  };

  # Synthetic targetForm without unix coupling, with aliases and custom
  # hint.
  aliased = urlForm.targetForm {
    typeName = "synthSec";
    schemes = {
      quic = {
        transport = "udp";
        secure = true;
      };
      tls = {
        transport = "tcp";
        secure = true;
      };
    };
    inputSpellings = {
      ssl = "tls";
    };
    schemeHint = "expected tls/ssl or quic";
    targetField = "endpoint";
    target = stubTarget;
    networkTargetDescription = "netTarget value";
    transport = stubTransport;
  };

  # Two-scheme form to check the two-item generated hint ("expected a or b").
  twoScheme = urlForm.targetForm {
    typeName = "synthTwo";
    schemes = {
      b = {
        transport = "udp";
        secure = false;
      };
      a = {
        transport = "tcp";
        secure = false;
      };
    };
    targetField = "target";
    target = stubTarget;
    transport = stubTransport;
  };

  # One-scheme form to check the single-item generated hint ("expected only").
  oneScheme = urlForm.targetForm {
    typeName = "synthOne";
    schemes = {
      only = {
        transport = "tcp";
        secure = false;
      };
    };
    targetField = "target";
    target = stubTarget;
    transport = stubTransport;
  };

  # Stub dependencies for authorityForm, verifying single-parse
  # toEndpoint: `dnsName.isValid` and `urlHost.toHost` throw if called.
  stubUrlHost = {
    isIp = value: types.isIpv4 value || types.isIpv6 value;
    toString = value: value.value;
    toHost = _: throw "urlHost.toHost must not be called";
  };
  stubDnsName = {
    isValid = _: throw "dnsName.isValid must not be called";
    tryParse =
      text:
      if text == "bad_name" then
        types.tryErr "invalid dns name"
      else
        types.tryOk {
          _type = "hostname";
          value = text;
        };
  };
  stubIpEndpoint = {
    make = address: port: {
      _type = "ipEndpoint";
      inherit address port;
    };
  };
  stubDnsEndpoint = {
    make = name: port: {
      _type = "dnsEndpoint";
      inherit name port;
    };
  };

  authSchemes = {
    http = {
      transport = "tcp";
      secure = false;
    };
    https = {
      transport = "tcp";
      secure = true;
    };
  };

  authDefault = urlForm.authorityForm {
    typeName = "synthAuth";
    schemes = authSchemes;
    transport = stubTransport;
    ipEndpoint = stubIpEndpoint;
    dnsEndpoint = stubDnsEndpoint;
    dnsName = stubDnsName;
    urlHost = stubUrlHost;
  };

  authCustomPort = urlForm.authorityForm {
    typeName = "synthAuth";
    schemes = authSchemes;
    transport = stubTransport;
    ipEndpoint = stubIpEndpoint;
    dnsEndpoint = stubDnsEndpoint;
    dnsName = stubDnsName;
    urlHost = stubUrlHost;
    effectivePort =
      value:
      if value.authority.port != null then
        value.authority.port
      else
        {
          _type = "port";
          value = 443;
        };
  };

  authComparison = authDefault.comparisonSuite (
    left: right: [ (comparison.order left.authority.host.value right.authority.host.value) ]
  );

  mkAuthVal =
    {
      scheme ? "https",
      userinfo ? "alice",
      host ? {
        _type = "regName";
        value = "example.com";
      },
      port ? {
        _type = "port";
        value = 8443;
      },
    }:
    {
      _type = "synthAuth";
      inherit scheme;
      authority = {
        _type = "authority";
        inherit host port userinfo;
      };
    };

  sockVal = coupled.make "alpha" netVal;
  wrongKind = {
    _type = "other";
  };
  sockError =
    function: "^libnet\\.synthSock\\.${function}: expected synthSock value, got other value$";
  authError =
    function: "^libnet\\.synthAuth\\.${function}: expected synthAuth value, got other value$";

  mkWrongKindTests =
    prefix: module: validValue: errorFor: unaryFns: binaryFns:
    builtins.listToAttrs (
      map (name: {
        name = "${prefix}${name}WrongKind";
        value = {
          expr = module.${unaryFns.${name}} wrongKind;
          expectedError.msg = errorFor unaryFns.${name};
        };
      }) (builtins.attrNames unaryFns)
    )
    // builtins.listToAttrs (
      builtins.concatMap (name: [
        {
          name = "${prefix}${name}WrongKindFirst";
          value = {
            expr = module.${binaryFns.${name}} wrongKind validValue;
            expectedError.msg = errorFor binaryFns.${name};
          };
        }
        {
          name = "${prefix}${name}WrongKindSecond";
          value = {
            expr = module.${binaryFns.${name}} validValue wrongKind;
            expectedError.msg = errorFor binaryFns.${name};
          };
        }
      ]) (builtins.attrNames binaryFns)
    );

  sockWrongKindTests = mkWrongKindTests "testSock" coupled sockVal sockError {
    IsSecure = "isSecure";
    IsUnix = "isUnix";
    Scheme = "scheme";
    Target = "target";
    ToString = "toString";
    Transport = "transport";
  } binaryFunctions;

  binaryFunctions = {
    Compare = "compare";
    Ge = "ge";
    Gt = "gt";
    Le = "le";
    Lt = "lt";
    Max = "max";
    Min = "min";
  };

  authWrongKindTests =
    mkWrongKindTests "testAuth" authDefault.public (mkAuthVal { }) authError {
      Authority = "authority";
      Host = "host";
      IsSecure = "isSecure";
      Port = "port";
      Scheme = "scheme";
      ToEndpoint = "toEndpoint";
      Transport = "transport";
      Userinfo = "userinfo";
    } { }
    // mkWrongKindTests "testAuth" authComparison (mkAuthVal { }) authError { } binaryFunctions;
in
sockWrongKindTests
// authWrongKindTests
// {
  # ===== Shared socket constants =====
  testSocketSchemes = {
    expr = urlForm.socketSchemes;
    expected = {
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
  };
  testSocketSchemeHint = {
    expr = urlForm.socketSchemeHint;
    expected = "expected tcp, udp, sctp, or unix";
  };

  # ===== targetForm exports & hints =====
  testCoupledExports = {
    expr = builtins.attrNames coupled;
    expected = [
      "compare"
      "eq"
      "ge"
      "gt"
      "is"
      "isSecure"
      "isUnix"
      "isValid"
      "le"
      "lt"
      "make"
      "max"
      "min"
      "parse"
      "scheme"
      "schemes"
      "target"
      "toString"
      "transport"
      "tryParse"
    ];
  };
  testAliasedExportsOmitIsUnix = {
    expr = builtins.attrNames aliased;
    expected = [
      "compare"
      "endpoint"
      "eq"
      "ge"
      "gt"
      "is"
      "isSecure"
      "isValid"
      "le"
      "lt"
      "make"
      "max"
      "min"
      "parse"
      "scheme"
      "schemes"
      "toString"
      "transport"
      "tryParse"
    ];
  };
  testGeneratedSchemeHintThreeOrMore = {
    expr = (coupled.tryParse "nope://h:80").error;
    expected = "libnet.synthSock.parse: unknown scheme \"nope\" (expected alpha, beta, or unix)";
  };
  testGeneratedSchemeHintTwo = {
    expr = (twoScheme.tryParse "nope://h:80").error;
    expected = "libnet.synthTwo.parse: unknown scheme \"nope\" (expected a or b)";
  };
  testGeneratedSchemeHintOne = {
    expr = (oneScheme.tryParse "nope://h:80").error;
    expected = "libnet.synthOne.parse: unknown scheme \"nope\" (expected only)";
  };
  testCustomSchemeHint = {
    expr = (aliased.tryParse "nope://h:80").error;
    expected = "libnet.synthSec.parse: unknown scheme \"nope\" (expected tls/ssl or quic)";
  };
  testEmptySchemesThrows = {
    expr =
      (urlForm.targetForm {
        typeName = "synthEmpty";
        schemes = { };
        targetField = "target";
        target = stubTarget;
        transport = stubTransport;
      }).tryParse
        "a://h:80";
    expectedError.msg = "^libnet\\.internal\\.urlForm: schemes must not be empty$";
  };

  # ===== targetForm with unix coupling =====
  testCoupledParseNet = {
    expr = coupled.parse "ALPHA://h:80";
    expected = {
      _type = "synthSock";
      scheme = "alpha";
      target = netVal;
    };
  };
  testCoupledParseUnix = {
    expr = coupled.parse "UNIX:///run/s.sock";
    expected = {
      _type = "synthSock";
      scheme = "unix";
      target = unixVal;
    };
  };
  testCoupledParseUnixRejectsNet = {
    expr = coupled.parse "unix://h:80";
    expectedError.msg = "^libnet\\.synthSock\\.parse: 'unix://' requires a socket path: \"unix://h:80\"$";
  };
  testCoupledParseNetRejectsUnix = {
    expr = coupled.parse "ALPHA:///run/s.sock";
    expectedError.msg = "^libnet\\.synthSock\\.parse: 'alpha://' requires host:port, not a socket path: \"ALPHA:///run/s\\.sock\"$";
  };
  testCoupledParseKeepsTargetDetail = {
    expr = coupled.parse "alpha://bad";
    expectedError.msg = "^libnet\\.synthSock\\.parse: invalid target \"bad\"$";
  };
  testCoupledMakeAndAccessors = {
    expr =
      let
        u = coupled.make "UNIX" unixVal;
      in
      [
        (coupled.is sockVal)
        (coupled.is wrongKind)
        (coupled.scheme sockVal)
        (coupled.target sockVal)
        (coupled.isUnix sockVal)
        (coupled.isUnix u)
        (coupled.isSecure sockVal)
        (coupled.isSecure (coupled.make "beta" netVal))
        (coupled.transport sockVal)
        (coupled.transport u)
        (coupled.toString sockVal)
        (coupled.toString u)
      ];
    expected = [
      true
      false
      "alpha"
      netVal
      false
      true
      false
      true
      {
        _type = "transport";
        value = "tcp";
      }
      null
      "alpha://h:80"
      "unix:///run/s.sock"
    ];
  };
  testCoupledMakeRejectsBadInputs = {
    expr = [
      (throws (coupled.make 1 netVal))
      (throws (coupled.make "nope" netVal))
      (throws (coupled.make "alpha" wrongKind))
      (throws (coupled.make "alpha" unixVal))
      (throws (coupled.make "unix" netVal))
    ];
    expected = [
      true
      true
      true
      true
      true
    ];
  };
  testCoupledMakeUnknownSchemeError = {
    expr = coupled.make "NOPE" netVal;
    expectedError.msg = "^libnet\\.synthSock\\.make: unknown scheme \"NOPE\" \\(expected alpha, beta, or unix\\)$";
  };
  testCoupledMakeIsWhnfStrict = {
    expr = builtins.seq (coupled.make "alpha" (throw "forced")) null;
    expectedError.msg = "^forced$";
  };
  testCoupledComparisonAndEq = {
    expr = [
      (coupled.eq sockVal (coupled.make "alpha" netVal))
      (coupled.eq sockVal (coupled.make "beta" netVal))
      (coupled.eq sockVal wrongKind)
      (coupled.compare sockVal (coupled.make "alpha" netValHigh))
      (coupled.compare sockVal (coupled.make "beta" netVal))
      (coupled.lt sockVal (coupled.make "alpha" netValHigh))
      (coupled.le sockVal sockVal)
      (coupled.gt (coupled.make "beta" netVal) sockVal)
      (coupled.ge sockVal sockVal)
      (coupled.toString (coupled.min (coupled.make "beta" netVal) sockVal))
      (coupled.toString (coupled.max (coupled.make "beta" netVal) sockVal))
    ];
    expected = [
      true
      false
      false
      (-1)
      (-1)
      true
      true
      true
      true
      "alpha://h:80"
      "beta://h:80"
    ];
  };

  # ===== targetForm without unix coupling & with aliases =====
  testAliasedParseAndMakeCanonicalize = {
    expr = [
      (aliased.parse "SSL://h:80")
      (aliased.make "Ssl" netVal)
    ];
    expected = [
      {
        _type = "synthSec";
        scheme = "tls";
        endpoint = netVal;
      }
      {
        _type = "synthSec";
        scheme = "tls";
        endpoint = netVal;
      }
    ];
  };
  testAliasedRejectsUnixInParseAndMake = {
    expr = [
      (aliased.tryParse "ssl:///run/s.sock").error
      (throws (aliased.make "tls" unixVal))
    ];
    expected = [
      "libnet.synthSec.parse: 'tls://' requires host:port, not a socket path: \"ssl:///run/s.sock\""
      true
    ];
  };
  testAliasedMakeRejectsUnixMessage = {
    expr = aliased.make "tls" unixVal;
    expectedError.msg = "^libnet\\.synthSec\\.make: expected netTarget value, got unixSocket value$";
  };

  # ===== authorityForm =====
  testAuthorityFormPublicExports = {
    expr = builtins.attrNames authDefault.public;
    expected = [
      "authority"
      "host"
      "is"
      "isSecure"
      "port"
      "scheme"
      "schemes"
      "toEndpoint"
      "transport"
      "userinfo"
    ];
  };
  testAuthorityFormAccessorsAndSchemeOps = {
    expr =
      let
        v = mkAuthVal { };
      in
      [
        (authDefault.public.is v)
        (authDefault.public.is wrongKind)
        (authDefault.public.scheme v)
        (authDefault.public.isSecure v)
        (authDefault.public.isSecure (mkAuthVal {
          scheme = "http";
        }))
        (authDefault.public.transport v)
        (authDefault.public.authority v)
        (authDefault.public.userinfo v)
        (authDefault.public.host v)
        (authDefault.public.port v)
      ];
    expected = [
      true
      false
      "https"
      true
      false
      {
        _type = "transport";
        value = "tcp";
      }
      (mkAuthVal { }).authority
      "alice"
      {
        _type = "regName";
        value = "example.com";
      }
      {
        _type = "port";
        value = 8443;
      }
    ];
  };
  testAuthorityFormResolveAndSplitKnownScheme = {
    expr = [
      (authDefault.resolveScheme "synthAuth.make" "HTTPS")
      (authDefault.splitKnownScheme "HTTP://h")
      (authDefault.splitKnownScheme "ftp://h")
    ];
    expected = [
      "https"
      (types.tryOk {
        scheme = "http";
        rest = "h";
      })
      (types.tryErr "unknown scheme \"ftp\" (expected http or https)")
    ];
  };
  testAuthorityFormResolveSchemeNonString = {
    expr = authDefault.resolveScheme "synthAuth.make" 1;
    expectedError.msg = "^libnet\\.synthAuth\\.make: expected string, got int$";
  };
  testAuthorityFormResolveSchemeUnknown = {
    expr = authDefault.resolveScheme "synthAuth.make" "FTP";
    expectedError.msg = "^libnet\\.synthAuth\\.make: unknown scheme \"FTP\" \\(expected http or https\\)$";
  };
  testAuthorityFormResolveSchemeUnknownWithAt = {
    expr = authDefault.resolveScheme "synthAuth.make" "http://bob:hunter2@proxy.corp:3128";
    expectedError.msg = "^libnet\\.synthAuth\\.make: unknown scheme \\(expected http or https\\)$";
  };
  testAuthorityFormToEndpointIpAndSingleParseDns = {
    expr = [
      (authDefault.public.toEndpoint (mkAuthVal {
        host = {
          _type = "ipv4";
          value = 1;
        };
      }))
      (authDefault.public.toEndpoint (mkAuthVal { }))
      (authCustomPort.public.toEndpoint (mkAuthVal {
        port = null;
      }))
    ];
    expected = [
      {
        _type = "ipEndpoint";
        address = {
          _type = "ipv4";
          value = 1;
        };
        port = {
          _type = "port";
          value = 8443;
        };
      }
      {
        _type = "dnsEndpoint";
        name = {
          _type = "hostname";
          value = "example.com";
        };
        port = {
          _type = "port";
          value = 8443;
        };
      }
      {
        _type = "dnsEndpoint";
        name = {
          _type = "hostname";
          value = "example.com";
        };
        port = {
          _type = "port";
          value = 443;
        };
      }
    ];
  };
  testAuthorityFormToEndpointBadRegName = {
    expr = authDefault.public.toEndpoint (mkAuthVal {
      host = {
        _type = "regName";
        value = "bad_name";
      };
    });
    expectedError.msg = "^libnet\\.synthAuth\\.toEndpoint: registered name \"bad_name\" is not a valid DNS name$";
  };
  testAuthorityFormEqWithAndComparison = {
    expr =
      let
        eq = authDefault.eqWith (a: b: a.authority.host.value == b.authority.host.value);
        a = mkAuthVal { };
        b = mkAuthVal {
          host = {
            _type = "regName";
            value = "z.example";
          };
        };
      in
      [
        (eq a a)
        (eq a b)
        (eq a (mkAuthVal {
          scheme = "http";
        }))
        (eq a wrongKind)
        (authComparison.compare a b)
        (authComparison.lt a b)
      ];
    expected = [
      true
      false
      false
      false
      (-1)
      true
    ];
  };
}
