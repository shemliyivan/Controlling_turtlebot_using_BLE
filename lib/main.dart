import 'package:flutter/material.dart';
import 'domain/interfaces/i_ble_transport.dart';
import 'infrastructure/ble_transport_service.dart';
import 'presentation/teleop_controller.dart';
import 'presentation/teleop_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Composition Root: конструюємо граф залежностей
  final IBleTransport bleTransport = BleTransportService();
  final TeleopController teleopController = TeleopController(bleTransport);

  runApp(TurtleBotApp(controller: teleopController));
}

class TurtleBotApp extends StatelessWidget {
  final TeleopController controller;

  const TurtleBotApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TurtleBot BLE',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: TeleopScreen(controller: controller),
    );
  }
}