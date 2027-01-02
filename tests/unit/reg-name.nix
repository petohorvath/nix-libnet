{ helpers, libnet, ... }:
let
  inherit (libnet) regName;
  inherit (helpers) throws;
  inherit (regName) parse tryParse;
in
{
  # ===== tryParse: standard record =====
  testTryParseOkSuccess = {
    expr = (tryParse "example.com").success;
    expected = true;
  };
  testTryParseOkValue = {
    expr = (tryParse "example.com").value;
    expected = {
      _type = "regName";
      value = "example.com";
    };
  };
  testTryParseBadSuccess = {
    expr = (tryParse "bad host").success;
    expected = false;
  };
  testTryParseErrorString = {
    expr = builtins.isString (tryParse "bad host").error;
    expected = true;
  };
  testTryParseNotString = {
    expr = tryParse 42;
    expected = {
      success = false;
      value = null;
      error = "libnet.regName.parse: expected string, got int";
    };
  };
  testParseThrows = {
    expr = parse "bad host";
    expectedError.msg = "^libnet\\.regName\\.parse: invalid registered name \"bad host\"$";
  };

  # ===== Grammar (RFC 3986 reg-name) =====
  testUnderscore = {
    expr = regName.toString (parse "my_host");
    expected = "my_host";
  };
  testTilde = {
    expr = regName.isValid "~user";
    expected = true;
  };
  testSubDelimiters = {
    expr = regName.toString (parse "a+b!c$d&e'f(g)h*i,j;k=l");
    expected = "a+b!c$d&e'f(g)h*i,j;k=l";
  };
  testPercentEncoded = {
    expr = regName.toString (parse "a%20b");
    expected = "a%20b";
  };
  # RFC 3986 §6.2.2.1: letters fold to lowercase, percent-encoding hex
  # digits to uppercase.
  testPercentEncodingHexUppercased = {
    expr = regName.toString (parse "a%2fb%C3%a9");
    expected = "a%2Fb%C3%A9";
  };
  testPercentEncodingFoldsAroundEscapes = {
    expr = regName.toString (parse "AB%2fCD%eFx");
    expected = "ab%2Fcd%EFx";
  };
  testPercentEncodingCaseEqual = {
    expr = parse "x%3a" == parse "X%3A";
    expected = true;
  };
  testNoLabelStructure = {
    expr = regName.isValid "..a..";
    expected = true;
  };
  # RFC 3986 §3.2.2: text that matches IPv4address is an IPv4 literal,
  # never a registered name.
  testRejectIpv4 = {
    expr = regName.isValid "1.2.3.4";
    expected = false;
  };
  testRejectIpv4Throws = {
    expr = throws (parse "192.0.2.1");
    expected = true;
  };
  # curl and browsers read a numeric rightmost label as IPv4, though
  # RFC 3986 reads only a dotted quad as an IP literal (ADR 0021).
  testRejectShortQuad = {
    expr = parse "127.1";
    expectedError.msg = "^libnet\\.regName\\.parse: \"127\\.1\" reads as an IPv4 address, not a registered name$";
  };
  testRejectHexQuad = {
    expr = parse "0x7f.0.0.1";
    expectedError.msg = "^libnet\\.regName\\.parse: \"0x7f\\.0\\.0\\.1\" reads as an IPv4 address";
  };
  testRejectNumericRightmostLabels = {
    expr = map regName.isValid [
      "2130706433"
      "0x7f"
      "0X"
      "010.0.0.1"
      "256.0.0.1"
      "my_host.1"
      "a~b.0xFF"
    ];
    expected = [
      false
      false
      false
      false
      false
      false
      false
    ];
  };
  # Browsers ignore one trailing dot when reading a host as IPv4.
  testRejectNumericBeforeTrailingDot = {
    expr = map regName.isValid [
      "127.1."
      "1.2.3.4."
    ];
    expected = [
      false
      false
    ];
  };
  # Clients percent-decode a host before reading it as IPv4 (ADR 0021).
  testRejectPercentEncodedIpv4 = {
    expr = parse "127.0.0.%31";
    expectedError.msg = "^libnet\\.regName\\.parse: \"127\\.0\\.0\\.%31\" reads as an IPv4 address, not a registered name$";
  };
  testRejectPercentEncodedNumericRightmostLabels = {
    expr = map regName.isValid [
      "127.0.0.%31"
      "127%2E1"
      "127%2e1"
      "0%787f.0.0.1"
      "0%787f"
      "0%587f"
      "0x%41"
      "0x%66"
      "%30%78"
      "127.1%2E"
      "127.1%2e"
      "127.0.0.%31%2e"
      "127%2e0%2e0%2e%31"
    ];
    expected = [
      false
      false
      false
      false
      false
      false
      false
      false
      false
      false
      false
      false
      false
    ];
  };
  # Decoding happens once and only for the IPv4 check; stored text is
  # never percent-decoded (ADR 0011).
  testAcceptPercentEncodedNonNumeric = {
    expr = map (text: regName.toString (parse text)) [
      "a%20b"
      "my%5Fhost"
      "my%5fhost"
      "%31a"
      "%2531"
      "127.0.0.%2531"
      "127%252E1"
      "0x%47"
      "%2E"
      "127.1%2E%2E"
    ];
    expected = [
      "a%20b"
      "my%5Fhost"
      "my%5Fhost"
      "%31a"
      "%2531"
      "127.0.0.%2531"
      "127%252e1"
      "0x%47"
      "%2E"
      "127.1%2E%2E"
    ];
  };
  testAcceptNonNumericRightmostLabel = {
    expr = map regName.isValid [
      "1.2.3.example"
      "127.1x"
      "0x7g"
      "1%41"
      "127.1.."
      "."
    ];
    expected = [
      true
      true
      true
      true
      true
      true
    ];
  };
  testRejectEmpty = {
    expr = regName.isValid "";
    expected = false;
  };
  testRejectSpace = {
    expr = regName.isValid "bad host";
    expected = false;
  };
  testRejectColon = {
    expr = regName.isValid "h:80";
    expected = false;
  };
  testRejectAt = {
    expr = regName.isValid "u@h";
    expected = false;
  };
  testRejectBracket = {
    expr = regName.isValid "[::1]";
    expected = false;
  };
  testRejectTruncatedPercent = {
    expr = regName.isValid "a%2";
    expected = false;
  };
  testRejectBadPercent = {
    expr = regName.isValid "a%zz";
    expected = false;
  };

  # ===== toString / predicates =====
  testToStringLowercase = {
    expr = regName.toString (parse "Example.COM");
    expected = "example.com";
  };
  testToStringRejectsDomain = {
    expr = regName.toString (libnet.domain.parse "example.com");
    expectedError.msg = "^libnet\\.regName\\.toString: expected regName value, got domain value$";
  };
  testIsValidOk = {
    expr = regName.isValid "example.com";
    expected = true;
  };
  testIsValidNotString = {
    expr = regName.isValid 42;
    expected = false;
  };
  testIsYes = {
    expr = regName.is (parse "example.com");
    expected = true;
  };
  testIsString = {
    expr = regName.is "example.com";
    expected = false;
  };
  testIsDomain = {
    expr = regName.is (libnet.domain.parse "example.com");
    expected = false;
  };

  # ===== Comparison (structural on the folded text) =====
  testEqMixedCaseSpellings = {
    expr = regName.eq (parse "Example.COM") (parse "example.com");
    expected = true;
  };
  testEqDifferent = {
    expr = regName.eq (parse "a") (parse "b");
    expected = false;
  };
  testEqDomainSameText = {
    expr = regName.eq (parse "example.com") (libnet.domain.parse "example.com");
    expected = false;
  };
  testCompareOrder = {
    expr = regName.compare (parse "alpha") (parse "beta");
    expected = -1;
  };
  testCompareMixedCaseSpellingsEqual = {
    expr = regName.compare (parse "Example.COM") (parse "example.com");
    expected = 0;
  };
  testCompareCaseFolded = {
    expr = regName.compare (parse "B") (parse "a");
    expected = 1;
  };
  testLt = {
    expr = regName.lt (parse "alpha") (parse "beta");
    expected = true;
  };
  testLe = {
    expr = regName.le (parse "ALPHA") (parse "alpha");
    expected = true;
  };
  testGt = {
    expr = regName.gt (parse "beta") (parse "alpha");
    expected = true;
  };
  testGe = {
    expr = regName.ge (parse "alpha") (parse "beta");
    expected = false;
  };
  testMin = {
    expr = regName.toString (regName.min (parse "beta") (parse "alpha"));
    expected = "alpha";
  };
  testMax = {
    expr = regName.toString (regName.max (parse "beta") (parse "alpha"));
    expected = "beta";
  };
  testSortPartiallyApplied = {
    expr = map regName.toString (
      builtins.filter (regName.lt (parse "b")) [
        (parse "a")
        (parse "C")
        (parse "b")
      ]
    );
    expected = [ "c" ];
  };
  testLeNamesItself = {
    expr = regName.le (parse "a") "a";
    expectedError.msg = "^libnet\\.regName\\.le: expected regName value, got string$";
  };
  testMaxNamesItself = {
    expr = regName.max (libnet.ip.parse "192.0.2.1") (parse "a");
    expectedError.msg = "^libnet\\.regName\\.max: expected regName value, got ipv4 value$";
  };
}
