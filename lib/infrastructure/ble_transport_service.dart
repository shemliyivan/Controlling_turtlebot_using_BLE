import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import '../domain/interfaces/i_ble_transport.dart';
import '../domain/models/twist_command.dart';

class BleTransportService implements IBleTransport {
  // UUID сервісу та двох характеристик (Write + Notify)
  static const String serviceUuid  = "0000ffe0-0000-1000-8000-00805f9b34fb";
  static const String txCharUuid   = "0000ffe1-0000-1000-8000-00805f9b34fb"; // Телефон -> Робот
  static const String rxCharUuid   = "0000ffe2-0000-1000-8000-00805f9b34fb"; // Робот -> Телефон (Feedback)(типу того)

  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _txCharacteristic;
  BluetoothCharacteristic? _rxCharacteristic;
  StreamSubscription<List<int>>? _notifySub;

  final StreamController<String> _feedbackController = StreamController<String>.broadcast();

  @override
  bool get isConnected => _connectedDevice != null && _txCharacteristic != null;

  @override
  Stream<String> get feedbackStream => _feedbackController.stream;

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

    final targetService = Guid(serviceUuid);
    final targetTx = Guid(txCharUuid);
    final targetRx = Guid(rxCharUuid);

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
  }

  @override
  Future<void> disconnect() async {
    await _notifySub?.cancel();
    _notifySub = null;
    await _connectedDevice?.disconnect();
    _connectedDevice = null;
    _txCharacteristic = null;
    _rxCharacteristic = null;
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
