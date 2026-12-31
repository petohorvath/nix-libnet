{ internal, ... }:
let
  inherit (internal) types;

  # Minimal tagged fixtures — only _type matters for this module.
  ipv4 = {
    _type = "ipv4";
    value = 0;
  };
  ipv6 = {
    _type = "ipv6";
    words = [
      0
      0
      0
      0
    ];
  };
  mac = {
    _type = "mac";
    value = 0;
  };
  untagged = {
    value = 0;
  };
in
{
  # ===== hasTag =====
  testHasTagMatch = {
    expr = types.hasTag "ipv4" ipv4;
    expected = true;
  };
  testHasTagMismatch = {
    expr = types.hasTag "ipv6" ipv4;
    expected = false;
  };
  testHasTagUntagged = {
    expr = types.hasTag "ipv4" untagged;
    expected = false;
  };
  testHasTagString = {
    expr = types.hasTag "ipv4" "1.2.3.4";
    expected = false;
  };
  testHasTagInt = {
    expr = types.hasTag "ipv4" 42;
    expected = false;
  };
  testHasTagNull = {
    expr = types.hasTag "ipv4" null;
    expected = false;
  };

  # ===== bothHaveTag =====
  testBothHaveTagMatch = {
    expr = types.bothHaveTag "ipv4" ipv4 ipv4;
    expected = true;
  };
  testBothHaveTagLeftMismatch = {
    expr = types.bothHaveTag "ipv4" ipv6 ipv4;
    expected = false;
  };
  testBothHaveTagRightMismatch = {
    expr = types.bothHaveTag "ipv4" ipv4 ipv6;
    expected = false;
  };
  testBothHaveTagUntagged = {
    expr = types.bothHaveTag "ipv4" untagged untagged;
    expected = false;
  };
  testBothHaveTagNonAttrs = {
    expr = types.bothHaveTag "ipv4" "1.2.3.4" 42;
    expected = false;
  };

  # ===== IP-axis predicates =====
  testIsIpv4Yes = {
    expr = types.isIpv4 ipv4;
    expected = true;
  };
  testIsIpv4NotV6 = {
    expr = types.isIpv4 ipv6;
    expected = false;
  };
  testIsIpv4String = {
    expr = types.isIpv4 "1.2.3.4";
    expected = false;
  };
  testIsIpv6Yes = {
    expr = types.isIpv6 ipv6;
    expected = true;
  };
  testIsIpv6NotV4 = {
    expr = types.isIpv6 ipv4;
    expected = false;
  };
  testIsIpV4 = {
    expr = types.isIp ipv4;
    expected = true;
  };
  testIsIpV6 = {
    expr = types.isIp ipv6;
    expected = true;
  };
  testIsIpMac = {
    expr = types.isIp mac;
    expected = false;
  };
  testIsIpString = {
    expr = types.isIp "1.2.3.4";
    expected = false;
  };

  # ===== tryOk / tryErr =====
  testTryOkSuccess = {
    expr = (types.tryOk 42).success;
    expected = true;
  };
  testTryOkValue = {
    expr = (types.tryOk 42).value;
    expected = 42;
  };
  testTryOkError = {
    expr = (types.tryOk 42).error;
    expected = null;
  };
  testTryErrSuccess = {
    expr = (types.tryErr "boom").success;
    expected = false;
  };
  testTryErrValue = {
    expr = (types.tryErr "boom").value;
    expected = null;
  };
  testTryErrError = {
    expr = (types.tryErr "boom").error;
    expected = "boom";
  };

  # ===== mkStrict =====
  testMkStrictTagsFields = {
    expr = types.mkStrict "pair" {
      first = 1;
      second = 2;
    };
    expected = {
      _type = "pair";
      first = 1;
      second = 2;
    };
  };
  # Reading only the tag still forces every field, so a constructor
  # throws for a bad argument when it builds the value.
  testMkStrictForcesFields = {
    expr =
      (types.mkStrict "pair" {
        first = 1;
        second = throw "bad second";
      })._type;
    expectedError.msg = "^bad second$";
  };
  # Fields are forced in name order, so the error of the first bad field
  # by name wins.
  testMkStrictForcesInNameOrder = {
    expr =
      (types.mkStrict "pair" {
        second = throw "bad second";
        first = throw "bad first";
      })._type;
    expectedError.msg = "^bad first$";
  };
  # Fields are forced to weak head normal form only.
  testMkStrictKeepsNestedValuesLazy = {
    expr =
      (types.mkStrict "pair" {
        first = [ (throw "bad element") ];
      })._type;
    expected = "pair";
  };
}
