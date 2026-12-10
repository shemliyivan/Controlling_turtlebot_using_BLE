import 'dart:async';
import 'package:flutter/foundation.dart';
import '../domain/interfaces/i_ble_transport.dart';
import '../domain/models/twist_command.dart';

class TeleopController extends ChangeNotifier {
  final IBleTransport _bleTransport;
  StreamSubscription<String>? _feedbackSub;
  StreamSubscription<int?>? _batterySub;

  static const double maxLinearVel = 0.22;  // м/с (фізичний максимум TurtleBot3)
  static const double maxAngularVel = 2.84; // рад/с

  // Доступні режими швидкості: 25%, 50%, 100%
  static const List<double> _speedPresets = [0.25, 0.50, 1.00];
  int _currentPresetIndex = 1; // За замовчуванням 50% (0.50)

  TwistCommand _currentCommand = TwistCommand.zero;
  String _statusMessage = "Не підключено";
  String _robotFeedback = "Немає даних";
  int? _batteryLevel;
  bool _isBusy = false;
  DateTime _lastSentTime = DateTime.fromMillisecondsSinceEpoch(0);

  TeleopController(this._bleTransport) {
    _feedbackSub = _bleTransport.feedbackStream.listen((feedbackPacket) {
      _robotFeedback = feedbackPacket;
      notifyListeners();
    });
    _batterySub = _bleTransport.batteryLevelStream.listen((level) {
      _batteryLevel = level;
      notifyListeners();
    });
  }

  TwistCommand get currentCommand => _currentCommand;
  String get statusMessage => _statusMessage;
  String get robotFeedback => _robotFeedback;
  int? get batteryLevel => _batteryLevel;
  bool get isBusy => _isBusy;
  bool get isConnected => _bleTransport.isConnected;
  Stream<List<BleDeviceDto>> get scanResults => _bleTransport.scanResults;

  // Поточний множник (0.25, 0.50 або 1.00)
  double get speedMultiplier => _speedPresets[_currentPresetIndex];

  // Текстова назва режиму для кнопки
  String get speedModeLabel {
    final int percent = (speedMultiplier * 100).round();
    if (percent == 25) return "$percent% (Точний)";
    if (percent == 50) return "$percent% (Нормальний)";
    return "$percent% (Максимум)";
  }

  /// Циклічно перемикає швидкість по колу: 50% -> 100% -> 25% -> 50%
  void cycleSpeed() {
    _currentPresetIndex = (_currentPresetIndex + 1) % _speedPresets.length;
    notifyListeners();
  }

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
    _robotFeedback = "Немає даних";
    _batteryLevel = null;
    notifyListeners();
  }

  void onJoystickChanged(double stickX, double stickY) {
    // Масштабуємо швидкість на вибраний множник (speedMultiplier)
    final double linear = (-stickY) * maxLinearVel * speedMultiplier;
    final double angular = (-stickX) * maxAngularVel * speedMultiplier;

    _currentCommand = TwistCommand(linearX: linear, angularZ: angular);
    notifyListeners();

    if (!_bleTransport.isConnected) return;

    final now = DateTime.now();
    final isRateAllowed = now.difference(_lastSentTime).inMilliseconds >= 50; // 20 Гц

    if (_currentCommand.isStop || isRateAllowed) {
      _lastSentTime = now;
      _bleTransport.sendTwist(_currentCommand);
    }
  }

  @override
  void dispose() {
    _feedbackSub?.cancel();
    _batterySub?.cancel();
    super.dispose();
  }
}