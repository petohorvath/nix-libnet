# libnet

libnet is a pure-Nix library of validated network values: addresses, networks, ports, names, connection and bind targets, and bounded URL forms. Each value is parsed from text, carries its kind, and supports the operations meaningful to that kind.

## Values

**Tagged value**:
An attribute set whose `_type` names its kind, produced by a library constructor. Every libnet value is one.
_Avoid_: object, record, struct

**Namespace**:
The attribute under `libnet` that owns one kind of value and its operations, such as `libnet.cidr`.
_Avoid_: module, family (when meaning the namespace)

**Family**:
The IP version of an address-bearing value: IPv4 or IPv6.
_Avoid_: version (except for the `version` accessor), protocol

**Pass-through union**:
A namespace that accepts several kinds and returns the member's own tagged value, adding no tag of its own: `ip`, `dnsName`, `host`, `urlHost`, `endpoint`, `bindpoint`.
_Avoid_: sum type, wrapper

**Canonical text**:
The single text form a value's `toString` emits, such as RFC 5952 IPv6, the colon-separated lowercase MAC or a lowercase domain.
_Avoid_: normalized string, pretty form

## Addresses

**Address**:
A single IPv4 or IPv6 address.
_Avoid_: IP (as a noun for the value), host

**MAC address**:
A 48-bit IEEE 802 hardware address (EUI-48).
_Avoid_: hardware address, ethernet address

**OUI** and **NIC**:
The upper and lower 24 bits of a MAC address: the organization identifier and the device-specific part.

**Modified EUI-64**:
The 64-bit IPv6 interface identifier derived from a MAC address per RFC 4291, with `ff:fe` inserted and the universal/local bit flipped.

**Bogon**:
An address in a special-purpose block that IANA marks as not globally reachable, or in a multicast or deprecated block.
_Avoid_: martian, reserved address

**Global address**:
An address in no bogon block. For IPv6 this also excludes the IPv4-compatible, 6to4 and Teredo transition forms.
_Avoid_: public address

## Networks

**CIDR**:
A block of addresses written `address/prefix`, with every host bit zero. Text with host bits set, such as `10.0.0.5/24`, is an interface address.
_Avoid_: subnet (as the type name), netblock, network (as the type name)

**Network address**:
The lowest address of a CIDR, with every host bit zero.
_Avoid_: network (for the address)

**Top address**:
The highest address of a CIDR, with every host bit set; for an IPv4 block of `/30` or shorter, the broadcast address.

**Prefix**:
The number of leading network bits in a CIDR or interface address.
_Avoid_: mask length, netmask (which is the address form of the prefix)

**Usable host**:
An address in a CIDR between its first and last host, excluding the network and broadcast addresses where the family and prefix reserve them.
_Avoid_: host (the `host` namespace means address-or-name)

**IP range**:
A contiguous, same-family span of addresses from one address to another, with no alignment constraint.
_Avoid_: address pool, range (unqualified)

**Interface address**:
An address together with the prefix of the CIDR it sits on, host bits preserved: "address X is on CIDR Y".
_Avoid_: interface, CIDR (when the host bits matter)

**Interface name**:
A Linux network interface name such as `eth0`, valid under the kernel's `dev_valid_name` rules.
_Avoid_: interface, device, NIC

## Ports and transports

**Port**:
A transport-layer port number from 0 to 65535, classified as well-known, registered or dynamic per RFC 6335.

**Port range**:
A contiguous span of ports, possibly a single port.
_Avoid_: port list, port set

**Transport**:
One of the port-bearing transport-layer protocols `tcp`, `udp` and `sctp`.
_Avoid_: protocol, proto, L4

## Names

**Hostname**:
A single RFC 1123 label of 1 to 63 characters, the shape of a Linux kernel hostname.
_Avoid_: host, short name

**Domain**:
A DNS name of two or more labels, at most 253 characters, whose rightmost label is not numeric.
_Avoid_: FQDN, zone

