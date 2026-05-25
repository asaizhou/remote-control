import 'dart:math';

import 'package:uuid/uuid.dart';

class IdFactory {
  IdFactory({Random? random}) : _random = random ?? Random.secure();

  final Random _random;
  final Uuid _uuid = const Uuid();

  String peerId() => _uuid.v4();

  String roomCode() {
    return List.generate(6, (_) => _random.nextInt(10).toString()).join();
  }
}
