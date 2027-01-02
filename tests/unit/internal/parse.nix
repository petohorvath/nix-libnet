{
  helpers,
  internal,
  libnet,
  ...
}:
let
  parsing = internal.parse;
  inherit (helpers) throws;
  inherit (internal) types;

  # A kind `digit` whose detail parser reads one decimal digit and
  # describes other text without a prefix.
  digit = parsing.suite "digit" (
    input:
    let
      value = parsing.decimal 9 input;
    in
    if value == null then types.tryErr "not a digit: \"${input}\"" else types.tryOk value
  );

  # An address detail parser that reads "v4" and "v6" as tagged
  # addresses of each family.
  addressStub =
    input:
    if input == "v4" then
      types.tryOk { _type = "ipv4"; }
    else if input == "v6" then
      types.tryOk { _type = "ipv6"; }
    else
      types.tryErr "bad address \"${input}\"";
  addressPrefix = parsing.addressPrefix addressStub;

  addressPort = parsing.addressPort {
    tryParseIpv4 =
      input:
      if input == "v4" then types.tryOk { _type = "ipv4"; } else types.tryErr "bad ipv4 \"${input}\"";
    tryParseIpv6 =
      input:
      if input == "v6" then types.tryOk { _type = "ipv6"; } else types.tryErr "bad ipv6 \"${input}\"";
  };

  # A registry of `tcp` and `tls`, which `ssl` spells too; schemes are
  # matched case-sensitively here.
  splitKnownScheme = parsing.splitKnownScheme {
    canonicalize = scheme: if scheme == "ssl" then "tls" else scheme;
    schemes = {
      tcp = { };
      tls = { };
    };
    hint = "expected tcp or tls";
  };
