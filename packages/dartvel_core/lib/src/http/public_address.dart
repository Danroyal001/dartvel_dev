/// Whether an address or a host name is somewhere on the public internet.
///
/// Every feature where the server fetches an address somebody else chose --
/// a webhook endpoint a customer typed, a link a visitor hovered -- has to
/// refuse the ones that land inside the server's own network: loopback, the
/// private ranges, link-local (where cloud metadata services answer),
/// multicast and the reserved blocks. One copy of that judgement, so a range
/// fixed for one feature is fixed for all of them.
library dartvel_core.http.public_address;

/// [text] as the bytes of an IPv4 (4) or IPv6 (16) address, or null when it
/// is not an IP address literal.
List<int>? dvParseIpAddress(String text) {
  try {
    return Uri.parseIPv4Address(text);
  } on FormatException {
    // Not IPv4.
  }
  try {
    return Uri.parseIPv6Address(text);
  } on FormatException {
    return null;
  }
}

/// Why [address] is not a public unicast address, or null when it is.
String? dvNonPublicAddress(List<int> address) {
  if (address.length == 4) return _nonPublic4(address);
  if (address.length != 16) return 'an address that could not be read';
  final List<int> b = address;
  bool zero(int from, int to) {
    for (int i = from; i < to; i++) {
      if (b[i] != 0) return false;
    }
    return true;
  }

  // IPv4 inside IPv6 is judged as the IPv4 address it is: mapped
  // (::ffff:a.b.c.d), compatible (::a.b.c.d) and NAT64 (64:ff9b::/96).
  if (zero(0, 10) && b[10] == 0xff && b[11] == 0xff) {
    return _nonPublic4(b.sublist(12));
  }
  if (b[0] == 0x00 && b[1] == 0x64 && b[2] == 0xff && b[3] == 0x9b &&
      zero(4, 12)) {
    return _nonPublic4(b.sublist(12));
  }
  if (zero(0, 15) && (b[15] == 0 || b[15] == 1)) {
    return b[15] == 1 ? 'the IPv6 loopback address' : 'the unspecified address';
  }
  if (zero(0, 12)) return _nonPublic4(b.sublist(12));
  if ((b[0] & 0xfe) == 0xfc) return 'an IPv6 unique local address';
  if (b[0] == 0xfe && (b[1] & 0xc0) == 0x80) return 'an IPv6 link-local address';
  if (b[0] == 0xfe && (b[1] & 0xc0) == 0xc0) return 'an IPv6 site-local address';
  if (b[0] == 0xff) return 'an IPv6 multicast address';
  return null;
}

String? _nonPublic4(List<int> a) {
  final int x = a[0], y = a[1], z = a[2];
  if (x == 0) return 'the unspecified or "this network" range';
  if (x == 10) return 'a private address (10.0.0.0/8)';
  if (x == 127) return 'a loopback address';
  if (x == 100 && y >= 64 && y <= 127) return 'a carrier-grade NAT address';
  if (x == 169 && y == 254) {
    return 'a link-local address, where cloud metadata services live';
  }
  if (x == 172 && y >= 16 && y <= 31) return 'a private address (172.16.0.0/12)';
  if (x == 192 && y == 168) return 'a private address (192.168.0.0/16)';
  if (x == 192 && y == 0 && (z == 0 || z == 2)) return 'a reserved address';
  if (x == 198 && (y == 18 || y == 19)) return 'a benchmarking address';
  if (x == 198 && y == 51 && z == 100) return 'a documentation address';
  if (x == 203 && y == 0 && z == 113) return 'a documentation address';
  if (x >= 224) return 'a multicast or reserved address';
  return null;
}

/// Why the host name [host] names a local or metadata service, or null when
/// it does not on its face. A name that passes still has to resolve to public
/// addresses only.
String? dvLocalHostName(String host) {
  final String name = host.toLowerCase();
  if (name == 'localhost' ||
      name.endsWith('.localhost') ||
      name == 'metadata' ||
      name.endsWith('.internal')) {
    return '"$host" names a local or metadata service';
  }
  return null;
}
