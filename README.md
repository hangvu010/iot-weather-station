# Weather Nowcasting Station

Local weather monitoring station: sensors on **Arduino Uno**, on-device classification on **Wemos D1 Mini (ESP8266)**, live sync via **Firebase Realtime Database**, and an **Android app (Flutter)** for readings, plain-language tips, alerts, and short history.

The system uses **only on-site measurements**. It does not call regional weather APIs.

---

## Features

- Live station status: sunny, overcast, pre-rain, raining, flood, monitoring
- Sensors: temperature, humidity, light (darkness), water level, **barometric pressure (BMP280)**
- Pre-rain primarily from **humidity + falling pressure**; midterm light/humidity path only if BMP280 fails
- 16×2 I2C LCD with rotating pages (including pressure) and clock
- Local buzzer when alert rank ≥ 1
- Flutter app:
  - Status banner from firmware
  - Human-readable labels (e.g. humidity comfort, light, dry/wet, pressure trend)
  - Weather tip card in Vietnamese
  - ~2-hour pressure chart (samples stored on the phone)
  - Alert history with simple verification (“Đúng” when rain follows a pre-rain / pressure-drop warning)
- Android foreground service for alerts when the app is in the background
- Sensor error flags (broken DHT / BMP still allow other channels to display)

---

## System architecture

```
┌─────────────────────────────────────────────────────────┐
│  DHT11 · LDR · water · BMP280 · LCD · buzzer            │
│                    Arduino Uno                          │
│              sample ~2 s · UART 9600                    │
└──────────────────────────┬──────────────────────────────┘
                           │  T|H|L|W|M|P|F|N|X (XOR)
                           ▼
┌─────────────────────────────────────────────────────────┐
│              Wemos D1 Mini (ESP8266)                    │
│   classify · pressure trend · NTP / phone clock · WiFi  │
└──────────────────────────┬──────────────────────────────┘
                           │
                           ▼
              Firebase Realtime Database
                 /current_weather
                    │           │
                    ▼           ▼
              Flutter app   StationWatchService
```

| Layer | Path | Role |
|-------|------|------|
| Uno firmware | [`firmware/uno/uno.ino`](firmware/uno/uno.ino) | Sense, LCD, buzzer, UART TX |
| Wemos firmware | [`firmware/wemos/wemos.ino`](firmware/wemos/wemos.ino) | Classify, Firebase upload, status/clock back to Uno |
| Flutter | [`lib/`](lib/) | UI, tips, chart, alert log |
| Android native | [`android/.../StationWatchService.kt`](android/app/src/main/kotlin/com/example/weather_nowcasting/StationWatchService.kt) | Background poll + full-screen alerts |

Algorithm thresholds (Vietnamese notes): [`thuat-toan-du-bao.txt`](thuat-toan-du-bao.txt).

---

## Hardware

### Bill of materials

| Part | Function |
|------|----------|
| Arduino Uno | Sensor hub, LCD, buzzer |
| Wemos D1 Mini | WiFi, classification, Firebase |
| DHT11 | Temperature (°C), humidity (%) |
| LDR | Darkness 0–100 (UI shows brightness = 100 − value) |
| Water level sensor | Accumulated water (mm) |
| BMP280 | Barometric pressure (hPa) |
| LCD 1602 I2C | Local display |
| Passive buzzer | Local alarm |

### BMP280 wiring (shared I2C bus with LCD)

I2C is a shared bus. LCD and BMP280 both use **A4 (SDA)** and **A5 (SCL)** with different addresses (LCD typically `0x27`/`0x3F`, BMP280 `0x76`/`0x77`).

| BMP280 | Uno |
|--------|-----|
| VCC | 3.3 V (or 5 V if the module has a regulator) |
| GND | GND |
| SDA | A4 (same as LCD) |
| SCL | A5 (same as LCD) |

