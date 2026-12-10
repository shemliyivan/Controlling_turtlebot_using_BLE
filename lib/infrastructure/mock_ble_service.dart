import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../domain/interfaces/i_ble_transport.dart';
import '../domain/models/twist_command.dart';

class MockBleService implements IBleTransport {
  bool _connected = false;
  RawDatagramSocket? _txSocket;
  RawDatagramSocket? _rxFeedbackSocket;
  final StreamController<String> _feedbackController = StreamController<String>.broadcast();
  final StreamController<int?> _batteryController = StreamController<int?>.broadcast();

  InternetAddress get _targetAddress =>
      InternetAddress(Platform.isAndroid ? '10.0.2.2' : '127.0.0.1');

  static const int _targetTxPort = 8888;
  static const int _localRxPort = 8889;

  @override
  bool get isConnected => _connected;

  @override
  Stream<String> get feedbackStream => _feedbackController.stream;

  @override
  Stream<int?> get batteryLevelStream => _batteryController.stream;

  @override
  Stream<List<BleDeviceDto>> get scanResults => Stream.value([
        const BleDeviceDto(
          id: "00:11:22:33:44:55",
          name: "TurtleBot ROS 2 Bridge (Simulated BLE)",
          rssi: -42,
        )
      ]);

  @override
  Future<void> startScan() async {}

  @override
  Future<void> stopScan() async {}

  @override
  Future<void> connect(String deviceId) async {
    _txSocket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);

    // Відкриваємо порт 8889 для прийому фідбеку від ble_feedback_node
    _rxFeedbackSocket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, _localRxPort);
    _rxFeedbackSocket!.listen((RawSocketEvent event) {
      if (event == RawSocketEvent.read) {
        final datagram = _rxFeedbackSocket!.receive();
        if (datagram != null) {
          final feedbackStr = utf8.decode(datagram.data).trim();
          _feedbackController.add(feedbackStr);
        }
      }
    });

    _connected = true;
    _feedbackController.add("ACK:READY;V:0.00;W:0.00");
    _batteryController.add(85);
  }

  @override
  Future<void> disconnect() async {
    _txSocket?.close();
    _rxFeedbackSocket?.close();
    _txSocket = null;
    _rxFeedbackSocket = null;
    _connected = false;
    _batteryController.add(null);
  }

  @override
  Future<void> sendTwist(TwistCommand command) async {
    final bytes = command.toBytes();
    _txSocket?.send(bytes, _targetAddress, _targetTxPort);
  }
}