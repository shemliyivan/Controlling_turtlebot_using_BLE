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
              if (controller.isConnected)
                IconButton(
                  icon: const Icon(Icons.bluetooth_disabled, color: Colors.redAccent),
                  onPressed: controller.disconnectFromRobot,
                )
              else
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
              if (controller.isConnected)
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
          ),
        );
      },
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
            'Пакет BLE: ${cmd.toProtocolString().trim()}',
            style: const TextStyle(
              color: Colors.white70,
              fontFamily: 'monospace',
              fontSize: 16,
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
              'Натисни іконку пошуку зверху, щоб знайти робота або ноутбук',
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