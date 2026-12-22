import 'package:flutter_test/flutter_test.dart';
import 'package:netscan/core/ports.dart';
import 'package:netscan/core/utils.dart';
import 'package:netscan/models/device.dart';
import 'package:netscan/services/device_match.dart';
import 'package:netscan/services/signal_map.dart';

void main() {
  test('subnet helpers', () {
    expect(hostsInSubnet('192.168.1.77', 24).length, 254);
    expect(hostsInSubnet('192.168.1.77', 24).first, '192.168.1.1');
    expect(networkAddress('10.0.5.9', 16), '10.0.0.0');
    expect(broadcastAddress('192.168.1.77', 24), '192.168.1.255');
    expect(isValidIp('256.1.1.1'), isFalse);
  });

  test('mac helpers', () {
    expect(normalizeMac('a-b-c-d-e-f'), '0A:0B:0C:0D:0E:0F');
    expect(normalizeMac('ff:ff:ff:ff:ff:ff'), isNull);
    expect(isRandomMac('DA:A1:19:00:00:01'), isTrue);
  });

  test('port spec', () {
    expect(parsePortSpec('22, 80,8000-8002'), [22, 80, 8000, 8001, 8002]);
    expect(parsePortSpec('99999'), isNull);
  });

  group('recognising devices', () {
    Device dev(String ip, {String? mac, String? name}) => Device(ip)
      ..mac = mac
      ..mdnsName = name;

    test('follows a named device to its new IP', () {
      final tv = dev('192.168.1.10', name: 'tv-living.local');
      final pc = dev('192.168.1.11', name: 'pc-birou.local');
      final tv2 = dev('192.168.1.11', name: 'tv-living.local');
      final pc2 = dev('192.168.1.10', name: 'pc-birou.local');
      final m = DeviceMatcher.match([tv, pc], [tv2, pc2]);
      expect(m[tv2], tv);
      expect(m[pc2], pc);
    });

    test('another device on a known IP is not the known one', () {
      final old = dev('192.168.1.10', name: 'tv-living.local');
      expect(DeviceMatcher.match([old], [dev('192.168.1.10', name: 'camera-x.local')]), isEmpty);
    });

    test('a scan that misses the name still recognises the IP', () {
      final old = dev('192.168.1.10', name: 'tv-living.local');
      final now = dev('192.168.1.10');
      expect(DeviceMatcher.match([old], [now])[now], old);
    });

    test('names that change at every connection are ignored', () {
      final old = dev('192.168.1.10', name: 'Android_1A2B3C4D.local');
      final now = dev('192.168.1.10', name: 'Android_99FF00AA.local');
      expect(DeviceMatcher.match([old], [now])[now], old);
    });

    test('MAC wins over IP', () {
      final a = dev('192.168.1.10', mac: '00:11:22:33:44:55');
      final now = dev('192.168.1.20', mac: '00:11:22:33:44:55');
      final other = dev('192.168.1.10', mac: '00:11:22:33:44:66');
      final m = DeviceMatcher.match([a], [other, now]);
      expect(m[now], a);
      expect(m[other], isNull);
    });

    test('this phone does not lend its record to another device', () {
      final me = Device('192.168.1.10')..isSelf = true;
      final saved = Device.fromJson(me.toJson());
      expect(DeviceMatcher.match([saved], [dev('192.168.1.10')]), isEmpty);
      final now = Device('192.168.1.30')..isSelf = true;
      expect(DeviceMatcher.match([saved], [now])[now], saved);
    });
  });

  test('best spot is the strongest area, not a single spike', () {
    final trail = [
      for (var i = 0; i < 5; i++) MapPoint(i * 0.7, 0, -70),
      for (var i = 0; i < 5; i++) MapPoint(10 + i * 0.7, 0, -50),
    ];
    final b = bestSpot(trail)!;
    expect(b.rssi, -50);
    expect(b.x, greaterThanOrEqualTo(10));
  });

  test('each step gets the signal from its own moment', () {
    final t = DateTime(2026);
    final log = SignalLog()
      ..add(t, -50)
      ..add(t.add(const Duration(seconds: 2)), -70);
    expect(log.at(t.add(const Duration(milliseconds: 300))), -50);
    expect(log.at(t.add(const Duration(milliseconds: 1900))), -70);
  });
}
