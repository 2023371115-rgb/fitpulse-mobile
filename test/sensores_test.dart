// Sensores reales del teléfono y notificaciones del sistema.
//
// El código nativo (SensorBridge.kt, Notifier.kt) se reemplaza por un manejador
// falso del canal, así se prueba qué hace la app con cada respuesta de Android.
import 'package:fitpulse_mobile/data/models.dart';
import 'package:fitpulse_mobile/services/system_notifier.dart';
import 'package:fitpulse_mobile/wearable/phone_sensors.dart';
import 'package:fitpulse_mobile/wearable/wearable_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _sensors = MethodChannel('fitpulse/sensors');
const _notify = MethodChannel('fitpulse/notify');

Device _device(DeviceKind kind, {int? battery = 80}) => Device(
      id: 'd1',
      name: 'Prueba',
      model: 'Modelo',
      kind: kind,
      battery: battery,
      connected: true,
      lastSync: DateTime(2026, 11, 28),
    );

void _mock(MethodChannel channel, Future<Object?>? Function(MethodCall call) handler) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, handler);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_sensors, null);
    messenger.setMockMethodCallHandler(_notify, null);
  });

  group('WearableReading', () {
    test('sin sensor de pulso no manda heart_rate a la API', () {
      const r = WearableReading(steps: 120, battery: 64, movement: 0.4);
      final body = r.toApi();
      expect(body.containsKey('heart_rate'), isFalse);
      expect(body['steps'], 120);
      expect(body['battery'], 64);
      expect(body['extra'], {'movement': 0.4});
    });

    test('con pulso lo incluye', () {
      const r = WearableReading(steps: 0, heartRate: 81, battery: 90);
      expect(r.toApi()['heart_rate'], 81);
    });
  });

  group('PhoneSensorWearableService', () {
    test('el teléfono aparece primero en la búsqueda si tiene podómetro', () async {
      _mock(_sensors, (call) async => call.method == 'available' ? {'steps': true, 'heartRate': false, 'accelerometer': true} : null);
      final found = await PhoneSensorWearableService().scan(timeout: const Duration(milliseconds: 40)).toList();
      expect(found.first.kind, DeviceKind.phone);
      expect(found.first.name, PhoneSensorWearableService.thisPhone.name);
      expect(found.length, SimulatedWearableService.nearby.length + 1);
    });

    test('sin sensores solo muestra los dispositivos simulados', () async {
      _mock(_sensors, (call) async => call.method == 'available' ? {'steps': false, 'heartRate': false, 'accelerometer': false} : null);
      final found = await PhoneSensorWearableService().scan(timeout: const Duration(milliseconds: 40)).toList();
      expect(found.any((f) => f.kind == DeviceKind.phone), isFalse);
    });

    test('la lectura del teléfono usa los valores reales de Android', () async {
      _mock(_sensors, (call) async => call.method == 'snapshot' ? {'steps': 37, 'movement': 0.25, 'battery': 58} : null);
      final r = await PhoneSensorWearableService().read(_device(DeviceKind.phone));
      expect(r.steps, 37);
      expect(r.battery, 58);
      expect(r.movement, 0.25);
      expect(r.heartRate, isNull);
    });

    test('si Android no manda batería se conserva la del dispositivo', () async {
      _mock(_sensors, (call) async => call.method == 'snapshot' ? {'steps': 5} : null);
      final r = await PhoneSensorWearableService().read(_device(DeviceKind.phone, battery: 33));
      expect(r.battery, 33);
      expect(r.steps, 5);
    });

    test('sin código nativo usa el simulado', () async {
      final r = await PhoneSensorWearableService().read(_device(DeviceKind.phone));
      expect(r.heartRate, isNotNull);
    });

    test('los relojes Bluetooth de la lista siguen siendo simulados', () async {
      var calls = 0;
      _mock(_sensors, (call) async {
        calls++;
        return null;
      });
      final r = await PhoneSensorWearableService().read(_device(DeviceKind.watch));
      expect(calls, 0);
      expect(r.heartRate, isNotNull);
    });

    test('al conectar el teléfono pide los permisos de podómetro y notificaciones', () async {
      Object? asked;
      _mock(_sensors, (call) async {
        if (call.method == 'requestPermissions') asked = call.arguments;
        return true;
      });
      await PhoneSensorWearableService().connect(PhoneSensorWearableService.thisPhone);
      expect(asked, ['activity', 'notifications']);
    });
  });

  group('pasos en tiempo real', () {
    test('cada evento del podómetro llega a la app', () async {
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockStreamHandler(
        const EventChannel('fitpulse/steps'),
        MockStreamHandler.inline(onListen: (args, sink) {
          for (final n in [0, 3, 7, 12]) {
            sink.success(n);
          }
          sink.endOfStream();
        }),
      );
      expect(await PhoneSensors.pendingSteps().toList(), [0, 3, 7, 12]);
      messenger.setMockStreamHandler(const EventChannel('fitpulse/steps'), null);
    });
  });

  group('SystemNotifier', () {
    test('manda id, título y texto al código nativo', () async {
      Object? args;
      _mock(_notify, (call) async {
        args = call.arguments;
        return true;
      });
      final ok = await SystemNotifier.show(id: 7, title: '¡Meta cumplida!', body: 'Completaste 10,000 pasos.');
      expect(ok, isTrue);
      expect(args, {'id': 7, 'title': '¡Meta cumplida!', 'body': 'Completaste 10,000 pasos.'});
    });

    test('sin código nativo no truena', () async {
      expect(await SystemNotifier.show(id: 1, title: 't', body: 'b'), isFalse);
    });
  });
}
