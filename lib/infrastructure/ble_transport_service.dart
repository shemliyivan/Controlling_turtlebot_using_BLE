import 'dart:async';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import '../domain/interfaces/i_ble_transport.dart';
import '../domain/models/twist_command.dart';

class BleTransportService implements IBleTransport {
  // UUID на Raspberry Pi 4
  static const String targetServiceUuid = "0000ffe0-0000-1000-8000-00805f9b34fb";
  static const String targetCharUuid    = "0000ffe1-0000-1000-8000-00805f9b34fb";

  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _txCharacteristic;

  @override
  bool get isConnected => _connectedDevice != null && _txCharacteristic != null;

  @override
  Stream<List<BleDeviceDto>> get scanResults {
    return FlutterBluePlus.scanResults.map((results) {
      return results
          .where((r) => r.device.platformName.isNotEmpty)
          .map((r) => BleDeviceDto(
                id: r.device.remoteId.str,
                name: r.device.platformName,
                rssi: r.rssi,
              ))
          .toList();
    });
  }

  @override
  Future<void> startScan() async {
    await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();

    await FlutterBluePlus.startScan(timeout: const Duration(seconds: 5));
  }

  @override
  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
  }

  @override
  Future<void> connect(String deviceId) async {
    await stopScan();
    final device = BluetoothDevice.fromId(deviceId);
    await device.connect(autoConnect: false);
    _connectedDevice = device;

    // Запитуємо таблицю GATT-сервісів у робота / ноутбука
    final services = await device.discoverServices();
    for (final service in services) {
      if (service.uuid.toString().toLowerCase() == targetServiceUuid) {
        for (final characteristic in service.characteristics) {
          if (characteristic.uuid.toString().toLowerCase() == targetCharUuid) {
            _txCharacteristic = characteristic;
            return;
          }
        }
      }
    }
    // Якщо робот підключився, але потрібної характеристики немає — розриваємо з'єднання
    await disconnect();
    throw Exception('Не знайдено GATT характеристику $targetCharUuid');
  }

  @override
  Future<void> disconnect() async {
    await _connectedDevice?.disconnect();
    _connectedDevice = null;
    _txCharacteristic = null;
  }

  @override
  Future<void> sendTwist(TwistCommand command) async {
    final characteristic = _txCharacteristic;
    if (characteristic == null) return;

    await characteristic.write(
      command.toBytes(),
      withoutResponse: true, // Критично для плавного руху в реальному часі
    );
  }
}