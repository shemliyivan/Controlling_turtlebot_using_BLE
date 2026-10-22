import 'dart:async';
import 'package:flutter/foundation.dart';
import '../domain/interfaces/i_ble_transport.dart';
import '../domain/models/twist_command.dart';

class TeleopController extends ChangeNotifier {
  final IBleTransport _bleTransport;

  // Максимальні фізичні швидкості TurtleBot3 Burger
  static const double maxLinearVel = 0.22;  // м/с
  static const double maxAngularVel = 2.84; // рад/с

  TwistCommand _currentCommand = TwistCommand.zero;
  String _statusMessage = "Не підключено";
  bool _isBusy = false;
  DateTime _lastSentTime = DateTime.fromMillisecondsSinceEpoch(0);

  // Впровадження залежності через конструктор (Constructor Dependency Injection)
  TeleopController(this._bleTransport);

  TwistCommand get currentCommand => _currentCommand;
  String get statusMessage => _statusMessage;
  bool get isBusy => _isBusy;
  bool get isConnected => _bleTransport.isConnected;
  Stream<List<BleDeviceDto>> get scanResults => _bleTransport.scanResults;

  Future<void> scanDevices() async {
    _statusMessage = "Пошук BLE-пристроїв...";
    notifyListeners();
    await _bleTransport.startScan();
  }

  Future<void> connectToRobot(BleDeviceDto device) async {
    _isBusy = true;
    _statusMessage = "Підключення до ${device.name}...";
    notifyListeners();

    try {
      await _bleTransport.connect(device.id);
      _statusMessage = "Підключено: ${device.name}";
    } catch (e) {
      _statusMessage = "Помилка: $e";
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<void> disconnectFromRobot() async {
    await _bleTransport.sendTwist(TwistCommand.zero);
    await _bleTransport.disconnect();
    _statusMessage = "Відключено";
    notifyListeners();
  }

  /// Обробляє координати стіка: x (вліво/вправо), y (вверх — від'ємний у UI, вниз — додатний)
  void onJoystickChanged(double stickX, double stickY) {
    // У ROS 2 вісь X направлена вперед, а кутова швидкість Z додатна при повороті вліво
    final double linear = (-stickY) * maxLinearVel;
    final double angular = (-stickX) * maxAngularVel;

    _currentCommand = TwistCommand(linearX: linear, angularZ: angular);
    notifyListeners();

    if (!_bleTransport.isConnected) return;

    final now = DateTime.now();
    final isRateAllowed = now.difference(_lastSentTime).inMilliseconds >= 50; // 20 Гц

    // Відправляємо пакет або за таймером 20 Гц, або миттєво, якщо палець відпустили (Stop)
    if (_currentCommand.isStop || isRateAllowed) {
      _lastSentTime = now;
      _bleTransport.sendTwist(_currentCommand);
    }
  }
}