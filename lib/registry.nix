/*
  libnet.registry

  Static lookup tables: bogon prefix lists for IPv4 and IPv6, common
  TCP/UDP well-known service ports, and ICMP / ICMPv6 type numbers.
  All entries are plain Nix literals — parse them through libnet.cidr
  or libnet.port as needed.

  Example:
    libnet.registry.ports.tcp.https
    => 443

    builtins.head libnet.registry.bogons.ipv4
    => "0.0.0.0/8"
*/
{
  bogons = {
    ipv4 = [
      "0.0.0.0/8"
      "10.0.0.0/8"
      "100.64.0.0/10"
      "127.0.0.0/8"
      "169.254.0.0/16"
      "172.16.0.0/12"
      # 192.0.0.0/24 (RFC 6890) without the globally reachable anycast
      # addresses 192.0.0.9 (RFC 7723) and 192.0.0.10 (RFC 8155).
      "192.0.0.0/29"
      "192.0.0.8/32"
      "192.0.0.11/32"
      "192.0.0.12/30"
      "192.0.0.16/28"
      "192.0.0.32/27"
      "192.0.0.64/26"
      "192.0.0.128/25"
      "192.0.2.0/24"
      "192.88.99.0/24"
      "192.168.0.0/16"
      "198.18.0.0/15"
      "198.51.100.0/24"
      "203.0.113.0/24"
      "224.0.0.0/4"
      "240.0.0.0/4"
    ];

    ipv6 = [
      "::/128"
      "::1/128"
      # IPv4-mapped (::ffff:0:0/96) in RFC 5952 canonical text.
      "::ffff:0.0.0.0/96"
      "64:ff9b:1::/48"
      "100::/64"
      "100:0:0:1::/64"
      # 2001::/23 (RFC 2928) without Teredo (2001::/32) and the globally
      # reachable 2001:1::1, 2001:1::2, 2001:1::3, 2001:3::/32,
      # 2001:4:112::/48, 2001:20::/28 and 2001:30::/28. Includes the
      # benchmarking block 2001:2::/48 and the deprecated ORCHID block
      # 2001:10::/28.
      "2001:1::/128"
      "2001:1::4/126"
      "2001:1::8/125"
      "2001:1::10/124"
      "2001:1::20/123"
      "2001:1::40/122"
      "2001:1::80/121"
      "2001:1::100/120"
      "2001:1::200/119"
      "2001:1::400/118"
      "2001:1::800/117"
      "2001:1::1000/116"
      "2001:1::2000/115"
      "2001:1::4000/114"
      "2001:1::8000/113"
      "2001:1::1:0/112"
      "2001:1::2:0/111"
      "2001:1::4:0/110"
      "2001:1::8:0/109"
      "2001:1::10:0/108"
      "2001:1::20:0/107"
      "2001:1::40:0/106"
      "2001:1::80:0/105"
      "2001:1::100:0/104"
      "2001:1::200:0/103"
      "2001:1::400:0/102"
      "2001:1::800:0/101"
      "2001:1::1000:0/100"
      "2001:1::2000:0/99"
      "2001:1::4000:0/98"
      "2001:1::8000:0/97"
      "2001:1::1:0:0/96"
      "2001:1::2:0:0/95"
      "2001:1::4:0:0/94"
      "2001:1::8:0:0/93"
      "2001:1::10:0:0/92"
      "2001:1::20:0:0/91"
      "2001:1::40:0:0/90"
      "2001:1::80:0:0/89"
      "2001:1::100:0:0/88"
      "2001:1::200:0:0/87"
      "2001:1::400:0:0/86"
      "2001:1::800:0:0/85"
      "2001:1::1000:0:0/84"
      "2001:1::2000:0:0/83"
      "2001:1::4000:0:0/82"
      "2001:1::8000:0:0/81"
      "2001:1:0:0:1::/80"
      "2001:1:0:0:2::/79"
      "2001:1:0:0:4::/78"
      "2001:1:0:0:8::/77"
      "2001:1:0:0:10::/76"
      "2001:1:0:0:20::/75"
      "2001:1:0:0:40::/74"
      "2001:1:0:0:80::/73"
      "2001:1:0:0:100::/72"
      "2001:1:0:0:200::/71"
      "2001:1:0:0:400::/70"
      "2001:1:0:0:800::/69"
      "2001:1:0:0:1000::/68"
      "2001:1:0:0:2000::/67"
      "2001:1:0:0:4000::/66"
      "2001:1:0:0:8000::/65"
      "2001:1:0:1::/64"
      "2001:1:0:2::/63"
      "2001:1:0:4::/62"
      "2001:1:0:8::/61"
      "2001:1:0:10::/60"
      "2001:1:0:20::/59"
      "2001:1:0:40::/58"
      "2001:1:0:80::/57"
      "2001:1:0:100::/56"
      "2001:1:0:200::/55"
      "2001:1:0:400::/54"
      "2001:1:0:800::/53"
      "2001:1:0:1000::/52"
      "2001:1:0:2000::/51"
      "2001:1:0:4000::/50"
      "2001:1:0:8000::/49"
      "2001:1:1::/48"
      "2001:1:2::/47"
      "2001:1:4::/46"
      "2001:1:8::/45"
      "2001:1:10::/44"
      "2001:1:20::/43"
      "2001:1:40::/42"
      "2001:1:80::/41"
      "2001:1:100::/40"
      "2001:1:200::/39"
      "2001:1:400::/38"
      "2001:1:800::/37"
      "2001:1:1000::/36"
      "2001:1:2000::/35"
      "2001:1:4000::/34"
      "2001:1:8000::/33"
      "2001:2::/32"
      "2001:4::/40"
      "2001:4:100::/44"
      "2001:4:110::/47"
      "2001:4:113::/48"
      "2001:4:114::/46"
      "2001:4:118::/45"
      "2001:4:120::/43"
      "2001:4:140::/42"
      "2001:4:180::/41"
      "2001:4:200::/39"
      "2001:4:400::/38"
      "2001:4:800::/37"
      "2001:4:1000::/36"
      "2001:4:2000::/35"
      "2001:4:4000::/34"
      "2001:4:8000::/33"
      "2001:5::/32"
      "2001:6::/31"
      "2001:8::/29"
      "2001:10::/28"
      "2001:40::/26"
      "2001:80::/25"
      "2001:100::/24"
      "2001:db8::/32"
      "3fff::/20"
      "5f00::/16"
      "fc00::/7"
      "fe80::/10"
      "fec0::/10"
      "ff00::/8"
    ];
  };

  # Single source of truth for port numbers: libnet.url.schemes
  # references this table for its scheme default ports.
  ports = {
    tcp = {
      ftpData = 20;
      ftp = 21;
      ssh = 22;
      telnet = 23;
      smtp = 25;
      dns = 53;
      http = 80;
      pop3 = 110;
      imap = 143;
      bgp = 179;
      ldap = 389;
      https = 443;
      smtps = 465;
      submission = 587;
      ldaps = 636;
      dnsTls = 853;
      rsync = 873;
      ftps = 990;
      imaps = 993;
      pop3s = 995;
      mqtt = 1883;
      mysql = 3306;
      rdp = 3389;
      svn = 3690;
      xmpp = 5222;
      postgres = 5432;
      amqps = 5671;
      amqp = 5672;
      vnc = 5900;
      redis = 6379;
      irc = 6667;
      ircs = 6697;
      mqtts = 8883;
      elasticsearch = 9200;
      git = 9418;
      memcached = 11211;
      mongodb = 27017;
    };

    udp = {
      dns = 53;
      tftp = 69;
      ntp = 123;
      snmp = 161;
      snmpTrap = 162;
      dnsQuic = 853;
      rdp = 3389;
      coap = 5683;
      coaps = 5684;
      memcached = 11211;
    };
  };

  icmpTypes = {
    ipv4 = {
      echoReply = 0;
      destinationUnreachable = 3;
      redirect = 5;
      echoRequest = 8;
      routerAdvertisement = 9;
      routerSolicitation = 10;
      timeExceeded = 11;
      parameterProblem = 12;
      extendedEchoRequest = 42;
      extendedEchoReply = 43;
    };

    ipv6 = {
      destinationUnreachable = 1;
      packetTooBig = 2;
      timeExceeded = 3;
      parameterProblem = 4;
      echoRequest = 128;
      echoReply = 129;
      multicastListenerQuery = 130;
      multicastListenerReport = 131;
      multicastListenerDone = 132;
      routerSolicitation = 133;
      routerAdvertisement = 134;
      neighborSolicitation = 135;
      neighborAdvertisement = 136;
      redirect = 137;
      multicastListenerReportV2 = 143;
      multicastRouterAdvertisement = 151;
      multicastRouterSolicitation = 152;
      multicastRouterTermination = 153;
      rplControl = 155;
      duplicateAddressRequest = 157;
      duplicateAddressConfirmation = 158;
      mplControl = 159;
      extendedEchoRequest = 160;
      extendedEchoReply = 161;
    };
  };
}
