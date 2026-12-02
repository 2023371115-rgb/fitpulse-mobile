import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Notificaciones en la barra del sistema (Android) por el canal
/// `fitpulse/notify` (android/.../Notifier.kt).
///
/// En web, escritorio o en las pruebas no hace nada.
class SystemNotifier {
  SystemNotifier._();

  static const _channel = MethodChannel('fitpulse/notify');

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Muestra la notificación. Devuelve `false` si no se pudo (sin permiso o sin
  /// código nativo).
  static Future<bool> show({required int id, required String title, required String body}) async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('show', {'id': id, 'title': title, 'body': body}) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (e) {
      debugPrint('Notificación no mostrada: ${e.message}');
      return false;
    }
  }
}
