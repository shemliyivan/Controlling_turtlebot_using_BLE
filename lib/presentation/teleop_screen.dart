import 'package:flutter/material.dart';
import 'package:flutter_joystick/flutter_joystick.dart';
import '../domain/interfaces/i_ble_transport.dart';
import 'teleop_controller.dart';

class TeleopScreen extends StatelessWidget {
  final TeleopController controller;

  const TeleopScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: const Color(0xFF121824),
          appBar: AppBar(
            backgroundColor: const Color(0xFF1E2638),
            foregroundColor: Colors.white,
            title: const Text('TurtleBot ROS 2 BLE Teleop'),
            actions: [
              if (controller.isConnected) ...[
                _buildBatteryIndicator(),
                IconButton(
                  icon: const Icon(Icons.bluetooth_disabled, color: Colors.redAccent),
                  onPressed: controller.disconnectFromRobot,
                ),
              ] else
                IconButton(
                  icon: const Icon(Icons.search, color: Colors.cyanAccent),
                  onPressed: controller.scanDevices,
                ),
            ],
          ),
          body: Column(
            children: [
              _buildTelemetryBanner(),
              if (!controller.isConnected) Expanded(child: _buildDeviceList()),
              if (controller.isConnected) ...[
                const SizedBox(height: 16),
                _buildSpeedControlButton(),
                Expanded(
                  child: Center(
                    child: Joystick(
                      mode: JoystickMode.all,
                      listener: (details) {
                        controller.onJoystickChanged(details.x, details.y);
                      },
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildBatteryIndicator() {
    final int? level = controller.batteryLevel;
    final IconData icon;
    final Color color;

    if (level == null) {
      icon = Icons.battery_unknown;
      color = Colors.white54;
    } else if (level >= 80) {
      icon = Icons.battery_full;
      color = Colors.greenAccent;
    } else if (level >= 50) {
      icon = Icons.battery_5_bar;
      color = Colors.greenAccent;
    } else if (level >= 20) {
      icon = Icons.battery_3_bar;
      color = Colors.amberAccent;
    } else {
      icon = Icons.battery_alert;
      color = Colors.redAccent;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6.0),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 4),
          Text(
            level != null ? '$level%' : '--%',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpeedControlButton() {
    final double mult = controller.speedMultiplier;
    Color buttonColor = Colors.blueAccent;
    if (mult <= 0.25) buttonColor = Colors.teal;
    if (mult >= 1.0) buttonColor = Colors.deepOrangeAccent;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24.0),
      child: SizedBox(
        width: double.infinity,
        height: 48,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: buttonColor,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          icon: const Icon(Icons.speed),
          label: Text(
            'Швидкість: ${controller.speedModeLabel}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          onPressed: controller.cycleSpeed,
        ),
      ),
    );
  }

  Widget _buildTelemetryBanner() {
    final cmd = controller.currentCommand;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      color: const Color(0xFF182030),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Статус: ${controller.statusMessage}',
            style: TextStyle(
              color: controller.isConnected ? Colors.greenAccent : Colors.amberAccent,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'TX (Відправлено): ${cmd.toProtocolString().trim()}',
            style: const TextStyle(
              color: Colors.white70,
              fontFamily: 'monospace',
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'RX (Фідбек ROS 2): ${controller.robotFeedback}',
            style: const TextStyle(
              color: Colors.cyanAccent,
              fontFamily: 'monospace',
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceList() {
    return StreamBuilder<List<BleDeviceDto>>(
      stream: controller.scanResults,
      builder: (context, snapshot) {
        final devices = snapshot.data ?? [];
        if (devices.isEmpty) {
          return const Center(
            child: Text(
              'Натисни іконку пошуку зверху, щоб знайти робота або симулятор',
              style: TextStyle(color: Colors.white54),
              textAlign: TextAlign.center,
            ),
          );
        }
        return ListView.builder(
          itemCount: devices.length,
          itemBuilder: (context, index) {
            final d = devices[index];
            return ListTile(
              leading: const Icon(Icons.bluetooth, color: Colors.cyanAccent),
              title: Text(d.name, style: const TextStyle(color: Colors.white)),
              subtitle: Text('${d.id} (${d.rssi} dBm)', style: const TextStyle(color: Colors.white54)),
              trailing: ElevatedButton(
                onPressed: controller.isBusy ? null : () => controller.connectToRobot(d),
                child: const Text('Підключити'),
              ),
            );
          },
        );
      },
    );
  }
}