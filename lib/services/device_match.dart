import '../models/device.dart';

/// Pairs the devices of a fresh scan with the remembered ones.
///
/// Android 10+ usually hides MAC addresses and routers hand out new IPs, so an
/// IP alone does not identify a device. Order of trust: MAC, network name,
/// then IP, and the IP only when nothing contradicts it.
class DeviceMatcher {
  /// Names many devices share, or that change at every connection.
  static final _useless = RegExp(
      r'^(android([_-][0-9a-f]+)?|localhost|iphone|ipad|unknown|espressif|'
      r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$');

  static String? _clean(String? s, String ip) {
    if (s == null) return null;
    var t = s.trim().toLowerCase();
    if (t.endsWith('.')) t = t.substring(0, t.length - 1);
    for (final suffix in const ['.local', '.lan', '.home']) {
      if (t.endsWith(suffix)) t = t.substring(0, t.length - suffix.length);
    }
    // "192-168-1-20.isp.net" only repeats the address
    if (t.isEmpty || t.replaceAll(RegExp('[-_]'), '.').contains(ip)) return null;
    return _useless.hasMatch(t) ? null : t;
  }

  static List<String?> _names(Device d) => [
        for (final n in [d.mdnsName, d.netbiosName, d.snmpName, d.hostname, d.upnpName]) _clean(n, d.ip)
      ];

  static bool sameName(Device a, Device b) {
    final x = _names(a), y = _names(b);
    for (var i = 0; i < x.length; i++) {
      if (x[i] != null && x[i] == y[i]) return true;
    }
    return false;
  }

  /// True when the two are certainly not the same device.
  static bool conflict(Device old, Device now) {
    if (old.wasSelf != null && old.wasSelf != now.isSelf) return true;
    if (old.mac != null && now.mac != null) return old.mac != now.mac;
    if (sameName(old, now)) return false;
    final x = _names(old), y = _names(now);
    for (var i = 0; i < 4; i++) {
      if (x[i] != null && y[i] != null) return true; // both known, different
    }
    // One device can announce several UPnP names: require another model too.
    return x[4] != null &&
        y[4] != null &&
        old.upnpModel != null &&
        now.upnpModel != null &&
        old.upnpModel != now.upnpModel;
  }

  static Map<Device, Device> match(Iterable<Device> remembered, Iterable<Device> found) {
    final free = remembered.toList()..sort((a, b) => b.lastSeen.compareTo(a.lastSeen));
    final left = found.toList();
    final out = <Device, Device>{};

    void pass(Device? Function(Device d) pick) {
      for (final d in left.toList()) {
        final p = pick(d);
        if (p == null) continue;
        out[d] = p;
        free.remove(p);
        left.remove(d);
      }
    }

    Device? first(bool Function(Device p) test) {
      for (final p in free) {
        if (test(p)) return p;
      }
      return null;
    }

    pass((d) => d.mac == null ? null : first((p) => p.mac == d.mac));
    pass((d) => d.isSelf ? first((p) => p.wasSelf == true) : null);
    pass((d) => first((p) => p.ip == d.ip && sameName(p, d) && !conflict(p, d)));
    // Moved to another IP: only when the name points to a single device.
    pass((d) {
      final c = free.where((p) => sameName(p, d) && !conflict(p, d)).toList();
      if (c.length != 1) return null;
      return left.where((o) => sameName(c.single, o)).length == 1 ? c.single : null;
    });
    pass((d) => first((p) => p.ip == d.ip && !conflict(p, d)));
    return out;
  }
}
