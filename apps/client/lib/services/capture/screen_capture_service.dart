import 'package:flutter_webrtc/flutter_webrtc.dart';

abstract class ScreenCaptureService {
  Future<MediaStream> capturePrimaryScreen();
}

class WebRtcScreenCaptureService implements ScreenCaptureService {
  @override
  Future<MediaStream> capturePrimaryScreen() async {
    DesktopCapturerSource? source;
    if (WebRTC.platformIsDesktop) {
      final sources = await desktopCapturer.getSources(
        types: [SourceType.Screen],
      );
      if (sources.isNotEmpty) {
        source = sources.first;
      }
    }

    final videoConstraints = source == null
        ? true
        : {
            'deviceId': {'exact': source.id},
            'mandatory': {'frameRate': 30.0},
          };

    return navigator.mediaDevices.getDisplayMedia(<String, dynamic>{
      'video': videoConstraints,
      'audio': false,
    });
  }
}
