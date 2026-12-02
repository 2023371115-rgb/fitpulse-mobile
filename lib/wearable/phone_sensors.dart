import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import 'wearable_service.dart';

/// Acceso a los sensores reales del teléfono por el canal `fitpulse/sensors`
/// (android/.../SensorBridge.kt): podómetro, acelerómetro y batería.
///
/// En web, escritorio o en las pruebas no hay código nativo: cada método
/// devuelve un valor vacío y la app usa el wearable simulado.
class PhoneSensors {
  PhoneSensors._();

  static const _channel = MethodChannel('fitpulse/sensors');
  static const _steps = EventChannel('fitpulse/steps');

  /// Pasos contados por el podómetro que todavía no se envían a la API, en
  /// tiempo real (un evento por cada paso). Vacío fuera de Android.
  static Stream<int> pendingSteps() {
    if (!supported) return const Stream.empty();
    return _steps
        .receiveBroadcastStream()
        .map((v) => (v as num).toInt())
        .handleError((Object _) {}, test: (e) => e is MissingPluginException || e is PlatformException);
  }

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Sensores que tiene el teléfono: `steps`, `heartRate`, `accelerometer`.
  static Future<Map<String, bool>> available() async {
    if (!supported) return const {};
    try {
      return await _channel.invokeMapMethod<String, bool>('available') ?? const {};
    } on MissingPluginException {
      return const {};
    } on PlatformException {
      return const {};
    }
  }

  /// Pide los permisos de Android: `activity` (podómetro) y `notifications`.
  static Future<bool> requestPermissions(List<String> keys) async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('requestPermissions', keys) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Lectura actual. Solo trae lo que se midió de verdad:
  /// `steps` (pasos nuevos), `heartRate`, `movement` (0..1) y `battery`.
  static Future<Map<String, Object?>?> snapshot() async {
    if (!supported) return null;
    try {
      return await _channel.invokeMapMethod<String, Object?>('snapshot');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}

/// Wearable que usa los sensores reales del teléfono.
///
/// - "Sensores de este teléfono" aparece primero en la búsqueda de dispositivos
///   cuando el teléfono tiene podómetro o acelerómetro. Sus lecturas son reales:
///   pasos nuevos del podómetro, movimiento del acelerómetro y batería.
/// - Los relojes y pulseras Bluetooth de la lista siguen siendo simulados
///   ([fallback]); el reloj Wear OS real manda sus lecturas directo a la API
///   desde su propia app (fitpulse-wearos).
/// - El teléfono no tiene sensor de pulso: el ritmo cardíaco en vivo durante
///   una actividad sale del [fallback].
class PhoneSensorWearableService implements WearableService {
  PhoneSensorWearableService({WearableService? fallback}) : fallback = fallback ?? SimulatedWearableService();

  final WearableService fallback;

  static const thisPhone = FoundDevice('Sensores de este teléfono', 'Podómetro y acelerómetro', DeviceKind.phone, 4);

  Future<bool> _hasSensors() async {
    final a = await PhoneSensors.available();
    return a['steps'] == true || a['accelerometer'] == true;
  }

  @override
  Stream<FoundDevice> scan({Duration timeout = const Duration(seconds: 4)}) async* {
    if (await _hasSensors()) yield thisPhone;
    yield* fallback.scan(timeout: timeout);
  }

  @override
  Future<void> connect(FoundDevice device) async {
    if (device.kind != DeviceKind.phone) return fallback.connect(device);
    await PhoneSensors.requestPermissions(const ['activity', 'notifications']);
  }

  @override
  Future<WearableReading> read(Device device) async {
    if (device.kind != DeviceKind.phone) return fallback.read(device);
    final s = await PhoneSensors.snapshot();
    if (s == null) return fallback.read(device);
    return WearableReading(
      steps: (s['steps'] as num?)?.toInt() ?? 0,
      heartRate: (s['heartRate'] as num?)?.toInt(),
      battery: (s['battery'] as num?)?.toInt() ?? device.battery ?? 100,
      movement: (s['movement'] as num?)?.toDouble(),
    );
  }

  @override
  Stream<int> heartRate(Device device, {int base = 72}) => fallback.heartRate(device, base: base);
}
