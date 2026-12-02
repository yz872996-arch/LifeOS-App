import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 局域网里发现的 LifeOS 服务端。这里不包含任何密钥。
class DiscoveredServer {
  const DiscoveredServer({
    required this.serverId,
    required this.name,
    required this.baseUrl,
    required this.version,
  });

  final String serverId;
  final String name;
  final String baseUrl;
  final String version;

  factory DiscoveredServer.fromPayload(Map<String, dynamic> json, String host) {
    final port = int.tryParse('${json['http_port'] ?? 8000}') ?? 8000;
    final scheme = (json['scheme'] ?? 'http').toString() == 'https'
        ? 'https'
        : 'http';
    return DiscoveredServer(
      serverId: (json['server_id'] ?? '').toString(),
      name: (json['name'] ?? 'LifeOS Home').toString(),
      baseUrl: '$scheme://$host:$port',
      version: (json['version'] ?? '').toString(),
    );
  }
}

class LanDiscoveryService {
  const LanDiscoveryService();

  static const _port = 47821;
  static const _probe = 'LIFEOS_DISCOVER_V1';

  Future<List<DiscoveredServer>> discover({
    Duration timeout = const Duration(seconds: 3),
  }) async {
    RawDatagramSocket? socket;
    StreamSubscription<RawSocketEvent>? subscription;
    final found = <String, DiscoveredServer>{};
    final done = Completer<void>();
    final foundFirst = Completer<void>();

    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;
      subscription = socket.listen(
        (event) {
          if (event != RawSocketEvent.read) return;
          Datagram? datagram;
          while ((datagram = socket?.receive()) != null) {
            try {
              final raw = utf8.decode(datagram!.data);
              final value = jsonDecode(raw);
              if (value is! Map ||
                  value['magic']?.toString() != 'LIFEOS_DISCOVER_V1') {
                continue;
              }
              final server = DiscoveredServer.fromPayload(
                Map<String, dynamic>.from(value),
                datagram.address.address,
              );
              if (server.serverId.isNotEmpty) {
                found[server.serverId] = server;
                if (!foundFirst.isCompleted) foundFirst.complete();
              }
            } catch (_) {
              // 同网段其它程序的 UDP 包直接忽略。
            }
          }
        },
        onDone: () {
          if (!done.isCompleted) done.complete();
        },
      );

      final bytes = utf8.encode(_probe);
      final destinations = <InternetAddress>[
        InternetAddress('255.255.255.255'),
      ];
      try {
        for (final interface in await NetworkInterface.list(
          type: InternetAddressType.IPv4,
          includeLoopback: false,
        )) {
          for (final address in interface.addresses) {
            // 多数家庭路由器使用 /24；同时保留全局广播，覆盖常见网段。
            final parts = address.address.split('.');
            if (parts.length == 4) {
              destinations.add(
                InternetAddress('${parts[0]}.${parts[1]}.${parts[2]}.255'),
              );
            }
          }
        }
      } catch (_) {
        // 受限平台拿不到网卡信息时，仍然尝试全局广播。
      }

      for (var attempt = 0; attempt < 3; attempt++) {
        for (final destination in destinations.toSet()) {
          try {
            socket.send(bytes, destination, _port);
          } catch (_) {
            // 某个网卡不允许广播，不影响其它地址。
          }
        }
        await Future.any([
          Future<void>.delayed(const Duration(milliseconds: 350)),
          foundFirst.future,
        ]);
        if (foundFirst.isCompleted) break;
      }
      if (!foundFirst.isCompleted) {
        final remaining = timeout - const Duration(milliseconds: 1050);
        await Future.any([
          Future<void>.delayed(
            remaining.isNegative ? Duration.zero : remaining,
          ),
          done.future,
          foundFirst.future,
        ]);
      }
      return found.values.toList(growable: false);
    } finally {
      await subscription?.cancel();
      socket?.close();
    }
  }
}
