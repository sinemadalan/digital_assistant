import 'package:flutter/services.dart';

abstract final class ExternalLinkService {
  static const MethodChannel _channel = MethodChannel(
    'com.gida.app/external_links',
  );

  static Future<void> open(String value) async {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      throw ArgumentError.value(value, 'value', 'Expected an HTTP link.');
    }
    await _channel.invokeMethod<void>('openUrl', {'url': uri.toString()});
  }
}