**DNS name**:
A hostname or a domain that no resolver reads as an IPv4 address, so never `127.1`, `010.0.0.1` or `0x7f.0.0.1`.
_Avoid_: name (unqualified)

**Host**:
An address or a DNS name: the thing a client can be pointed at.
_Avoid_: target, server

**URL host**:
The host component of a URL authority under RFC 3986: an IP literal or a looser registered name with no DNS label structure.
_Avoid_: host (when the URL grammar applies)

**Registered name**:
An RFC 3986 URL host that no client reads as an IP address: a name that admits `_`, `~`, sub-delimiters and percent-encoding, with no DNS label structure.
_Avoid_: hostname, domain (in the URL grammar)

## Targets

**Endpoint**:
A complete connection target answering "connect to where?": an IP endpoint, a DNS endpoint or a Unix socket. It never holds an absent address or a port range; the unspecified address and port 0 are valid in it and are not wildcards.
_Avoid_: address, destination, socket address

**IP endpoint**:
An address and a port, such as `[::1]:443`.

**DNS endpoint**:
A DNS name and a port, such as `pool.ntp.org:123`; its DNS name is unresolved.

**Unix socket**:
A Unix domain socket path, either a pathname (`/run/foo.sock`) or an abstract name (`@foo`). It is a complete target with no port and serves both connect and bind.
_Avoid_: socket path, UDS

**Bindpoint**:
A local bind target answering "bind where?": an IP bindpoint or a Unix socket. It carries what `bind(2)` takes, never a transport or a DNS name.
_Avoid_: listen address, listener

**IP bindpoint**:
An optional address and a port range, such as `:8080` or `[::1]:5000-6000`.

**Wildcard address**:
An IP bindpoint address meaning "every local interface": absent, `*`, `any`, `0.0.0.0`, `[::]` or `[::ffff:0.0.0.0]`.
_Avoid_: any address, unspecified (which names the address `0.0.0.0` / `::` itself)

## URL forms

**Socket URL**:
An endpoint under a socket scheme, `<scheme>://<endpoint>`, such as `tcp://1.2.3.4:80` or `unix:///run/foo.sock`.

**Bind URL**:
A bindpoint under a socket scheme, `<scheme>://<bindpoint>`, such as `tcp://:8080`: the bind-side peer of a socket URL.

**Secure socket URL**:
An IP or DNS endpoint reached over TLS, `<scheme>://<endpoint>`, whose scheme is `tls`, `dtls` or `quic`.

**URL**:
An absolute hierarchical URL over a closed scheme registry, with components stored as written, never percent-decoded.
_Avoid_: URI, link

**Authority**:
The `[userinfo@]host[:port]` component of a URL, usable on its own.

**Proxy URL**:
The location of a proxy server, `<scheme>://<authority>`, with an HTTP or SOCKS scheme and a required port.

**Scheme registry**:
The closed set of schemes a URL form accepts, each with its transport, whether it is a secure scheme, and, for URLs, its default port.
_Avoid_: registry (unqualified, which is the `registry` namespace)

**Secure scheme**:
A scheme whose protocol encrypts the connection, such as `https`, `ssh` or `tls`.
_Avoid_: TLS scheme (`ssh` is secure without TLS)

## Bounded integers

**Bounded integer**:
A tagged integer restricted to a protocol-defined range, written in decimal: port, VLAN ID, MTU and ICMP type.

**VLAN ID**:
An IEEE 802.1Q VLAN identifier from 1 to 4094.

**MTU**:
An IP maximum transmission unit from 68 to 65535 bytes.

**ICMP type**:
The 8-bit message type of an ICMP or ICMPv6 message, shared by both families.

## Integration

**Registry**:
Static lookup tables of plain literals: bogon CIDRs, well-known service ports and ICMP type numbers.
_Avoid_: constants, database

**Module type**:
A NixOS option type for a libnet kind, available through `libnet.withLib lib` and, prebuilt, in the flake's `lib` output.
_Avoid_: option type (unqualified), NixOS type
