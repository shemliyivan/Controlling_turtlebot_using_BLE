import '../models/twist_command.dart';

class BleDeviceDto {
  final String id;
  final String name;
  final int rssi;

  const BleDeviceDto({required this.id, required this.name, required this.rssi});
}

abstract interface class IBleTransport {
  Stream<List<BleDeviceDto>> get scanResults;
  Stream<String> get feedbackStream;
  Stream<int?> get batteryLevelStream;
  bool get isConnected;

  Future<void> startScan();
  Future<void> stopScan();
  Future<void> connect(String deviceId);
  Future<void> disconnect();
  Future<void> sendTwist(TwistCommand command);
}