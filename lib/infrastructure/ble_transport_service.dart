import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import '../domain/interfaces/i_ble_transport.dart';
import '../domain/models/twist_command.dart';

class BleTransportService implements IBleTransport {
  // UUID сервісу керування та двох характеристик (Write + Notify)
  static const String serviceUuid        = "0000ffe0-0000-1000-8000-00805f9b34fb";
  static const String txCharUuid         = "0000ffe1-0000-1000-8000-00805f9b34fb"; // Телефон -> Робот
  static const String rxCharUuid         = "0000ffe2-0000-1000-8000-00805f9b34fb"; // Робот -> Телефон (Feedback)
  // Стандартний Bluetooth SIG Battery Service (BAS): 0x180F / Battery Level 0x2A19
  static const String batteryServiceUuid = "0000180f-0000-1000-8000-00805f9b34fb";
  static const String batteryCharUuid    = "00002a19-0000-1000-8000-00805f9b34fb";

  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _txCharacteristic;
  BluetoothCharacteristic? _rxCharacteristic;
  BluetoothCharacteristic? _batteryCharacteristic;
  StreamSubscription<List<int>>? _notifySub;
  StreamSubscription<List<int>>? _batteryNotifySub;

  final StreamController<String> _feedbackController = StreamController<String>.broadcast();
  final StreamController<int?> _batteryController = StreamController<int?>.broadcast();

  @override
  bool get isConnected => _connectedDevice != null && _txCharacteristic != null;

  @override
  Stream<String> get feedbackStream => _feedbackController.stream;

  @override
  Stream<int?> get batteryLevelStream => _batteryController.stream;

  @override
  Stream<List<BleDeviceDto>> get scanResults {
    final targetService = Guid(serviceUuid);
    return FlutterBluePlus.scanResults.map((results) {
      for (final r in results) {
        print(
          'BLE RAW -> id=${r.device.remoteId.str} '
          'adv="${r.advertisementData.advName}" '
          'plat="${r.device.platformName}" '
          'rssi=${r.rssi} uuids=${r.advertisementData.serviceUuids}',
        );
      }
      return results
          .where((r) =>
              r.device.platformName.isNotEmpty ||
              r.advertisementData.advName.isNotEmpty ||
              r.advertisementData.serviceUuids.contains(targetService))
          .map((r) {
            final name = r.advertisementData.advName.isNotEmpty
                ? r.advertisementData.advName
                : (r.device.platformName.isNotEmpty
                    ? r.device.platformName
                    : r.device.remoteId.str);
            return BleDeviceDto(
              id: r.device.remoteId.str,
              name: name,
              rssi: r.rssi,
            );
          })
          .toList();
    });
  }

  @override
  Future<void> startScan() async {
    if (Platform.isAndroid || Platform.isIOS) {
      await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.locationWhenInUse,
      ].request();
    }

    if (FlutterBluePlus.isScanningNow) {
      await FlutterBluePlus.stopScan();
    }

    await FlutterBluePlus.startScan(
      withServices: [Guid(serviceUuid)],
      timeout: const Duration(seconds: 15),
      continuousUpdates: true,
    );
  }

  @override
  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
  }

  @override
  Future<void> connect(String deviceId) async {
    await stopScan();
    final device = BluetoothDevice.fromId(deviceId);

    // У flutter_blue_plus v2.0+ обов'язково передається license: License.free
    await device.connect(
      license: License.free,
      autoConnect: false,
      timeout: const Duration(seconds: 10),
    );
    _connectedDevice = device;
    _txCharacteristic = null;
    _rxCharacteristic = null;
    _batteryCharacteristic = null;

    final targetService = Guid(serviceUuid);
    final targetTx = Guid(txCharUuid);
    final targetRx = Guid(rxCharUuid);
    final targetBatteryService = Guid(batteryServiceUuid);
    final targetBatteryChar = Guid(batteryCharUuid);

    final services = await device.discoverServices();
    for (final service in services) {
      if (service.uuid == targetService) {
        for (final char in service.characteristics) {
          if (char.uuid == targetTx) {
            _txCharacteristic = char;
          } else if (char.uuid == targetRx) {
            _rxCharacteristic = char;
          }
        }
      } else if (service.uuid == targetBatteryService) {
        for (final char in service.characteristics) {
          if (char.uuid == targetBatteryChar) {
            _batteryCharacteristic = char;
          }
        }
      }
    }

    if (_txCharacteristic == null) {
      await disconnect();
      throw Exception('Не знайдено GATT характеристику керування ($txCharUuid)');
    }

    // Якщо знайдено характеристику зворотного зв'язку (0xFFE2) — підписуємось на BLE Notify
    if (_rxCharacteristic != null) {
      await _rxCharacteristic!.setNotifyValue(true);
      _notifySub = _rxCharacteristic!.onValueReceived.listen((bytes) {
        final feedback = utf8.decode(bytes, allowMalformed: true).trim();
        if (feedback.isNotEmpty) {
          _feedbackController.add(feedback);
        }
      });
    }

    // Якщо знайдено стандартний Battery Service (0x180F / 0x2A19) — читаємо заряд і підписуємось на Notify
    if (_batteryCharacteristic != null) {
      try {
        if (_batteryCharacteristic!.properties.read) {
          final initial = await _batteryCharacteristic!.read();
          if (initial.isNotEmpty) {
            _batteryController.add(initial.first.clamp(0, 100));
          }
        }
        if (_batteryCharacteristic!.properties.notify) {
          await _batteryCharacteristic!.setNotifyValue(true);
          _batteryNotifySub = _batteryCharacteristic!.onValueReceived.listen((bytes) {
            if (bytes.isNotEmpty) {
              _batteryController.add(bytes.first.clamp(0, 100));
            }
          });
        }
      } catch (_) {
        // Не зриваємо підключення керування, якщо батарея тимчасово недоступна
      }
    }
  }

  @override
  Future<void> disconnect() async {
    await _notifySub?.cancel();
    _notifySub = null;
    await _batteryNotifySub?.cancel();
    _batteryNotifySub = null;
    await _connectedDevice?.disconnect();
    _connectedDevice = null;
    _txCharacteristic = null;
    _rxCharacteristic = null;
    _batteryCharacteristic = null;
    _batteryController.add(null);
  }

  @override
  Future<void> sendTwist(TwistCommand command) async {
    final characteristic = _txCharacteristic;
    if (characteristic == null) return;

    await characteristic.write(
      command.toBytes(),
      withoutResponse: true,
    );
  }
}
