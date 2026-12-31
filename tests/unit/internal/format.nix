{ internal, ... }:
let
  formatting = internal.format;
in
{
  # ===== hex1 =====
  testHex1Of0 = {
    expr = formatting.hex1 0;
    expected = "0";
  };
  testHex1Of9 = {
    expr = formatting.hex1 9;
    expected = "9";
  };
  testHex1Of10 = {
    expr = formatting.hex1 10;
    expected = "a";
  };
  testHex1Of15 = {
    expr = formatting.hex1 15;
    expected = "f";
  };

  # ===== hex2 =====
  testHex2Of0 = {
    expr = formatting.hex2 0;
    expected = "00";
  };
  testHex2Of1 = {
    expr = formatting.hex2 1;
    expected = "01";
  };
  testHex2Of15 = {
    expr = formatting.hex2 15;
    expected = "0f";
  };
  testHex2Of16 = {
    expr = formatting.hex2 16;
    expected = "10";
  };
  testHex2Of255 = {
    expr = formatting.hex2 255;
    expected = "ff";
  };

  # ===== hex4 =====
  testHex4Of0 = {
    expr = formatting.hex4 0;
    expected = "0000";
  };
  testHex4Of1 = {
    expr = formatting.hex4 1;
    expected = "0001";
  };
  testHex4Of255 = {
    expr = formatting.hex4 255;
    expected = "00ff";
  };
  testHex4Of0x1234 = {
    expr = formatting.hex4 4660;
    expected = "1234";
  };
  testHex4Max = {
    expr = formatting.hex4 65535;
    expected = "ffff";
  };

  # ===== ipv4 =====
  testIpv4DottedQuad = {
    expr = formatting.ipv4 3221225985;
    expected = "192.0.2.1";
  };
  testIpv4Bounds = {
    expr = map formatting.ipv4 [
      0
      4294967295
    ];
    expected = [
      "0.0.0.0"
      "255.255.255.255"
    ];
  };

  # ===== ipv6 =====
  testIpv6CompressesLongestZeroRun = {
    expr = formatting.ipv6 [
      536939960
      0
      0
      1
    ];
    expected = "2001:db8::1";
  };
  testIpv6Unspecified = {
    expr = formatting.ipv6 [
      0
      0
      0
      0
    ];
    expected = "::";
  };
  testIpv6DropsLeadingZerosInGroups = {
    expr = formatting.ipv6 [
      983056
      16711936
      4294901760
      65538
    ];
    expected = "f:10:ff:100:ffff:0:1:2";
  };
  testIpv6NoZeros = {
    expr = formatting.ipv6 [
      65538
      196612
      327686
      458760
    ];
    expected = "1:2:3:4:5:6:7:8";
  };
  # A single zero group is not compressed (RFC 5952 section 4.2.2).
  testIpv6SingleZeroGroup = {
    expr = formatting.ipv6 [
      536939960
      1
      65537
      65537
    ];
    expected = "2001:db8:0:1:1:1:1:1";
  };
  testIpv6PrefersLongerZeroRun = {
    expr = formatting.ipv6 [
      0
      65536
      0
      65537
    ];
    expected = "0:0:1::1:1";
  };
  # Equal-length runs compress the first (RFC 5952 section 4.2.3).
  testIpv6TieCompressesFirstRun = {
    expr = formatting.ipv6 [
      0
      65536
      1
      65537
    ];
    expected = "::1:0:0:1:1:1";
  };
  testIpv6LeadingZeroRun = {
    expr = formatting.ipv6 [
      0
      1
      65537
      65537
    ];
    expected = "::1:1:1:1:1";
  };
  testIpv6TrailingZeroRun = {
    expr = formatting.ipv6 [
      65537
      65537
      65536
      0
    ];
    expected = "1:1:1:1:1::";
  };
  testIpv6Ipv4Mapped = {
    expr = formatting.ipv6 [
      0
      0
      65535
      3221225985
    ];
    expected = "::ffff:192.0.2.1";
  };
}
