import 'package:flutter/services.dart';

abstract class InputController {
  Future<ScreenSize> getScreenSize();
  Future<void> handleControlMessage(Map<String, dynamic> message);
}

class ScreenSize {
  const ScreenSize({required this.width, required this.height});

  final double width;
  final double height;
}

class MacosInputController implements InputController {
  MacosInputController({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('remote_control/input');

  final MethodChannel _channel;

  @override
  Future<ScreenSize> getScreenSize() async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'getScreenSize',
    );
    return ScreenSize(
      width: (result?['width'] as num? ?? 0).toDouble(),
      height: (result?['height'] as num? ?? 0).toDouble(),
    );
  }

  @override
  Future<void> handleControlMessage(Map<String, dynamic> message) async {
    final screen = await getScreenSize();
    final type = message['type'] as String?;

    switch (type) {
      case 'mouseMove':
        await _channel.invokeMethod<void>(
          'mouseMove',
          _pointArgs(message, screen),
        );
        return;
      case 'mouseDown':
        await _channel.invokeMethod<void>('mouseDown', {
          ..._pointArgs(message, screen),
          'button': message['button'] ?? 'left',
        });
        return;
      case 'mouseUp':
        await _channel.invokeMethod<void>('mouseUp', {
          ..._pointArgs(message, screen),
          'button': message['button'] ?? 'left',
        });
        return;
      case 'mouseScroll':
        await _channel.invokeMethod<void>('mouseScroll', {
          'dx': (message['dx'] as num? ?? 0).round(),
          'dy': (message['dy'] as num? ?? 0).round(),
        });
        return;
      case 'keyDown':
        await _channel.invokeMethod<void>('keyDown', {
          'keyCode': message['keyCode'],
          'modifiers': message['modifiers'] ?? <String>[],
        });
        return;
      case 'keyUp':
        await _channel.invokeMethod<void>('keyUp', {
          'keyCode': message['keyCode'],
          'modifiers': message['modifiers'] ?? <String>[],
        });
        return;
    }
  }

  Map<String, int> _pointArgs(Map<String, dynamic> message, ScreenSize screen) {
    final x =
        ((message['x'] as num? ?? 0).toDouble().clamp(0.0, 1.0) * screen.width)
            .round();
    final y =
        ((message['y'] as num? ?? 0).toDouble().clamp(0.0, 1.0) * screen.height)
            .round();
    return {'x': x, 'y': y};
  }
}