in
{
  # ===== suite =====
  testSuiteTryParseSucceeds = {
    expr = digit.tryParse "7";
    expected = {
      success = true;
      value = 7;
      error = null;
    };
  };
  # The suite adds the prefix once, naming `parse`.
  testSuiteTryParseNamesParse = {
    expr = digit.tryParse "x";
    expected = {
      success = false;
      value = null;
      error = "libnet.digit.parse: not a digit: \"x\"";
    };
  };
  # A non-string never reaches the detail parser.
  testSuiteTryParseNonString = {
    expr = map (input: (digit.tryParse input).error) [
      7
      { _type = "digit"; }
    ];
    expected = [
      "libnet.digit.parse: expected string, got int"
      "libnet.digit.parse: expected string, got digit value"
    ];
  };
  testSuiteParse = {
    expr = map digit.parse [
      "0"
      "9"
    ];
    expected = [
      0
      9
    ];
  };
  testSuiteParseThrows = {
    expr = digit.parse "10";
    expectedError.msg = "^libnet\\.digit\\.parse: not a digit: \"10\"$";
  };
  testSuiteParseNonStringThrows = {
    expr = digit.parse null;
    expectedError.msg = "^libnet\\.digit\\.parse: expected string, got null$";
  };
  # Namespaces share their detail parsers with each other, not with users,
  # so no public namespace exports a `*Detail` attribute. `withLib` keeps
  # the core namespaces unchanged, which `tests/unit/with-lib.nix` checks.
  testSuiteDetailIsNotPublic = {
    expr = builtins.concatMap (
      namespace:
      map (name: "${namespace}.${name}") (
        builtins.filter (name: builtins.match ".*Detail" name != null) (
          builtins.attrNames (if builtins.isAttrs libnet.${namespace} then libnet.${namespace} else { })
        )
      )
    ) (builtins.attrNames libnet);
    expected = [ ];
  };
  testSuiteIsValid = {
    expr = map digit.isValid [
      "3"
      "x"
      ""
      3
      null
    ];
    expected = [
      true
      false
      false
      false
      false
    ];
  };

  # ===== isDecimal =====
  testIsDecimalAccepts = {
    expr = map parsing.isDecimal [
      "0"
      "7"
      "65535"
    ];
    expected = [
      true
      true
      true
    ];
  };
  testIsDecimalRejects = {
    expr = map parsing.isDecimal [
      ""
      "00"
      "07"
      "-1"
      "+1"
      " 1"
      "1a"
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

  # ===== isRepetitionOf =====
  testIsRepetitionOfAccepts = {
    expr = map (parsing.isRepetitionOf "[a-z]|%[0-9]") [
      "a"
      "abc"
      "%1"
      "a%1b%2"
    ];
    expected = [
      true
      true
      true
      true
    ];
  };
  testIsRepetitionOfRejects = {
    expr = map (parsing.isRepetitionOf "[a-z]|%[0-9]") [
      ""
      "A"
      "%"
      "a%"
      "%x"
      "ab1"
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
  # A repetition in builtins.match would exhaust the stack.
  testIsRepetitionOfLongInput = {
    expr = parsing.isRepetitionOf "[0-9]" (
      builtins.concatStringsSep "" (builtins.genList (_: "1") 100000)
    );
    expected = true;
  };

  # ===== hasLeadingZero =====
  testHasLeadingZeroAccepts = {
    expr = map parsing.hasLeadingZero [
      "00"
      "08"
      "0080"
    ];
    expected = [
      true
      true
      true
    ];
  };
  testHasLeadingZeroRejects = {
    expr = map parsing.hasLeadingZero [
      ""
      "0"
      "80"
      "0x"
      "-08"
    ];
    expected = [
      false
      false
      false
      false
      false
    ];
  };

  # ===== isDottedDigits =====
  testIsDottedDigitsAccepts = {
    expr = map parsing.isDottedDigits [
      "1"
      "10.0.0.1"
      "1."
    ];
    expected = [
      true
      true
      true
    ];
  };
  testIsDottedDigitsRejects = {
    expr = map parsing.isDottedDigits [
      ""
      "a.1"
      "1:2"
    ];
    expected = [
      false
      false
      false
    ];
  };

  # ===== decimal =====
  testDecimal0 = {
    expr = parsing.decimal 255 "0";
    expected = 0;
  };
  testDecimal42 = {
    expr = parsing.decimal 255 "42";
    expected = 42;
  };
  testDecimalAtMaximum = {
    expr = parsing.decimal 255 "255";
    expected = 255;
  };
  testDecimalAboveMaximum = {
    expr = parsing.decimal 255 "256";
    expected = null;
  };
  testDecimalMoreDigitsThanMaximum = {
    expr = parsing.decimal 255 "1000";
    expected = null;
  };
  testDecimalOverflowingDigits = {
    expr = parsing.decimal 65535 "99999999999999999999";
    expected = null;
  };
  testDecimalWrappingDigits = {
    # 2^64 + 80, which wraps to 80 where integer overflow is silent.
    expr = parsing.decimal 65535 "18446744073709551696";
    expected = null;
  };
  testDecimalLeadingZero = {
    expr = parsing.decimal 255 "007";
    expected = null;
  };
  testDecimalDoubleZero = {
    expr = parsing.decimal 255 "00";
    expected = null;
  };
  testDecimalEmpty = {
    expr = parsing.decimal 255 "";
    expected = null;
  };
  testDecimalAlpha = {
    expr = parsing.decimal 255 "a";
    expected = null;
  };
  testDecimalMixed = {
    expr = parsing.decimal 255 "12a";
    expected = null;
  };
  testDecimalNegative = {
    expr = parsing.decimal 255 "-1";
    expected = null;
  };
  testDecimalBelowOverflowLimit = {
    expr = parsing.decimal 999999999999999999 "999999999999999999";
    expected = 999999999999999999;
  };
  testDecimalMaximumAtOverflowLimitThrows = {
    expr = throws (parsing.decimal 1000000000000000000 "1");
    expected = true;
  };
  testDecimalPartialApplication = {
    expr = map (parsing.decimal 9) [
      "9"
      "10"
    ];
    expected = [
      9
      null
    ];
  };

  # ===== hexInt =====
  testHexInt0 = {
    expr = parsing.hexInt "0";
    expected = 0;
  };
  testHexIntFf = {
    expr = parsing.hexInt "ff";
    expected = 255;
  };
  testHexIntUpper = {
    expr = parsing.hexInt "FF";
    expected = 255;
  };
  testHexIntMixed = {
    expr = parsing.hexInt "1aB2";
    expected = 6834;
  };
  testHexIntEmpty = {
    expr = parsing.hexInt "";
    expected = null;
  };
  testHexIntNonHex = {
    expr = parsing.hexInt "g";
    expected = null;
  };
  testHexIntPrefix = {
    expr = parsing.hexInt "0x1";
    expected = null;
  };
  # Long text is rejected without exhausting the stack.
  testHexIntLongInput = {
    expr = parsing.hexInt (builtins.concatStringsSep "" (builtins.genList (_: "a") 100000) + "g");
    expected = null;
  };

  # ===== octet =====
  testOctet0 = {
    expr = parsing.octet "0";
    expected = 0;
  };
  testOctet255 = {
    expr = parsing.octet "255";
    expected = 255;
  };
  testOctetEmpty = {
    expr = parsing.octet "";
    expected = null;
  };
  testOctet256 = {
    expr = parsing.octet "256";
    expected = null;
  };
  testOctet4Digits = {
    expr = parsing.octet "1234";
    expected = null;
  };
  testOctetLeadingZero = {
    expr = parsing.octet "01";
    expected = null;
  };
  testOctetDoubleZero = {
    expr = parsing.octet "00";
    expected = null;
  };
  testOctetNonDigit = {
    expr = parsing.octet "1a";
    expected = null;
  };

  # ===== hexGroup =====
  testHexGroup0 = {
    expr = parsing.hexGroup "0";
    expected = 0;
  };
  testHexGroupMax = {
    expr = parsing.hexGroup "ffff";
    expected = 65535;
  };
  testHexGroupEmpty = {
    expr = parsing.hexGroup "";
    expected = null;
  };
  testHexGroupFiveCharacters = {
    expr = parsing.hexGroup "10000";
    expected = null;
  };
  testHexGroupNonHex = {
    expr = parsing.hexGroup "zz";
    expected = null;
  };

  # ===== hexByte =====
  testHexByte00 = {
    expr = parsing.hexByte "00";
    expected = 0;
  };
  testHexByteFf = {
    expr = parsing.hexByte "ff";
    expected = 255;
  };
  testHexByteOneCharacter = {
    expr = parsing.hexByte "f";
    expected = null;
  };
  testHexByteThreeCharacters = {
    expr = parsing.hexByte "fff";
    expected = null;
  };
  testHexByteEmpty = {
    expr = parsing.hexByte "";
    expected = null;
  };
  testHexByteNonHex = {
    expr = parsing.hexByte "zz";
    expected = null;
  };

  # ===== splitOn =====
  testSplitOnSimple = {
    expr = parsing.splitOn "," "a,b,c";
    expected = [
      "a"
      "b"
      "c"
    ];
  };
  testSplitOnNoDelimiter = {
    expr = parsing.splitOn "," "abc";
    expected = [ "abc" ];
  };
  testSplitOnTrailing = {
    expr = parsing.splitOn "," "a,b,";
    expected = [
      "a"
      "b"
      ""
    ];
  };
  testSplitOnLeading = {
    expr = parsing.splitOn "," ",a";
    expected = [
      ""
      "a"
    ];
  };
  testSplitOnConsecutive = {
    expr = parsing.splitOn "," ",,a";
    expected = [
      ""
      ""
      "a"
    ];
  };
  testSplitOnMultiChar = {
    expr = parsing.splitOn "::" "a::b::c";
    expected = [
      "a"
      "b"
      "c"
    ];
  };
  testSplitOnEmptyString = {
    expr = parsing.splitOn "," "";
    expected = [ "" ];
  };
  testSplitOnEmptyDelimiter = {
    expr = parsing.splitOn "" "abc";
    expected = [ "abc" ];
  };
  testSplitOnRepeatedMultiChar = {
    expr = parsing.splitOn "::" "a:::b::::c";
    expected = [
      "a"
      ":b"
      ""
      "c"
    ];
  };
  # The delimiter is literal text, not a regular expression.
  testSplitOnRegexSpecialDelimiters = {
    expr = map (delimiter: parsing.splitOn delimiter "a${delimiter}b") [
      "."
      "]"
      "]:"
      "["
      "("
      ")"
      "{"
      "}"
      "*"
      "+"
      "?"
      "|"
      "^"
      "$"
      "\\"
      "%"
      "://"
    ];
    expected = builtins.genList (_: [
      "a"
      "b"
    ]) 17;
  };
  testSplitOnDotIsNotAWildcard = {
    expr = parsing.splitOn "." "abc";
    expected = [ "abc" ];
  };
  # Recursing once per character would exceed the maximum call depth.
  testSplitOnLongInput =
    let
      parts = parsing.splitOn "." (builtins.concatStringsSep "." (builtins.genList (_: "a") 20000));
    in
    {
      expr = {
        length = builtins.length parts;
        allA = builtins.all (part: part == "a") parts;
      };
      expected = {
        length = 20000;
        allA = true;
      };
    };

  # ===== countOccurrences =====
  testCountZero = {
    expr = parsing.countOccurrences "," "abc";
    expected = 0;
  };
  testCountOne = {
    expr = parsing.countOccurrences "," "a,b";
    expected = 1;
  };
  testCountMany = {
    expr = parsing.countOccurrences "," "a,b,c,d";
    expected = 3;
  };
  testCountMultiChar = {
    expr = parsing.countOccurrences "::" "a::b::c";
    expected = 2;
  };
  testCountEmptyString = {
    expr = parsing.countOccurrences "," "";
    expected = 0;
  };

  # ===== startsWith =====
  testStartsWithYes = {
    expr = parsing.startsWith "ab" "abcdef";
    expected = true;
  };
  testStartsWithNo = {
    expr = parsing.startsWith "ac" "abcdef";
    expected = false;
  };
  testStartsWithWhole = {
    expr = parsing.startsWith "abc" "abc";
    expected = true;
  };
  testStartsWithLongerPrefix = {
    expr = parsing.startsWith "abcd" "abc";
    expected = false;
  };
  testStartsWithEmptyPrefix = {
    expr = parsing.startsWith "" "abc";
    expected = true;
  };
  testStartsWithEmptyBoth = {
    expr = parsing.startsWith "" "";
    expected = true;
  };

  # ===== endsWith =====
  testEndsWithYes = {
    expr = parsing.endsWith "ef" "abcdef";
    expected = true;
  };
  testEndsWithNo = {
    expr = parsing.endsWith "eg" "abcdef";
    expected = false;
  };
  testEndsWithWhole = {
    expr = parsing.endsWith "abc" "abc";
    expected = true;
  };
  testEndsWithLongerSuffix = {
    expr = parsing.endsWith "abcd" "bcd";
    expected = false;
  };
  testEndsWithEmptySuffix = {
    expr = parsing.endsWith "" "abc";
    expected = true;
  };
  testEndsWithEmptyBoth = {
    expr = parsing.endsWith "" "";
    expected = true;
  };

  # ===== splitScheme =====
  testSplitSchemeKeepsCase = {
    expr = parsing.splitScheme "TCP://192.0.2.1:80";
    expected = {
      scheme = "TCP";
      rest = "192.0.2.1:80";
    };
  };
  # Only the first separator splits, so a later one stays in the rest.
  testSplitSchemeKeepsLaterSeparators = {
    expr = parsing.splitScheme "unix:///run/a://b";
    expected = {
      scheme = "unix";
      rest = "/run/a://b";
    };
  };
  testSplitSchemeEmptyParts = {
    expr = parsing.splitScheme "://";
    expected = {
      scheme = "";
      rest = "";
    };
  };
  testSplitSchemeMissingSeparator = {
    expr = map parsing.splitScheme [
      ""
      "tcp:/x"
      "tcp:x"
    ];
    expected = [
      null
      null
      null
    ];
  };

  # ===== addressPrefix =====
  testAddressPrefixSplits = {
    expr = map addressPrefix [
      "v4/0"
      "v4/32"
      "v6/128"
    ];
    expected = map types.tryOk [
      {
        address._type = "ipv4";
        prefix = 0;
      }
      {
        address._type = "ipv4";
        prefix = 32;
      }
      {
        address._type = "ipv6";
        prefix = 128;
      }
    ];
  };
  testAddressPrefixSlashCount = {
    expr = map addressPrefix [
      "v4"
      "v4/1/2"
    ];
    expected = [
      (types.tryErr "missing '/': \"v4\"")
      (types.tryErr "more than one '/': \"v4/1/2\"")
    ];
  };
  # The address's detail comes back unchanged.
  testAddressPrefixKeepsAddressDetail = {
    expr = addressPrefix "x/24";
    expected = types.tryErr "bad address \"x\"";
  };
  testAddressPrefixInvalidPrefix = {
    expr = map addressPrefix [
      "v4/"
      "v4/x"
      "v4/08"
    ];
    expected = [
      (types.tryErr "invalid prefix \"\"")
      (types.tryErr "invalid prefix \"x\"")
      (types.tryErr "invalid prefix \"08\"")
    ];
  };
  # The prefix must fit the parsed address's family.
  testAddressPrefixOutOfRange = {
    expr = map addressPrefix [
      "v4/33"
      "v6/129"
    ];
    expected = [
      (types.tryErr "prefix /33 out of range")
      (types.tryErr "prefix /129 out of range")
    ];
  };

  # ===== splitKnownScheme =====
  testSplitKnownSchemeCanonicalizes = {
    expr = map splitKnownScheme [
      "tcp://a:1"
      "ssl://b://c"
    ];
    expected = map types.tryOk [
      {
        scheme = "tcp";
        rest = "a:1";
      }
      {
        scheme = "tls";
        rest = "b://c";
      }
    ];
  };
  testSplitKnownSchemeMissingSeparator = {
    expr = splitKnownScheme "tcp:/a";
    expected = types.tryErr "missing '<scheme>://': \"tcp:/a\"";
  };
  # Inputs containing `@` omit the quoted text so credentials do not
  # leak into error messages.
  testSplitKnownSchemeMissingSeparatorWithAt = {
    expr = map splitKnownScheme [
      "bob:hunter2@proxy.corp:3128"
      "tcp:/bob:hunter2@proxy.corp:3128"
    ];
    expected = [
      (types.tryErr "missing '<scheme>://'")
      (types.tryErr "missing '<scheme>://'")
    ];
  };
  # The unknown scheme is quoted as written, before canonicalizing.
  testSplitKnownSchemeUnknown = {
    expr = map splitKnownScheme [
      "TCP://a:1"
      "://a:1"
    ];
    expected = [
      (types.tryErr "unknown scheme \"TCP\" (expected tcp or tls)")
      (types.tryErr "unknown scheme \"\" (expected tcp or tls)")
    ];
  };
  testSplitKnownSchemeUnknownWithAt = {
    expr = map splitKnownScheme [
      "ftp://bob:hunter2@proxy.corp:3128"
      "bob:hunter2@proxy/tcp://a:1"
      "bob:hun://ter2@proxy.corp:3128"
    ];
    expected = [
      (types.tryErr "unknown scheme (expected tcp or tls)")
      (types.tryErr "unknown scheme (expected tcp or tls)")
      (types.tryErr "unknown scheme (expected tcp or tls)")
    ];
  };

  # ===== hasAt & quoteUnlessUserinfo =====
  testHasAt = {
    expr = map parsing.hasAt [
      ""
      "proxy.corp:3128"
      "@"
      "bob:hunter2@proxy.corp:3128"
      "a@b@c"
    ];
    expected = [
      false
      false
      true
      true
      true
    ];
  };
  testQuoteUnlessUserinfo = {
    expr = [
      (parsing.quoteUnlessUserinfo "proxy.corp:3128" ": " "proxy.corp:3128")
      (parsing.quoteUnlessUserinfo "ftp://h" " " "ftp")
      (parsing.quoteUnlessUserinfo "bob:hunter2@proxy.corp:3128" ": " "bob:hunter2@proxy.corp:3128")
      (parsing.quoteUnlessUserinfo "bob:hun://ter2@proxy.corp:3128" " " "bob:hun")
    ];
    expected = [
      ": \"proxy.corp:3128\""
      " \"ftp\""
      ""
      ""
    ];
  };
  testRedactAuthorityError = {
    expr = [
      (parsing.redactAuthorityError "/ter2@proxy.corp:3128" (types.tryOk "ok"))
      (parsing.redactAuthorityError "/pac" (types.tryErr "invalid port \"hun\""))
      (parsing.redactAuthorityError "/ter2@proxy.corp:3128" (types.tryErr "invalid port \"hun\""))
    ];
    expected = [
      (types.tryOk "ok")
      (types.tryErr "invalid port \"hun\"")
      (types.tryErr "malformed authority")
    ];
  };

  # ===== stripPrefix =====
  testStripPrefixSimple = {
    expr = parsing.stripPrefix "ab" "abcdef";
    expected = "cdef";
  };
  testStripPrefixWhole = {
    expr = parsing.stripPrefix "abc" "abc";
    expected = "";
  };
  testStripPrefixEmpty = {
    expr = parsing.stripPrefix "" "abc";
    expected = "abc";
  };

  # ===== uppercasePercentEncodings =====
  # Only the two hex digits after each `%` change case.
  testUppercasePercentEncodingsHexDigits = {
    expr = map parsing.uppercasePercentEncodings [
      "a%2fb"
      "%aB%Cd%ef"
      "%2f"
      "abc%4a%4A"
    ];
    expected = [
      "a%2Fb"
      "%AB%CD%EF"
      "%2F"
      "abc%4A%4A"
    ];
  };
  testUppercasePercentEncodingsKeepsOtherText = {
    expr = map parsing.uppercasePercentEncodings [
      ""
      "abc"
      "aBc%2fdef"
    ];
    expected = [
      ""
      "abc"
      "aBc%2Fdef"
    ];
  };

  # ===== toLowerAscii =====
  testToLowerAscii = {
    expr = map parsing.toLowerAscii [
      ""
      "abc"
      "ABCXYZ"
      "My_Host-123%2F"
      "TCP"
      "café"
    ];
    expected = [
      ""
      "abc"
      "abcxyz"
      "my_host-123%2f"
      "tcp"
      "café"
    ];
  };

  # ===== splitHostPort =====
  testSplitHostPortUnbracketed = {
    expr = map parsing.splitHostPort [
      "example.com"
      "1.2.3.4:80"
      ":80"
      "example.com:"
      ""
    ];
    expected = [
      {
        bracketed = false;
        host = "example.com";
        port = null;
      }
      {
        bracketed = false;
        host = "1.2.3.4";
        port = "80";
      }
      {
        bracketed = false;
        host = "";
        port = "80";
      }
      {
        bracketed = false;
        host = "example.com";
        port = "";
      }
      {
        bracketed = false;
        host = "";
        port = null;
      }
    ];
  };
  testSplitHostPortBracketed = {
    expr = map parsing.splitHostPort [
      "[::1]"
      "[::1]:80"
      "[2001:db8::1]:443"
      "[::1]:"
      "[]:80"
      "[::1]:80:90"
      "[::1]:80]:90"
    ];
    expected = [
      {
        bracketed = true;
        host = "::1";
        port = null;
      }
      {
        bracketed = true;
        host = "::1";
        port = "80";
      }
      {
        bracketed = true;
        host = "2001:db8::1";
        port = "443";
      }
      {
        bracketed = true;
        host = "::1";
        port = "";
      }
      {
        bracketed = true;
        host = "";
        port = "80";
      }
      {
        bracketed = true;
        host = "::1";
        port = "80:90";
      }
      {
        bracketed = true;
        host = "::1";
        port = "80]:90";
      }
    ];
  };
  testSplitHostPortRejectsMalformed = {
    expr = map parsing.splitHostPort [
      "[::1"
      "[::1]foo"
      "[a]b]:80"
      "[::1]]"
      "::1"
      "::1:80"
      "a:b:c"
    ];
    expected = [
      null
      null
      null
      null
      null
      null
      null
    ];
  };
  # Splits with builtins.split rather than recursing per character.
  testSplitHostPortLongInput =
    let
      longHost = builtins.concatStringsSep "" (builtins.genList (_: "a") 100000);
    in
    {
      expr = parsing.splitHostPort "${longHost}:80";
      expected = {
        bracketed = false;
        host = longHost;
        port = "80";
      };
    };

  # ===== addressPort =====
  testAddressPortParses = {
    expr = map addressPort [
      "v4:80"
      "[v6]:443"
      "[v6]:8000-8100"
      "v4:"
    ];
    expected = map types.tryOk [
      {
        address._type = "ipv4";
        port = "80";
      }
      {
        address._type = "ipv6";
        port = "443";
      }
      {
        address._type = "ipv6";
        port = "8000-8100";
      }
      {
        address._type = "ipv4";
        port = "";
      }
    ];
  };
  testAddressPortMalformedBracketed = {
    expr = map addressPort [
      "[v6]"
      "[v6"
      "[v6]foo"
      "[a]b]:80"
    ];
    expected = [
      (types.tryErr "malformed bracketed form \"[v6]\"")
      (types.tryErr "malformed bracketed form \"[v6\"")
      (types.tryErr "malformed bracketed form \"[v6]foo\"")
      (types.tryErr "malformed bracketed form \"[a]b]:80\"")
    ];
  };
  testAddressPortMissingPort = {
    expr = addressPort "v4";
    expected = types.tryErr "missing ':port' in \"v4\"";
  };
  testAddressPortUnbracketedIpv6 = {
    expr = map addressPort [
      "::1:80"
      "a:b:c"
    ];
    expected = [
      (types.tryErr "unbracketed IPv6 is ambiguous, use [addr]:port: \"::1:80\"")
      (types.tryErr "unbracketed IPv6 is ambiguous, use [addr]:port: \"a:b:c\"")
    ];
  };
  # Bracketed text uses the IPv6 parser and unbracketed text uses IPv4.
  testAddressPortInvalidFamily = {
    expr = map addressPort [
      "[v4]:80"
      "[bad]:80"
      "v6:80"
      ":80"
    ];
    expected = [
      (types.tryErr "invalid IPv6 in \"[v4]:80\"")
      (types.tryErr "invalid IPv6 in \"[bad]:80\"")
      (types.tryErr "invalid IPv4 in \"v6:80\"")
      (types.tryErr "invalid IPv4 in \":80\"")
    ];
  };
}
