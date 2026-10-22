import 'dart:convert';

class TwistCommand {
  final double linearX;  // м/с (вперед / назад)
  final double angularZ; // рад/с (поворот вліво / вправо)

  const TwistCommand({
    required this.linearX,
    required this.angularZ,
  });

  static const TwistCommand zero = TwistCommand(linearX: 0.0, angularZ: 0.0);

  bool get isStop => linearX == 0.0 && angularZ == 0.0;

  /// Формує рядок формату "V:0.25;W:-0.50\n" (до 20 байтів — ідеально для стандартного BLE MTU)
  String toProtocolString() {
    return 'V:${linearX.toStringAsFixed(2)};W:${angularZ.toStringAsFixed(2)}\n';
  }

  /// Конвертує команду в масив байтів для запису в GATT-характеристику
  List<int> toBytes() => utf8.encode(toProtocolString());
}