**Library (Arduino IDE):** [Adafruit BMP280](https://github.com/adafruit/Adafruit_BMP280_Library) (may pull in Adafruit Unified Sensor / BusIO).

### UART Uno ↔ Wemos

- Uno **D8 (RX)** ← Wemos TX  
- Uno **D9 (TX)** → level shift → Wemos RX  
- Baud: **9600**  
- Uno keeps `SoftwareSerial` so USB Serial remains free for logging.

---

## UART protocol (Uno → Wemos)

Example frame:

```text
T:26.5|H:60|L:20|W:0|M:0.0|P:1010.25|F:0|N:42|X:A3
```

| Field | Meaning |
|-------|---------|
| `T` | Temperature °C |
| `H` | Humidity % |
| `L` | Darkness 0–100 |
| `W` | Water mm (int) |
| `M` | Water mm (float) |
| `P` | Pressure hPa |
| `F` | Error bitfield (hex) |
| `N` | Sequence |
| `X` | XOR checksum of the body |

Error bits in `F`:

| Bit | Sensor |
|-----|--------|
| `0x01` | Temperature |
| `0x02` | Humidity |
| `0x04` | Light |
| `0x08` | Water |
| `0x10` | Pressure |

Wemos replies with status (and optional clock), e.g. `S:pre_rain|R:1|C:1430|X:..`.

---

## Classification (Wemos)

Evaluated top-down in `classify()`:

1. Water ≥ 25 mm → **flood** (rank 3)
2. 1 mm < water < 25 → **raining** (rank 2)
3. Water ≤ 1 → **pre_rain** (rank 1) when:
   - **BMP OK:** humidity ≥ 80 and `pressure_delta` ≤ −1.5 hPa  
   - **BMP fault only:** humidity ≥ 85, darkness ≥ 75, and light getting darker (midterm fallback; avoids night/fog false alarms when pressure works)
4. Water ≤ 1, darkness ≥ 60 → **overcast**
5. Water ≤ 1, darkness < 60, humidity < 80 → **sunny**
6. Else → **monitoring**

**Harsh sun** (`sun_alert`): temperature ≥ 35 °C, darkness < 60, water ≤ 1.

Pressure trend: Wemos stores pressure about every 30 s (~20 min buffer). `pressure_delta` is current hPa minus an older sample (prefer ~10+ minutes when available). Negative means falling pressure.

---

## Firebase schema

### `/current_weather`

| Field | Description |
|-------|-------------|
| `temperature`, `humidity`, `light`, `water`, `water_mm` | Readings |
| `pressure`, `pressure_delta`, `pressure_error` | BMP280 channel |
| `*_error` | Per-sensor fault flags |
| `status`, `title`, `message`, `alert_rank` | Classified state for the UI |
| `sun_alert`, `sun_title`, `sun_message` | Harsh-sun latch |
| `sampled_at`, `time_valid`, `seq` | Freshness / ordering |

`status` values: `flood` | `raining` | `pre_rain` | `overcast` | `sunny` | `monitoring`.

### Other paths

- `/phone_clock` — `{ h, m, s }` written by the app for the LCD clock  
- `/history` — offline-buffered samples only (not used by the current app UI). The pressure chart uses **on-device** samples while the app listens to Firebase.

Configure WiFi SSID/password and Firebase legacy token in `firmware/wemos/wemos.ino` before flashing. **Do not commit real secrets** to a public repository.

---

## Mobile app

| Area | Behavior |
|------|----------|
| Status | Shows firmware `title` / `message` |
| Metrics | Temp, humidity, brightness, water, pressure + short labels |
| Tip card | Plain Vietnamese advice from pressure trend |
| Chart | Pressure over ~2 hours (needs the app open for a few minutes to collect points) |
| Alert log | Recent alerts; pre-rain / pressure-drop marked **Đúng** if rain follows |
| Notifications | Local notifications + Android `StationWatchService` |

Main Dart files: [`lib/main.dart`](lib/main.dart), [`lib/reading.dart`](lib/reading.dart), [`lib/alerts.dart`](lib/alerts.dart), [`lib/station_log.dart`](lib/station_log.dart).

---

## Getting started

### Prerequisites

- Arduino IDE (or compatible) with board support for Uno / ESP8266  
- Libraries: LiquidCrystal_I2C, DHT (`dht` / DHTlib as used by the sketch), **Adafruit BMP280**  
- Flutter SDK (see `pubspec.yaml` for SDK constraint)  
- Firebase Realtime Database project and opaque auth token for the ESP sketch  

### Flash firmware

1. Wire sensors and BMP280 as above.  
2. Set WiFi + Firebase credentials in `firmware/wemos/wemos.ino`.  
3. Upload `firmware/uno/uno.ino` to the Uno.  
4. Upload `firmware/wemos/wemos.ino` to the D1 Mini (disconnect Uno UART if the upload port conflicts).  
5. Uno Serial Monitor @ 9600 should show `BMP280: OK` and TX lines containing `P:....`.

### Run the app

```bash
flutter pub get
flutter run
```

### Release APK

```bash
flutter build apk --release
```

Output: `build/app/outputs/flutter-apk/app-release.apk`

### Tests

```bash
flutter test
```

---

## Repository layout

```text
firmware/
  uno/uno.ino          # Sensors + LCD + UART
  wemos/wemos.ino      # Classify + Firebase
lib/                   # Flutter application
android/               # Android embedding + watch service
test/                  # Unit / widget tests
thuat-toan-du-bao.txt  # Threshold notes (VI)
bao-cao-cuoi-ky.md     # Report draft (VI)
huong-dan-demo-cuoi-ky.md
```

---

## Limitations

- Local nowcasting only — not a multi-day regional forecast.  
- Pressure logic uses **relative tendency**, not sea-level QNH correction.  
- DHT11 is coarse; the water probe only sees water at the probe.  
- Indoor / air-conditioned rooms often show slow `pressure_delta`; demos should show live hPa, the tip/chart/history UX, and rain via the water probe when a real pressure drop is hard to force.

---

## License

Private / course project unless otherwise stated by the repository owner.
