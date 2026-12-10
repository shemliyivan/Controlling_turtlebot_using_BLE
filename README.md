# TurtleBot BLE Controller (`turtlebot_ble_controller`)

A cross-platform Flutter application for wireless remote control (teleoperation) of a **TurtleBot3** mobile robot over **Bluetooth Low Energy (BLE)** with real-time feedback from **ROS 2**.

It acts as the **BLE Central (GATT Client)** counterpart to the onboard ROS 2 C++ bridge package [`turtle_ble`](https://github.com/shemliyivan/Ros2_turtlebot_BLE), allowing infrastructure-less direct control from **Android**, **Linux Desktop**, and **iOS** without a Wi-Fi router or intermediate web server.

---

## Features

- **BLE Device Discovery & Connection:** Scans nearby BLE peripherals, displays device name, address, and signal strength (`RSSI` in dBm), and handles Android/iOS runtime permissions automatically.
- **Virtual Joystick Teleoperation:** Smooth proportional dual-axis control scaled to TurtleBot3 Burger physical limits (`v_max = 0.22 m/s`, `ω_max = 2.84 rad/s`).
- **3 Speed Presets:** One-tap cyclic speed scaling — **25% (Precision)**, **50% (Normal, default)**, and **100% (Maximum)** — with color-coded UI indication.
- **Low-Latency Transmission & Safe Stop:** Uses `Write Without Response` at up to **20 Hz** (50 ms rate limiter), with an immediate bypass for stop commands (`V:0.00;W:0.00`) upon releasing the joystick or disconnecting.
- **Real-Time Telemetry Banner:** Displays connection status, live outgoing command frames (`TX`), and incoming robot motion-state feedback (`RX`) received via **BLE Notify**.
- **Live Battery Level Indicator:** Reads and subscribes to the standard Bluetooth SIG **Battery Service (`0x180F` / `0x2A19`)** and renders a color-coded battery icon and percentage (`%`) in the top `AppBar`.
- **Offline Mock Transport:** Includes a UDP-based `MockBleService` for UI and protocol debugging without hardware Bluetooth.

---

## Architecture & Project Structure

The project follows **Clean Architecture** with Dependency Inversion (`presentation` → `domain` ← `infrastructure`):

```text
turtlebot_ble_controller/
├── lib/
│   ├── main.dart                                # App entry point, DI composition, Material 3 dark theme
│   ├── domain/
│   │   ├── interfaces/
│   │   │   └── i_ble_transport.dart             # Abstract IBleTransport contract & BleDeviceDto
│   │   └── models/
│   │       └── twist_command.dart               # Immutable TwistCommand model & UTF-8 protocol encoder
│   ├── infrastructure/
│   │   ├── ble_transport_service.dart           # Production BLE transport (flutter_blue_plus)
│   │   └── mock_ble_service.dart                # UDP-based mock transport (ports 8888 TX / 8889 RX)
│   └── presentation/
│       ├── teleop_controller.dart               # ChangeNotifier state, speed presets, 20 Hz rate limiter
│       └── teleop_screen.dart                   # Reactive UI: telemetry banner, scanner list, joystick
├── android/                                     # Android manifest with BLE & location permissions
├── ios/                                         # iOS platform configuration
├── linux/                                       # Linux Desktop platform configuration
├── test/
│   └── widget_test.dart                         # Flutter widget test scaffold
├── pubspec.yaml                                 # Dart SDK (^3.13.5) & package dependencies
└── README.md
```

---

## BLE GATT Profile & Protocol

The app connects to a peripheral advertising local name **`TurtleBot-BLE`** with GATT service `0xFFE0`:

| Entity | 128-bit UUID | Properties | Direction | Frame Format / Example |
| :--- | :--- | :--- | :--- | :--- |
| **GATT Service (Control)** | `0000ffe0-0000-1000-8000-00805f9b34fb` | Primary | — | — |
| **TX Characteristic** | `0000ffe1-0000-1000-8000-00805f9b34fb` | `write`, `write-without-response` | App → Robot | `V:<linear>;W:<angular>\n` (e.g. `V:0.11;W:-1.42\n`, ≤ 20 bytes) |
| **RX Characteristic** | `0000ffe2-0000-1000-8000-00805f9b34fb` | `notify`, `read` | Robot → App | `ACK:<STATE>;V:<v>;W:<w>` (e.g. `ACK:MANEUVER;V:0.11;W:-1.42`) |
| **Battery Service (SIG BAS)** | `0000180f-0000-1000-8000-00805f9b34fb` | Primary | — | — |
| **Battery Level** | `00002a19-0000-1000-8000-00805f9b34fb` | `read`, `notify` | Robot → App | 1-byte `uint8` (`0–100`, e.g. `0x53` = `83%`) |

Recognized kinematic feedback states (`<STATE>`): `STOPPED`, `FORWARD`, `BACKWARD`, `TURN_LEFT`, `TURN_RIGHT`, `MANEUVER`.

---

## Speed Modes

| Mode Label | Multiplier | Max Linear Velocity | Max Angular Velocity |
| :--- | :---: | :---: | :---: |
| `25% (Точний)` | `0.25` | `0.055 m/s` | `0.71 rad/s` |
| `50% (Нормальний)` *(default)* | `0.50` | `0.110 m/s` | `1.42 rad/s` |
| `100% (Максимум)` | `1.00` | `0.220 m/s` | `2.84 rad/s` |

---

## Prerequisites & Dependencies

- **Flutter SDK** with **Dart SDK `^3.13.5`**
- Key packages (managed in `pubspec.yaml`):
  - `flutter_blue_plus: ^2.3.14` — cross-platform BLE GATT client
  - `flutter_joystick: ^0.2.2` — virtual dual-axis joystick widget
  - `permission_handler: ^13.0.2` — runtime BLE/location permissions on Android & iOS
- **Linux Desktop:** BlueZ (`bluetoothd`) running with an active Bluetooth adapter (`hci0`), plus Flutter Linux desktop toolchain (`clang`, `cmake`, `ninja-build`, `libgtk-3-dev`).
- **Android:** Physical Android device (Android 8.0+ with Bluetooth enabled; emulators do not support hardware BLE). Required permissions (`BLUETOOTH_SCAN`, `BLUETOOTH_CONNECT`, `ACCESS_FINE_LOCATION`) are already configured in `android/app/src/main/AndroidManifest.xml`.

---

## Installation & Running

### 1. Clone and Fetch Dependencies

```bash
git clone https://github.com/shemliyivan/Controlling_turtlebot_using_BLE.git
cd Controlling_turtlebot_using_BLE
flutter pub get
```

### 2. Run on Linux Desktop

```bash
flutter run -d linux
```

### 3. Run / Build for Android

Connect a physical Android device with USB Debugging enabled:

```bash
flutter devices
flutter run
```

To build a release APK for installation on a phone:

```bash
flutter build apk --release
```

*(The compiled APK will be saved to `build/app/outputs/flutter-apk/app-release.apk`.)*

---

## Usage Workflow

1. Power on the TurtleBot3 and launch the three ROS 2 nodes from the [`turtle_ble`](https://github.com/shemliyivan/Ros2_turtlebot_BLE) package (`ble_receiver_node`, `motion_controller_node`, `ble_feedback_node`) along with `turtlebot3_ros` (or `turtlesim_node`).
2. Open **TurtleBot ROS 2 BLE Teleop** on your Android phone or Linux PC.
3. Tap the **Search** icon in the top-right corner and grant Bluetooth permissions if prompted.
4. Locate **`TurtleBot-BLE`** in the scan list and tap **«Підключити»**.
5. Select the desired speed preset (`25%`, `50%`, or `100%`) and use the virtual joystick to drive the robot while monitoring live `TX`/`RX` telemetry and the battery indicator in the top bar.
6. Release the joystick to stop immediately, or tap the red **Disconnect** icon (which sends a `V:0.00;W:0.00` stop command before closing the BLE link).

---

## Testing Without Hardware BLE (`MockBleService`)

To test the UI and controller without a physical Bluetooth adapter or robot, swap the transport implementation in `lib/main.dart`:

```dart
// Replace:
final IBleTransport bleTransport = BleTransportService();
// With:
final IBleTransport bleTransport = MockBleService();
```

`MockBleService` emulates a virtual device (`TurtleBot ROS 2 Bridge (Simulated BLE)`, RSSI `-42 dBm`), transmits command frames over UDP to `127.0.0.1:8888` (`10.0.2.2:8888` on Android emulator), and listens for feedback strings on UDP port `8889`.

---

## Related Repository

- **ROS 2 Onboard Bridge (C++17 / BlueZ D-Bus):** [shemliyivan/Ros2_turtlebot_BLE](https://github.com/shemliyivan/Ros2_turtlebot_BLE)
