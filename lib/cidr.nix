/*
  libnet.cidr

  Parse and operate on CIDR blocks (IPv4 and IPv6). A block always
  stores its network address: host bits are rejected, and
  `interfaceAddress` holds a host address with its prefix. Provides
  network address, broadcast, and host derivation, prefix arithmetic
  (subnets, supernet), and set operations (summarize, exclude, intersect).

  Example:
    libnet.cidr.parse "192.0.2.0/24"
    => { _type = "cidr"; networkAddress = <ipv4 192.0.2.0>; prefix = 24; }

    libnet.cidr.toString (libnet.cidr.parse "2001:DB8::/32")
    => "2001:db8::/32"
*/
let
  address = import ./internal/address.nix;
  bits = import ./internal/bits.nix;
  comparison = import ./internal/comparison.nix;
  errors = import ./internal/errors.nix;
  parsing = import ./internal/parse.nix;
  types = import ./internal/types.nix;
  ip = import ./ip.nix;
  ipv4 = import ./ipv4.nix;
  ipv6 = import ./ipv6.nix;

  # Callers guarantee `addressValue` has no host bits for `prefixLength`.
  mk =
    addressValue: prefixLength:
    types.mkStrict "cidr" {
      networkAddress = addressValue;
      prefix = prefixLength;
    };

  maxPrefix = addressValue: if types.isIpv4 addressValue then 32 else 128;

  # ===== Argument kinds =====

  /*
    Each returns its argument, throwing for the wrong kind on behalf of
    the public `function`. The unchecked helpers below, such as
    `topAddressOf` and `order`, take values the public function has
    already checked.
  */
  cidrArgument = function: errors.expectKind "cidr.${function}" "cidr";
  intArgument = function: errors.intArgument "cidr.${function}";
  addressArgument = function: errors.expect "cidr.${function}" "ipv4 or ipv6 value" types.isIp;

  # Check both block operands of a binary `function`, then apply
  # `relation` to them.
  binary =
    function: relation: a: b:
    relation (cidrArgument function a) (cidrArgument function b);

  # Check the non-negative bit count that `subnets` and `supernet` take.
  bitCountArgument =
    function: n:
    let
      count = intArgument function n;
    in
    if count < 0 then
      errors.fail "cidr.${function}" "n must not be negative: ${builtins.toString count}"
    else
      count;

  # ===== Mask helpers =====

  # IPv4 netmask as an unsigned 32-bit int.
  netmaskV4Int =
    prefixLength:
    if prefixLength == 0 then
      0
    else if prefixLength == 32 then
      bits.mask32
    else
      bits.shl (32 - prefixLength) (bits.mask prefixLength);

  hostmaskV4Int = prefixLength: bits.mask32 - (netmaskV4Int prefixLength);

  # Netmask bits of IPv6 word `i` (0..3) for the whole-address prefix length.
  wordMaskIpv6 =
    i: prefixLength:
    let
      keptBits = prefixLength - 32 * i;
    in
    if keptBits <= 0 then
      0
    else if keptBits >= 32 then
      bits.mask32
    else
      bits.shl (32 - keptBits) (bits.mask keptBits);

  wordHostmaskIpv6 = i: prefixLength: bits.mask32 - (wordMaskIpv6 i prefixLength);

  # The network address of the block that `addressValue` falls in at
  # `prefixLength`.
  zeroHostBits =
    addressValue: prefixLength:
    if types.isIpv4 addressValue then
      ipv4.fromInt (builtins.bitAnd (ipv4.toInt addressValue) (netmaskV4Int prefixLength))
    else
      let
        words = ipv6.toWords addressValue;
      in
      ipv6.fromWords (
        builtins.genList (i: builtins.bitAnd (builtins.elemAt words i) (wordMaskIpv6 i prefixLength)) 4
      );

  hasHostBits =
    addressValue: prefixLength: !(ip.eq addressValue (zeroHostBits addressValue prefixLength));

  # The detail `parse` and `make` report for an address with host bits set.
  hostBitsError =
    addressValue: prefixLength:
    let
      prefixText = builtins.toString prefixLength;
    in
    "host bits set in \"${ip.toString addressValue}/${prefixText}\"; the CIDR is ${ip.toString (zeroHostBits addressValue prefixLength)}/${prefixText}, and interfaceAddress keeps a host address with its prefix";

  # ===== Parsing =====

  /*
    Parse a CIDR block: the detail parser of the parsing suite.

    `input`: `address/prefix` string such as `10.0.0.0/24` or
    `2001:db8::/32`; host bits must be zero.

    Returns a tryResult whose `value` is a cidr value, or whose `error`
    is the detail of the failure.
  */
  tryParseDetail =
    input:
    let
      result = parsing.addressPrefix ip.tryParseDetail input;
      inherit (result.value) address prefix;
    in
    if !result.success then
      result
    else if hasHostBits address prefix then
      types.tryErr (hostBitsError address prefix)
    else
      types.tryOk (mk address prefix);

  parsers = parsing.suite "cidr" tryParseDetail;

  /*
    Format a CIDR block as `address/prefix`.

    `cidr`: cidr value.

    Returns a string.
  */
  toString =
    cidr:
    let
      block = cidrArgument "toString" cidr;
    in
    "${ip.toString block.networkAddress}/${builtins.toString block.prefix}";

  /*
    Build a CIDR block from an address and a prefix length.

    `ip`: ipv4 or ipv6 network address; host bits must be zero.
    `prefixLength`: integer in [0, 32] for IPv4 or [0, 128] for IPv6.

    Returns a cidr value; throws on a non-address, a non-integer or
    out-of-range prefix, or set host bits.
  */
  make =
    ip: prefixLength:
    let
      address = addressArgument "make" ip;
      checkedPrefix = intArgument "make" prefixLength;
      prefixMax = maxPrefix address;
    in
    if checkedPrefix < 0 || checkedPrefix > prefixMax then
      errors.fail "cidr.make" "prefix out of range [0, ${builtins.toString prefixMax}]: ${builtins.toString checkedPrefix}"
    else if hasHostBits address checkedPrefix then
      errors.fail "cidr.make" (hostBitsError address checkedPrefix)
    else
      mk address checkedPrefix;

  /*
    Wrap a single address as a host-sized block.

    `ip`: ipv4 or ipv6 value.

    Returns a /32 or /128 cidr value; throws for any other value.
  */
  fromAddress =
    ip:
    let
      address = addressArgument "fromAddress" ip;
    in
    mk address (maxPrefix address);

  # ===== Accessors / predicates =====

  /*
    Read the network address of a CIDR block.

    `cidr`: cidr value.

    Returns the ipv4 or ipv6 value with the host bits zero.
  */
  networkAddress = cidr: (cidrArgument "networkAddress" cidr).networkAddress;

  /*
    Read the prefix length of a CIDR block.

    `cidr`: cidr value.

    Returns an integer.
  */
  prefix = cidr: (cidrArgument "prefix" cidr).prefix;

  /*
    Report the address family of a CIDR block.

    `cidr`: cidr value.

    Returns 4 or 6.
  */
  version = cidr: ip.version (cidrArgument "version" cidr).networkAddress;

  /*
    Check whether a CIDR block is IPv4.

    `cidr`: cidr value.

    Returns a Boolean.
  */
  isIpv4 = cidr: types.isIpv4 (cidrArgument "isIpv4" cidr).networkAddress;

  /*
    Check whether a CIDR block is IPv6.

    `cidr`: cidr value.

    Returns a Boolean.
  */
  isIpv6 = cidr: types.isIpv6 (cidrArgument "isIpv6" cidr).networkAddress;

  /*
    Structural check for a tagged CIDR block.

    `value`: any value.

    Returns true only for cidr values.
  */
  is = value: types.hasTag "cidr" value;

  # ===== Derived values =====

  # The network address with all host bits set.
  topAddressOf =
    block:
    let
      base = block.networkAddress;
      prefixLength = block.prefix;
    in
    if types.isIpv4 base then
      ipv4.fromInt (builtins.bitOr (ipv4.toInt base) (hostmaskV4Int prefixLength))
    else
      let
        words = ipv6.toWords base;
      in
      ipv6.fromWords (
        builtins.genList (i: builtins.bitOr (builtins.elemAt words i) (wordHostmaskIpv6 i prefixLength)) 4
      );

  /*
    Compute the IPv4 broadcast address of a CIDR block.

    `cidr`: IPv4 cidr value of prefix /30 or shorter.

    Returns the ipv4 value with all host bits set; throws for IPv6, which
    has no broadcast, and for /31 and /32, whose addresses are all hosts
    (RFC 3021).
  */
  broadcast =
    cidr:
    let
      block = cidrArgument "broadcast" cidr;
    in
    if types.isIpv6 block.networkAddress then
      errors.fail "cidr.broadcast" "IPv6 has no broadcast"
    else if block.prefix == 31 then
      errors.fail "cidr.broadcast" "/31 has no broadcast (RFC 3021)"
    else if block.prefix == 32 then
      errors.fail "cidr.broadcast" "/32 has no broadcast"
    else
      topAddressOf block;

  /*
    Compute the highest address of a CIDR block in either family.

    `cidr`: cidr value.

    Returns the network address with all host bits set.
  */
  topAddress = cidr: topAddressOf (cidrArgument "topAddress" cidr);

  /*
    Express the prefix length as an address-form netmask.

    `cidr`: cidr value.

    Returns an address of the block's family, e.g. `255.255.255.0` for /24.
  */
  netmask =
    cidr:
    let
      block = cidrArgument "netmask" cidr;
    in
    if types.isIpv4 block.networkAddress then
      ipv4.fromInt (netmaskV4Int block.prefix)
    else
      ipv6.fromWords (builtins.genList (i: wordMaskIpv6 i block.prefix) 4);

  /*
    Express the host part as an address-form mask, the inverse of
    `netmask`.

    `cidr`: cidr value.

    Returns an address of the block's family, e.g. `0.0.0.255` for /24.
  */
  hostmask =
    cidr:
    let
      block = cidrArgument "hostmask" cidr;
    in
    if types.isIpv4 block.networkAddress then
      ipv4.fromInt (hostmaskV4Int block.prefix)
    else
      ipv6.fromWords (builtins.genList (i: wordHostmaskIpv6 i block.prefix) 4);

  # The address count of `block`, throwing on behalf of `function` when
  # it reaches 2^63, which a Nix int cannot hold.
  sizeFor =
    function: block:
    let
      hostBits = (maxPrefix block.networkAddress) - block.prefix;
    in
    if hostBits > 62 then
      errors.fail "cidr.${function}" "block too large for a Nix integer (2^${builtins.toString hostBits} addresses)"
    else
      bits.pow2 hostBits;

  /*
    Count every address in a CIDR block.

    `cidr`: cidr value.

    Returns 2^(host bits); throws when that reaches 2^63 (IPv6 prefixes of
    65 or less), which a Nix int cannot hold.
  */
  size = cidr: sizeFor "size" (cidrArgument "size" cidr);

  # The usable host count of `block`; see `hostCount`.
  hostCountFor =
    function: block:
    let
      addressCount = sizeFor function block;
      prefixLength = block.prefix;
    in
    if types.isIpv4 block.networkAddress then
      (if prefixLength >= 31 then addressCount else addressCount - 2)
    else
      (if prefixLength >= 127 then addressCount else addressCount - 1);

  /*
    Count the usable host addresses of a CIDR block.

    `cidr`: cidr value.

    Returns `size` minus the network and broadcast addresses for IPv4
    blocks wider than /31, `size` minus the Subnet-Router anycast address
    for IPv6 blocks wider than /127, otherwise `size`; throws where
    `size` throws.
  */
  hostCount = cidr: hostCountFor "hostCount" (cidrArgument "hostCount" cidr);

  firstHostOf =
    block:
    let
      base = block.networkAddress;
    in
    if block.prefix >= maxPrefix base - 1 then base else ip.next base;

  /*
    Find the first usable host address of a CIDR block.

    `cidr`: cidr value.

    Returns the network address for IPv4 /31-/32 and IPv6 /127-/128, where
    every address is usable (point-to-point links per RFC 3021 and
    RFC 6164), otherwise the network address plus one.
  */
  firstHost = cidr: firstHostOf (cidrArgument "firstHost" cidr);

  /*
    Find the last usable host address of a CIDR block.

    `cidr`: cidr value.

    Returns the address before broadcast for IPv4 blocks wider than /31,
    otherwise the block's top address.
  */
  lastHost =
    cidr:
    let
      block = cidrArgument "lastHost" cidr;
      top = topAddressOf block;
    in
    if types.isIpv4 block.networkAddress && block.prefix < 31 then ip.prev top else top;

  # ===== Enumeration =====

  /*
    Index into a CIDR block's addresses.

    `n`: offset from the network address; negative values count back from
    the top address (-1 is the top).
    `cidr`: cidr value.

    Returns an address of the block's family; throws when `n` is not an
    integer or falls outside the block. A block of 2^63 addresses or more
    holds every integer `n`.
  */
  addressAt =
    n: cidr:
    let
      offset = intArgument "addressAt" n;
      block = cidrArgument "addressAt" cidr;
      hostBits = maxPrefix block.networkAddress - block.prefix;
      # Read only for blocks below 2^63 addresses, which a Nix int holds.
      addressCount = bits.pow2 hostBits;
    in
    if hostBits <= 62 && (offset >= addressCount || offset < 0 - addressCount) then
      errors.fail "cidr.addressAt" "index out of range [-${builtins.toString addressCount}, ${builtins.toString addressCount}): ${builtins.toString offset}"
    else if offset < 0 then
      # Counting back from the top address avoids the size, and
      # `offset + 1` cannot overflow, even for -2^63.
      ip.add (offset + 1) (topAddressOf block)
    else
      ip.add offset block.networkAddress;

  # The `count` consecutive addresses from `first` up.
  listFrom = first: count: builtins.genList (i: ip.add i first) count;

  # The usable hosts of `block`, counted on behalf of `function`.
  listHosts = function: block: listFrom (firstHostOf block) (hostCountFor function block);

  # Every address of `block`, counted on behalf of `function`.
  listAddresses = function: block: listFrom block.networkAddress (sizeFor function block);

  # List a CIDR with `list` on behalf of the public function `function`,
  # throwing above 2^16 addresses and naming its `<function>Unbounded`
  # sibling where that can list the block.
  listWithGuard =
    function: list: cidr:
    let
      block = cidrArgument function cidr;
      hostBits = maxPrefix block.networkAddress - block.prefix;
      # The unbounded sibling throws where a Nix int cannot hold the size.
      fitsInt = hostBits <= 62;
      addressCount =
        if fitsInt then builtins.toString (bits.pow2 hostBits) else "2^${builtins.toString hostBits}";
    in
    if hostBits > 16 then
      errors.fail "cidr.${function}" "block too large (${addressCount} addresses > 2^16); use addressAt${
        if fitsInt then " or ${function}Unbounded" else ""
      }"
    else
      list function block;

  /*
    List every usable host address with no size guard; the caller accepts
    the memory cost.

    `cidr`: cidr value.

    Returns `hostCount` addresses starting at `firstHost`; throws where
    `size` throws.
  */
  hostsUnbounded = cidr: listHosts "hostsUnbounded" (cidrArgument "hostsUnbounded" cidr);

  /*
    List every usable host address, guarding against accidental huge lists.

    `cidr`: cidr value.

    Returns the same list as `hostsUnbounded`; throws when the block holds
    more than 2^16 addresses.
  */
  hosts = listWithGuard "hosts" listHosts;

  /*
    List every address in a CIDR block with no size guard; the caller
    accepts the memory cost.

    `cidr`: cidr value.

    Returns `size` addresses from `networkAddress` to `topAddress` in
    ascending order; throws where `size` throws.
  */
  addressesUnbounded =
    cidr: listAddresses "addressesUnbounded" (cidrArgument "addressesUnbounded" cidr);

  /*
    List every address in a CIDR block, guarding against accidental huge
    lists.

    `cidr`: cidr value.

    Returns the same list as `addressesUnbounded`; throws when the block
    holds more than 2^16 addresses.
  */
  addresses = listWithGuard "addresses" listAddresses;

  # ===== Containment =====

  # Whether same-family `addressValue` lies within `block`.
  holds =
    block: addressValue:
    ip.ge addressValue block.networkAddress && ip.le addressValue (topAddressOf block);

  /*
    Test whether an address falls within a CIDR block. Test a block with
    `isSupernetOf`.

    `cidr`: cidr value.
    `ip`: ipv4 or ipv6 value.

    Returns true when `ip` lies within the block; false for an address of
    the other family. Throws for any other value, including a cidr.
  */
  contains =
    cidr: ip:
    let
      block = cidrArgument "contains" cidr;
      address =
        if is ip then
          errors.fail "cidr.contains" "expected ipv4 or ipv6 value, got cidr value; test a block with isSupernetOf"
        else
          addressArgument "contains" ip;
    in
    block.networkAddress._type == address._type && holds block address;

  # Whether block `a` contains block `b`, false across families.
  supernetOf =
    a: b:
    a.networkAddress._type == b.networkAddress._type
    && b.prefix >= a.prefix
    && holds a b.networkAddress;

  /*
    Test whether `a` lies within `b` (subject first, container second).

    `a`, `b`: cidr values.

    Returns a Boolean; true for equal blocks, false when the families
    differ.
  */
  isSubnetOf = binary "isSubnetOf" (a: b: supernetOf b a);

  /*
    Test whether `a` contains `b`; the converse of `isSubnetOf`.

    `a`, `b`: cidr values.

    Returns a Boolean; true for equal blocks, false when the families
    differ.
  */
  isSupernetOf = binary "isSupernetOf" supernetOf;

  /*
    Test whether two CIDR blocks share any address.

    `a`, `b`: cidr values.

    Returns a Boolean; false when the families differ.
  */
  overlaps = binary "overlaps" (a: b: supernetOf a b || supernetOf b a);

  # ===== Restructuring =====

  # Split `block` into 2^n blocks; `n` fits the family and is at most 16.
  split =
    n: block:
    let
      newPrefix = block.prefix + n;
      base = block.networkAddress;
      bitsToShift = maxPrefix base - newPrefix;
      blockAt =
        if types.isIpv4 base then
          let
            blockSize = bits.pow2 bitsToShift;
          in
          i: mk (ip.add (i * blockSize) base) newPrefix
        else
          i: mk (address.ipv6.addShifted "cidr.subnets" bitsToShift i base) newPrefix;
    in
    builtins.genList blockAt (bits.pow2 n);

  /*
    Split a CIDR block into equal-sized subnets.

    `n`: additional prefix bits, an integer in [0, 16].
    `cidr`: cidr value.

    Returns 2^n cidr values in address order; throws when `n` is not an
    integer, is negative, exceeds 16, or pushes the prefix past the family
    maximum.
  */
  subnets =
    n: cidr:
    let
      count = bitCountArgument "subnets" n;
      block = cidrArgument "subnets" cidr;
      newPrefix = block.prefix + count;
      maxPrefixLength = maxPrefix block.networkAddress;
    in
    if newPrefix > maxPrefixLength then
      errors.fail "cidr.subnets" "resulting prefix /${builtins.toString newPrefix} exceeds max /${builtins.toString maxPrefixLength}"
    else if count > 16 then
      errors.fail "cidr.subnets" "n too large (>16); would produce > 2^16 subnets"
    else
      split count block;

  # The block `n` bits shorter that contains `block`; `n` is at most its
  # prefix.
  widen = n: block: mk (zeroHostBits block.networkAddress (block.prefix - n)) (block.prefix - n);

  /*
    Widen a CIDR block by shortening its prefix.

    `n`: number of prefix bits to remove, from 0 to the current prefix.
    `cidr`: cidr value.

    Returns the enclosing cidr value; throws when `n` is not an integer,
    is negative, or exceeds the current prefix.
  */
  supernet =
    n: cidr:
    let
      count = bitCountArgument "supernet" n;
      block = cidrArgument "supernet" cidr;
    in
    if count > block.prefix then
      errors.fail "cidr.supernet" "n exceeds current prefix /${builtins.toString block.prefix}: ${builtins.toString count}"
    else
      widen count block;

  # ===== Comparison =====

  /*
    Test two CIDR blocks for equality.

    `a`, `b`: cidr values.

    Returns a Boolean; false when the families differ.
  */
  eq =
    a: b:
    types.bothHaveTag "cidr" a b && a.prefix == b.prefix && ip.eq a.networkAddress b.networkAddress;

  # Order checked blocks by family, network address, then prefix.
  order =
    a: b:
    comparison.lexicographic [
      (ip.compare a.networkAddress b.networkAddress)
      (comparison.order a.prefix b.prefix)
    ];

  ordering = comparison.suite (function: binary function order);

  # ===== Set algebra =====

  mergeParent = widen 1;

  # Whether a and b are distinct halves of the same parent block.
  areSiblings =
    a: b:
    a.prefix == b.prefix
    && a.prefix > 0
    && a.networkAddress._type == b.networkAddress._type
    && !(eq a b)
    && supernetOf (mergeParent a) b;

  # Sorts by (family, network address, prefix).
  sortCidrs = cidrs: builtins.sort (a: b: order a b < 0) cidrs;

  # Push `block` onto a linked stack `{ top; rest; count; }`, forcing `count`
  # so long stacks do not accumulate nested `+ 1` thunks.
  pushBlock =
    stack: block:
    let
      count = if stack == null then 1 else stack.count + 1;
    in
    builtins.seq count {
      top = block;
      rest = stack;
      inherit count;
    };

  # Carry `item` into a linked binary counter of perfect binary trees. Bin 0
  # holds one block, and bin `level` holds a nested list of 2^level blocks in
  # ascending order. Forcing `next` keeps every bin node evaluated.
  addBin =
    bins: item:
    if bins == null then
      {
        value = item;
        rest = null;
      }
    else if bins.value == null then
      {
        value = item;
        inherit (bins) rest;
      }
    else
      let
        next = addBin bins.rest [
          item
          bins.value
        ];
      in
      builtins.seq next {
        value = null;
        rest = next;
      };

  # Flatten a perfect binary tree of depth `level` (0 = single block,
  # 1 = two-element list, k = list of two depth-(k-1) trees) into a flat list.
  flattenTree =
    level: tree:
    if level == 0 then
      [ tree ]
    else if level == 1 then
      tree
    else
      flattenTree (level - 1) (builtins.concatLists tree);

  # Collect the flattened lists from all occupied bins in ascending order
  # (bin 0 holds the blocks pushed earliest onto the stack).
  collectBins =
    level: bins:
    if bins == null then
      [ ]
    else if bins.value == null then
      collectBins (level + 1) bins.rest
    else
      [ (flattenTree level bins.value) ] ++ collectBins (level + 1) bins.rest;

  # Convert a linked stack `{ top; rest; count; }` (highest block on top) into
  # an ascending list in O(n) time and O(log n) call depth.
  stackToList =
    stack:
    if stack == null then
      [ ]
    else
      let
        unwound =
          builtins.foldl'
            (
              state: _:
              let
                inherit (state) node;
                inherit (node) top;
                nextNode = node.rest;
                bins = addBin state.bins top;
              in
              builtins.seq top (
                builtins.seq nextNode (
                  builtins.seq bins {
                    node = nextNode;
                    inherit bins;
                  }
                )
              )
            )
            {
              node = stack;
              bins = null;
            }
            (builtins.genList (_: null) stack.count);
      in
      builtins.concatLists (collectBins 0 unwound.bins);

  # Coalesces same-family CIDRs into a minimal set: sort, then keep a linked
  # stack whose top absorbs duplicates and covered blocks and merges siblings.
  coalesceOne =
    cidrs:
    let
      sorted = sortCidrs cidrs;
      step =
        stack: current:
        if stack == null then
          pushBlock null current
        else if eq stack.top current || supernetOf stack.top current then
          stack
        else if areSiblings stack.top current then
          step stack.rest (mergeParent stack.top)
        else
          pushBlock stack current;
    in
    stackToList (builtins.foldl' step null sorted);

  /*
    Coalesce CIDR blocks into the minimal equivalent set, like Python's
    `ipaddress.collapse_addresses`.

    `cidrs`: list of cidr values of either family.

    Returns sorted cidr values with duplicates and covered blocks
    dropped and sibling pairs merged; IPv4 blocks come first. Throws for
    a non-list or an element that is not a cidr value.
  */
  summarize =
    cidrs:
    let
      blocks = map (cidrArgument "summarize") (errors.expectType "cidr.summarize" "list" cidrs);
      ipv4Cidrs = builtins.filter (block: types.isIpv4 block.networkAddress) blocks;
      ipv6Cidrs = builtins.filter (block: types.isIpv6 block.networkAddress) blocks;
    in
    (coalesceOne ipv4Cidrs) ++ (coalesceOne ipv6Cidrs);

  /*
    Remove one CIDR block from another. The removed block comes first,
    so `concatMap (exclude reserved) pools` works.

    `child`: cidr value to remove, contained in `parent`.
    `parent`: cidr value to subtract from.

    Returns the minimal list of cidr values covering
    `parent \ child`, or `[ ]` when they are equal; throws when the
    families differ or `child` is not contained in `parent`.
  */
  exclude = binary "exclude" (
    child: parent:
    if parent.networkAddress._type != child.networkAddress._type then
      errors.fail "cidr.exclude" "family mismatch"
    else if !(supernetOf parent child) then
      errors.fail "cidr.exclude" "child not contained in parent"
    else
      let
        # Halve repeatedly, keeping the half that does not contain child.
        remove =
          current:
          if eq current child then
            [ ]
          else
            let
              halves = split 1 current;
              left = builtins.elemAt halves 0;
              right = builtins.elemAt halves 1;
            in
            if supernetOf left child then (remove left) ++ [ right ] else [ left ] ++ (remove right);
      in
      remove parent
  );

  /*
    Find the largest CIDR block contained in both arguments.

    `a`, `b`: cidr values.

    Returns the smaller block when one contains the other,
    otherwise null (including for different families).
  */
  intersect = binary "intersect" (
    a: b:
    if supernetOf a b then
      b
    else if supernetOf b a then
      a
    else
      null
  );
in
{
  inherit
    addressAt
    addresses
    addressesUnbounded
    broadcast
    contains
    eq
    exclude
    firstHost
    fromAddress
    hostCount
    hostmask
    hosts
    hostsUnbounded
    intersect
    is
    isIpv4
    isIpv6
    isSubnetOf
    isSupernetOf
    lastHost
    make
    netmask
    networkAddress
    overlaps
    prefix
    size
    subnets
    summarize
    supernet
    topAddress
    toString
    version
    ;
  inherit (parsers)
    isValid
    parse
    tryParse
    ;
  inherit (ordering)
    compare
    ge
    gt
    le
    lt
    max
    min
    ;
}
