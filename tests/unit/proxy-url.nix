{ helpers, libnet, ... }:
let
  inherit (libnet)
    authority
    dnsEndpoint
    ipEndpoint
    port
    proxyUrl
    urlHost
    ;
  inherit (helpers) throws;
  inherit (proxyUrl) parse;
in
{
  # ===== Parse & toString =====
  testParseSocks5 = {
    expr = proxyUrl.toString (parse "socks5://127.0.0.1:1080");
    expected = "socks5://127.0.0.1:1080";
  };
  testParseHttp = {
    expr = proxyUrl.toString (parse "http://proxy.corp:8080");
    expected = "http://proxy.corp:8080";
  };
  testParseHttps = {
    expr = proxyUrl.toString (parse "https://proxy:8443");
    expected = "https://proxy:8443";
  };
  testParseSocks4a = {
    expr = proxyUrl.toString (parse "socks4a://h:1080");
    expected = "socks4a://h:1080";
  };
  testParseSocks5h = {
    expr = proxyUrl.toString (parse "socks5h://h:1080");
    expected = "socks5h://h:1080";
  };
  testParseUserinfo = {
    expr = proxyUrl.toString (parse "socks5://user:pass@10.0.0.1:1080");
    expected = "socks5://user:pass@10.0.0.1:1080";
  };
  testParseIpv6 = {
    expr = proxyUrl.toString (parse "socks5://[::1]:1080");
    expected = "socks5://[::1]:1080";
  };
  testParseSchemeCaseInsensitive = {
    expr = proxyUrl.toString (parse "SOCKS5://h:1080");
    expected = "socks5://h:1080";
  };
  testParseTagged = {
    expr = (parse "socks5://h:1080")._type;
    expected = "proxyUrl";
  };
  testParseSchemeAccessor = {
    expr = proxyUrl.scheme (parse "socks5://h:1080");
    expected = "socks5";
  };
  testParseAuthorityKind = {
    expr = (proxyUrl.authority (parse "socks5://h:1080"))._type;
    expected = "authority";
  };
  testParseAuthorityHostIp = {
    expr = (authority.host (proxyUrl.authority (parse "socks5://1.2.3.4:1080")))._type;
    expected = "ipv4";
  };
  # A path of exactly `/` is accepted and dropped from canonical text
  # (ADR 0013).
  testParseTrailingSlashDropped = {
    expr = proxyUrl.toString (parse "http://proxy:3128/");
    expected = "http://proxy:3128";
  };
  testParseTrailingSlashEqualsBare = {
    expr = parse "socks5://u@h:1080/" == parse "socks5://u@h:1080";
    expected = true;
  };
  # Userinfo percent-encoding hex digits are uppercased by `authority`.
  testParseUppercasesUserinfoPercentEncodings = {
    expr = proxyUrl.toString (parse "http://u%2fx:p%c3@h:8080");
    expected = "http://u%2Fx:p%C3@h:8080";
  };
  testParseAuthorityPort = {
    expr = port.toInt (authority.port (proxyUrl.authority (parse "socks5://h:1080")));
    expected = 1080;
  };

  # ===== Reject =====
  testRejectNoScheme = {
    expr = parse "127.0.0.1:1080";
    expectedError.msg = "^libnet\\.proxyUrl\\.parse: missing '<scheme>://': \"127\\.0\\.0\\.1:1080\"$";
  };
  testRejectUnknownScheme = {
    expr = throws (parse "ftp://h:1080");
    expected = true;
  };
  testRejectBareSocks = {
    expr = throws (parse "socks://h:1080");
    expected = true;
  };
  testRejectNoPort = {
    expr = parse "socks5://127.0.0.1";
    expectedError.msg = "^libnet\\.proxyUrl\\.parse: a proxy URL requires an explicit port: \"socks5://127\\.0\\.0\\.1\"$";
  };
  testRejectBadPortKeepsDetail = {
    expr = parse "socks5://h:99999";
    expectedError.msg = "^libnet\\.proxyUrl\\.parse: invalid port \"99999\"$";
  };
  testRejectUnknownSchemeBeforeAuthority = {
    expr = (proxyUrl.tryParse "foo://garbage@@").error;
    expected = "libnet.proxyUrl.parse: unknown scheme (expected http, https, socks4, socks4a, socks5, or socks5h)";
  };
  testRejectEmptyHost = {
    expr = parse "socks5://:1080";
    expectedError.msg = "^libnet\\.proxyUrl\\.parse: empty host$";
  };
  # A host failure keeps the detail of `urlHost`, under `proxyUrl.parse`.
  testRejectHostKeepsDetail = {
    expr = parse "socks5://127.1:1080";
    expectedError.msg = "^libnet\\.proxyUrl\\.parse: must have 4 octets, got 2: \"127\\.1\"$";
  };
  testRejectPercentEncodedIpv4Host = {
    expr = parse "http://127.0.0.%31:8080";
    expectedError.msg = "^libnet\\.proxyUrl\\.parse: \"127\\.0\\.0\\.%31\" reads as an IPv4 address, not a registered name$";
  };
  testRejectPercentEncodedNumericHosts = {
    expr = map proxyUrl.isValid [
      "http://127.0.0.%31:8080"
      "socks5://127%2E1:1080"
      "socks5://127%2e1:1080"
      "http://0%787f.0.0.1:8080"
      "http://0%787f:8080"
      "http://127.1%2E:8080"
    ];
    expected = [
      false
      false
      false
      false
      false
      false
    ];
  };
  testAcceptPercentEncodedNonNumericHosts = {
    expr = map (text: proxyUrl.toString (parse text)) [
      "http://a%20b:8080"
      "http://my%5fhost:8080"
      "http://%31a:8080"
      "http://%2531:8080"
    ];
    expected = [
      "http://a%20b:8080"
      "http://my%5Fhost:8080"
      "http://%31a:8080"
      "http://%2531:8080"
    ];
  };
  testRejectMultipleAt = {
    expr = throws (parse "socks5://a@b@h:1080");
    expected = true;
  };
  testRejectPath = {
    expr = parse "http://h:8080/pac";
    expectedError.msg = "^libnet\\.proxyUrl\\.parse: nothing may follow the authority: \"http://h:8080/pac\"$";
  };
  testRejectAfterAuthority = {
    expr = map (text: (proxyUrl.tryParse text).error) [
      "http://proxy:3128?q"
      "http://proxy:3128#f"
      "http://proxy:3128//"
      "http://proxy:3128/?"
    ];
    expected = [
      "libnet.proxyUrl.parse: nothing may follow the authority: \"http://proxy:3128?q\""
      "libnet.proxyUrl.parse: nothing may follow the authority: \"http://proxy:3128#f\""
      "libnet.proxyUrl.parse: nothing may follow the authority: \"http://proxy:3128//\""
      "libnet.proxyUrl.parse: nothing may follow the authority: \"http://proxy:3128/?\""
    ];
  };
  # The port requirement holds with a trailing `/` too.
  testRejectNoPortTrailingSlash = {
    expr = parse "socks5://h/";
    expectedError.msg = "^libnet\\.proxyUrl\\.parse: a proxy URL requires an explicit port: \"socks5://h/\"$";
  };
  # Errors never echo userinfo, including when a password contains raw
  # `/`, `?`, `#`, `://`, `@` or `"`.
  testRejectUserinfoDoesNotLeakCredentials = {
    expr = map (text: (proxyUrl.tryParse text).error) [
      "bob:hunter2@proxy.corp:3128"
      "http:/bob:hunter2@proxy.corp:3128"
      "ftp://bob:hunter2@proxy.corp:3128"
      "bob:hunter2@proxy.corp/http://other"
      "bob:hun://ter2@proxy.corp:3128"
      "http://bob:hun ter2@proxy.corp:3128"
      "http://bob:hunter2@::1"
      "http://bob:hunter2@proxy.corp:3128/pac"
      "http://bob:hunter2@proxy.corp"
      "http://bob:hunter2@proxy.corp/"
      "http://bob:hun/ter2@proxy.corp:3128"
      "http://bob:hun?ter2@proxy.corp:3128"
      "http://bob:hun#ter2@proxy.corp:3128"
      "http://bob hun/ter2@proxy.corp:3128"
      "http://127.1/ter2@proxy.corp:3128"
      "http://bob:p@ss:abc/word@proxy.corp:3128"
      "http://bob:hun\"/ter2@proxy.corp:3128"
      "http://bob:80/ter2@proxy.corp:3128"
    ];
    expected = [
      "libnet.proxyUrl.parse: missing '<scheme>://'"
      "libnet.proxyUrl.parse: missing '<scheme>://'"
      "libnet.proxyUrl.parse: unknown scheme (expected http, https, socks4, socks4a, socks5, or socks5h)"
      "libnet.proxyUrl.parse: unknown scheme (expected http, https, socks4, socks4a, socks5, or socks5h)"
      "libnet.proxyUrl.parse: unknown scheme (expected http, https, socks4, socks4a, socks5, or socks5h)"
      "libnet.proxyUrl.parse: invalid userinfo"
      "libnet.proxyUrl.parse: malformed authority"
      "libnet.proxyUrl.parse: nothing may follow the authority"
      "libnet.proxyUrl.parse: a proxy URL requires an explicit port"
      "libnet.proxyUrl.parse: a proxy URL requires an explicit port"
      "libnet.proxyUrl.parse: malformed authority"
      "libnet.proxyUrl.parse: malformed authority"
      "libnet.proxyUrl.parse: malformed authority"
      "libnet.proxyUrl.parse: malformed authority"
      "libnet.proxyUrl.parse: malformed authority"
      "libnet.proxyUrl.parse: malformed authority"
      "libnet.proxyUrl.parse: malformed authority"
      "libnet.proxyUrl.parse: nothing may follow the authority"
    ];
  };
  testRejectEmpty = {
    expr = throws (parse "");
    expected = true;
  };
  testRejectNotString = {
    expr = proxyUrl.parse 42;
    expectedError.msg = "^libnet\\.proxyUrl\\.parse: expected string, got int$";
  };

  testTryParseOk = {
    expr = (proxyUrl.tryParse "socks5://h:1080").success;
    expected = true;
  };
  testTryParseBad = {
    expr = (proxyUrl.tryParse "socks5://h").success;
    expected = false;
  };
  testTryParseBadError = {
    expr = builtins.isString (proxyUrl.tryParse "socks5://h").error;
    expected = true;
  };

  # ===== make =====
  testMakeOk = {
    expr = proxyUrl.toString (
      proxyUrl.make "socks5" (
        authority.make {
          host = urlHost.parse "10.0.0.1";
          port = port.fromInt 1080;
        }
      )
    );
    expected = "socks5://10.0.0.1:1080";
  };
  testMakeUserinfo = {
    expr = proxyUrl.toString (
      proxyUrl.make "http" (
        authority.make {
          host = urlHost.parse "h";
          userinfo = "u:p";
          port = port.fromInt 8080;
        }
      )
    );
    expected = "http://u:p@h:8080";
  };
  testMakeSchemeCase = {
    expr = proxyUrl.toString (
      proxyUrl.make "SOCKS5" (
        authority.make {
          host = urlHost.parse "h";
          port = port.fromInt 1080;
        }
      )
    );
    expected = "socks5://h:1080";
  };
  testMakeEqualsParse = {
    expr = proxyUrl.make "Socks5H" (authority.parse "u@h:1080");
    expected = parse "socks5h://u@h:1080";
  };
  testMakeRoundTrips = {
    expr = map (value: proxyUrl.eq (parse (proxyUrl.toString value)) value) [
      (proxyUrl.make "http" (authority.parse "u:p@h:8080"))
      (proxyUrl.make "socks5" (authority.parse "[::1]:1080"))
    ];
    expected = [
      true
      true
    ];
  };
  testMakeUnknownSchemeThrows = {
    expr = proxyUrl.make "ftp" (
      authority.make {
        host = urlHost.parse "h";
        port = port.fromInt 1080;
      }
    );
    expectedError.msg = "^libnet\\.proxyUrl\\.make: unknown scheme \"ftp\" \\(expected http, https, socks4, socks4a, socks5, or socks5h\\)$";
  };
  testMakeUnknownSchemeWithUserinfoDoesNotLeak = {
    expr = proxyUrl.make "http://bob:hunter2@proxy.corp:3128" (
      authority.make {
        host = urlHost.parse "h";
        port = port.fromInt 1080;
      }
    );
    expectedError.msg = "^libnet\\.proxyUrl\\.make: unknown scheme \\(expected http, https, socks4, socks4a, socks5, or socks5h\\)$";
  };
  testMakeUnknownSchemeReportedBeforeMissingPort = {
    expr = proxyUrl.make "ftp" (authority.make { host = urlHost.parse "h"; });
    expectedError.msg = "^libnet\\.proxyUrl\\.make: unknown scheme \"ftp\" \\(expected http, https, socks4, socks4a, socks5, or socks5h\\)$";
  };
  testMakeNoPortThrows = {
    expr = proxyUrl.make "socks5" (authority.make { host = urlHost.parse "h"; });
    expectedError.msg = "^libnet\\.proxyUrl\\.make: a proxy URL requires an explicit port$";
  };
  testMakeNonAuthorityThrows = {
    expr = proxyUrl.make "socks5" "h:1080";
    expectedError.msg = "^libnet\\.proxyUrl\\.make: expected authority value, got string$";
  };
  testMakeUrlThrows = {
    expr = proxyUrl.make "http" (libnet.url.parse "http://h:8080");
    expectedError.msg = "^libnet\\.proxyUrl\\.make: expected authority value, got url value$";
  };
  testMakeNonStringSchemeThrows = {
    expr = proxyUrl.make 42 (
      authority.make {
        host = urlHost.parse "h";
        port = port.fromInt 1080;
      }
    );
    expectedError.msg = "^libnet\\.proxyUrl\\.make: expected string, got int$";
  };

  # ===== Predicates =====
  testIsParsed = {
    expr = proxyUrl.is (parse "socks5://h:1080");
    expected = true;
  };
  testIsString = {
    expr = proxyUrl.is "socks5://h:1080";
    expected = false;
  };
  testIsValidOk = {
    expr = proxyUrl.isValid "http://proxy:8080";
    expected = true;
  };
  testIsValidBad = {
    expr = proxyUrl.isValid "ftp://h:1";
    expected = false;
  };
  testIsValidNoPort = {
    expr = proxyUrl.isValid "socks5://h";
    expected = false;
  };
  testIsSecureHttps = {
    expr = proxyUrl.isSecure (parse "https://h:443");
    expected = true;
  };
  testIsSecureHttp = {
    expr = proxyUrl.isSecure (parse "http://h:8080");
    expected = false;
  };
  testIsSecureSocks5 = {
    expr = proxyUrl.isSecure (parse "socks5://h:1080");
    expected = false;
  };
  testIsSecureSocks5h = {
    expr = proxyUrl.isSecure (parse "socks5h://h:1080");
    expected = false;
  };

  # ===== Comparison =====
  testEqSame = {
    expr = proxyUrl.eq (parse "socks5://h:1080") (parse "socks5://h:1080");
    expected = true;
  };
  testEqDifferentScheme = {
    expr = proxyUrl.eq (parse "socks5://h:1080") (parse "socks5h://h:1080");
    expected = false;
  };
  testEqDifferentAuthority = {
    expr = proxyUrl.eq (parse "socks5://h:1080") (parse "socks5://h:1081");
    expected = false;
  };
  testEqUserinfoMatters = {
    expr = proxyUrl.eq (parse "socks5://u@h:1080") (parse "socks5://h:1080");
    expected = false;
  };
  testToStringHostLowercase = {
    expr = proxyUrl.toString (parse "socks5://User@Example.COM:1080");
    expected = "socks5://User@example.com:1080";
  };
  testEqHostCaseInsensitive = {
    expr = proxyUrl.eq (parse "socks5://Example.COM:1080") (parse "socks5://example.com:1080");
    expected = true;
  };
  testCompareHttpBeforeSocks5 = {
    expr = proxyUrl.compare (parse "http://h:1") (parse "socks5://h:1");
    expected = -1;
  };
  testCompareSocks4BeforeSocks4a = {
    expr = proxyUrl.compare (parse "socks4://h:1") (parse "socks4a://h:1");
    expected = -1;
  };
  testCompareWithinSchemeByAuthority = {
    expr = proxyUrl.compare (parse "socks5://h:1080") (parse "socks5://h:1081");
    expected = -1;
  };
  testCompareEq = {
    expr = proxyUrl.compare (parse "socks5://h:1080") (parse "socks5://h:1080");
    expected = 0;
  };
  testLt = {
    expr = proxyUrl.lt (parse "http://h:1") (parse "socks5://h:1");
    expected = true;
  };
  testLe = {
    expr = proxyUrl.le (parse "socks5://h:1080") (parse "socks5://h:1080");
    expected = true;
  };
  testGt = {
    expr = proxyUrl.gt (parse "socks5://h:1") (parse "http://h:1");
    expected = true;
  };
  testGe = {
    expr = proxyUrl.ge (parse "socks5://h:1080") (parse "socks5://h:1080");
    expected = true;
  };
  testMin = {
    expr = proxyUrl.toString (proxyUrl.min (parse "socks5://h:1") (parse "http://h:1"));
    expected = "http://h:1";
  };
  testMax = {
    expr = proxyUrl.toString (proxyUrl.max (parse "socks5://h:1") (parse "http://h:1"));
    expected = "socks5://h:1";
  };

  # ===== Scheme-derived =====
  testTransportHttp = {
    expr = proxyUrl.transport (parse "http://h:8080");
    expected = libnet.transport.tcp;
  };
  testTransportSocks5h = {
    expr = proxyUrl.transport (parse "socks5h://h:1080");
    expected = libnet.transport.tcp;
  };

  # ===== Forwarded from the authority =====
  testHost = {
    expr = proxyUrl.host (parse "socks5://u@Proxy.corp:1080");
    expected = urlHost.parse "Proxy.corp";
  };
  testHostIp = {
    expr = proxyUrl.host (parse "socks5://[::1]:1080");
    expected = libnet.ipv6.parse "::1";
  };
  testPort = {
    expr = proxyUrl.port (parse "socks5://h:1080");
    expected = port.fromInt 1080;
  };
  testUserinfo = {
    expr = proxyUrl.userinfo (parse "http://user:pass@h:8080");
    expected = "user:pass";
  };
  testUserinfoNull = {
    expr = proxyUrl.userinfo (parse "http://h:8080");
    expected = null;
  };

  # ===== toEndpoint =====
  testToEndpointIpv4 = {
    expr = ipEndpoint.toString (proxyUrl.toEndpoint (parse "socks5://u@127.0.0.1:1080"));
    expected = "127.0.0.1:1080";
  };
  testToEndpointIpv6 = {
    expr = ipEndpoint.toString (proxyUrl.toEndpoint (parse "http://[::1]:3128"));
    expected = "[::1]:3128";
  };
  testToEndpointDns = {
    expr = dnsEndpoint.toString (proxyUrl.toEndpoint (parse "https://proxy.corp:443"));
    expected = "proxy.corp:443";
  };
  testToEndpointRegNameThrows = {
    expr = proxyUrl.toEndpoint (parse "http://my_proxy:8080");
    expectedError.msg = "^libnet\\.proxyUrl\\.toEndpoint: registered name \"my_proxy\" is not a valid DNS name$";
  };
  testToEndpointMapped = {
    expr = map (u: ipEndpoint.toString (proxyUrl.toEndpoint (parse u))) [
      "socks4://10.0.0.1:1080"
      "socks5h://10.0.0.2:1081"
    ];
    expected = [
      "10.0.0.1:1080"
      "10.0.0.2:1081"
    ];
  };

  # Schemes sort by name.
  testSortByScheme = {
    expr = map proxyUrl.scheme (
      builtins.sort proxyUrl.lt [
        (parse "socks5h://h:1")
        (parse "https://h:1")
        (parse "socks4a://h:1")
        (parse "socks5://h:1")
        (parse "http://h:1")
        (parse "socks4://h:1")
      ]
    );
    expected = [
      "http"
      "https"
      "socks4"
      "socks4a"
      "socks5"
      "socks5h"
    ];
  };

  # ===== Constant =====
  testSchemesRegistry = {
    expr = proxyUrl.schemes;
    expected = {
      http = {
        transport = "tcp";
        secure = false;
      };
      https = {
        transport = "tcp";
        secure = true;
      };
      socks4 = {
        transport = "tcp";
        secure = false;
      };
      socks4a = {
        transport = "tcp";
        secure = false;
      };
      socks5 = {
        transport = "tcp";
        secure = false;
      };
      socks5h = {
        transport = "tcp";
        secure = false;
      };
    };
  };
}
