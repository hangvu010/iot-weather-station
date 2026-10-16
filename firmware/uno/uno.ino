#include <Wire.h>
#include <LiquidCrystal_I2C.h>
#include <Adafruit_BMP280.h>
#include <dht.h>
#include <SoftwareSerial.h>
#include <math.h>
#include <string.h>

// Uno giu SoftwareSerial vi chan 0/1 la cong USB de nap va xem log.
// Wemos dung UART cung, khong dung SoftwareSerial.
// Uno D8 (RX) <- Wemos TX.   Uno D9 (TX) -> cau chia -> Wemos RX.
// BMP280 I2C: SDA=A4, SCL=A5 (cung bus LCD). Dia chi 0x76 hoac 0x77.
SoftwareSerial espSerial(8, 9);

const int DHT11_PIN = 4;
const int WATER_PIN = A0;
const int LDR_PIN = A3;
const int BUZZER_PIN = 7;

LiquidCrystal_I2C* lcd = nullptr;
Adafruit_BMP280 bmp;
bool bmpOk = false;
dht DHT;
const unsigned long SAMPLE_MS = 2000;
const unsigned long LINK_TIMEOUT_MS = 6000;

// Moi dong: {ADC trung vi, gia tri vat ly}. Xep ADC tang dan.
// Nuoc: dat cam bien kho, roi 10 mm, 20 mm, 40 mm. Ghi so Wadc tren Serial vao cot adc.
// Anh sang: cot value la do toi, 0 = sang, 100 = toi. Ghi Ladc luc nang va luc che kin.
struct CalPoint {
  int adc;
  float value;
};

const CalPoint WATER_CAL[] = {
  {70, 0.0},
  {1023, 40.0},
};
const CalPoint LIGHT_CAL[] = {
  {0, 0.0},
  {1023, 100.0},
};

const int PAGE_COUNT = 5;
const unsigned long PAGE_MS = 7000;
int page = 0;
unsigned long lastPageMs = 0;

float temperature = 0;
float waterMm = 0;
float pressureHpa = 0;
int humidity = 0;
int darkness = 0;
int mmWater = 0;
uint8_t flags = 0;
uint16_t seq = 0;

int stationRank = 0;
char stationName[12] = "CHO";
unsigned long lastStatusMs = 0;
bool linkFresh = false;
int clockH = 0;
int clockM = 0;
int clockS = 0;
bool clockOk = false;
unsigned long clockSyncMs = 0;

unsigned long lastRead = 0;
char espBuf[64];
uint8_t espLen = 0;

uint8_t xorAll(const char* s) {
  uint8_t x = 0;
  while (*s) {
    x ^= (uint8_t)(*s++);
  }
  return x;
}

void imCoi() {
  pinMode(BUZZER_PIN, INPUT);
}

void beepCoi(int ms) {
  pinMode(BUZZER_PIN, OUTPUT);
  unsigned long end = millis() + ms;
  while ((long)(millis() - end) < 0) {
    digitalWrite(BUZZER_PIN, HIGH);
    delayMicroseconds(250);
    digitalWrite(BUZZER_PIN, LOW);
    delayMicroseconds(250);
  }
  imCoi();
}

int medianAdc(int pin) {
  int v[9];
  for (int i = 0; i < 9; i++) {
    v[i] = analogRead(pin);
    delay(2);
  }
  for (int i = 1; i < 9; i++) {
    int key = v[i];
    int j = i - 1;
    while (j >= 0 && v[j] > key) {
      v[j + 1] = v[j];
      j--;
    }
    v[j + 1] = key;
  }
  return v[4];
}

float interp(int adc, const CalPoint* pts, int n, bool* outOfRange) {
  if (n < 2) {
    *outOfRange = true;
    return 0;
  }
  if (adc < pts[0].adc) {
    *outOfRange = true;
    return pts[0].value;
  }
  if (adc > pts[n - 1].adc) {
    *outOfRange = true;
    return pts[n - 1].value;
  }
  *outOfRange = false;
  for (int i = 1; i < n; i++) {
    if (adc <= pts[i].adc) {
      float span = (float)(pts[i].adc - pts[i - 1].adc);
      float t = span == 0 ? 0 : (adc - pts[i - 1].adc) / span;
      return pts[i - 1].value + t * (pts[i].value - pts[i - 1].value);
    }
  }
  return pts[n - 1].value;
}

void readSensors() {
  flags = 0;

  int chk = DHT.read11(DHT11_PIN);
  if (chk == 0) {
    temperature = DHT.temperature;
    humidity = (int)DHT.humidity;
    if (temperature < 0.0f || temperature > 50.0f || humidity < 0 || humidity > 100) {
      flags |= 0x01;
      flags |= 0x02;
    }
  } else {
    flags |= 0x01;
    flags |= 0x02;
    Serial.print("DHT loi: ");
    Serial.println(chk);
  }

  bool lightRange = false;
  int lightAdc = medianAdc(LDR_PIN);
  float dark = interp(lightAdc, LIGHT_CAL, (int)(sizeof(LIGHT_CAL) / sizeof(LIGHT_CAL[0])), &lightRange);
  if (lightAdc < LIGHT_CAL[0].adc) lightRange = false;
  if (lightRange) flags |= 0x04;
  if (dark < 0) dark = 0;
  if (dark > 100) dark = 100;
  darkness = (int)lround(dark);

  bool waterRange = false;
  int waterAdc = medianAdc(WATER_PIN);
  waterMm = interp(waterAdc, WATER_CAL, (int)(sizeof(WATER_CAL) / sizeof(WATER_CAL[0])), &waterRange);
  if (waterAdc < WATER_CAL[0].adc) {
    waterMm = WATER_CAL[0].value;
    waterRange = false;
  }
  if (waterRange) flags |= 0x08;
  if (waterMm < 0) waterMm = 0;
  mmWater = (int)lround(waterMm);

  if (bmpOk) {
    float p = bmp.readPressure() / 100.0f;
    if (isnan(p) || p < 300.0f || p > 1100.0f) {
      flags |= 0x10;
    } else {
      pressureHpa = p;
    }
  } else {
    flags |= 0x10;
  }

  Serial.print("Wadc=");
  Serial.print(waterAdc);
  Serial.print(" Ladc=");
  Serial.print(lightAdc);
  Serial.print(" P=");
  if (flags & 0x10) Serial.println("ERR");
  else Serial.println(pressureHpa, 2);
}

void pollEsp();

void sendToD1() {
  char tbuf[8];
  char mbuf[8];
  char pbuf[10];
  char body[96];
  char line[112];
  dtostrf(temperature, 1, 1, tbuf);
  dtostrf(waterMm, 1, 1, mbuf);
  dtostrf(pressureHpa, 1, 2, pbuf);
  snprintf(body, sizeof(body), "T:%s|H:%d|L:%d|W:%d|M:%s|P:%s|F:%X|N:%u",
           tbuf, humidity, darkness, mmWater, mbuf, pbuf, flags, seq);
  uint8_t sum = xorAll(body);
  snprintf(line, sizeof(line), "%s|X:%02X", body, sum);
  Serial.print("Gui: ");
  Serial.println(line);
  espSerial.println(line);
  seq++;
  unsigned long wait = millis();
  while ((unsigned long)(millis() - wait) < 250) {
    pollEsp();
  }
}

char shownRow[2][17];

void printRow(int row, const char* text) {
  if (lcd == nullptr || row < 0 || row > 1) return;
  char line[17];
  memset(line, ' ', 16);
  line[16] = 0;
  for (int i = 0; text[i] != 0 && i < 16; i++) line[i] = text[i];
  if (memcmp(shownRow[row], line, 16) == 0) return;
  memcpy(shownRow[row], line, 16);
  lcd->setCursor(0, row);
  lcd->print(line);
}

void formatValue(char* dest, size_t n, const char* value) {
  if (linkFresh && stationRank >= 2) {
    snprintf(dest, n, "%-12.12s MUA", value);
  } else {
    snprintf(dest, n, "%s", value);
  }
}

void put2(char* p, int v) {
  p[0] = '0' + ((v / 10) % 10);
  p[1] = '0' + (v % 10);
}

void writeHm(char* p) {
  if (!clockOk) {
    memcpy(p, "--:--", 5);
    return;
  }
  put2(p, clockH);
  p[2] = ':';
  put2(p + 3, clockM);
}

void setTitle(char* row, size_t n, const char* label) {
  if (n < 17) return;
  memset(row, ' ', 16);
  row[16] = 0;
  for (size_t i = 0; label[i] != 0 && i < 11; i++) row[i] = label[i];
  writeHm(row + 11);
}

void applyClock(int hh, int mm, int ss) {
  clockH = hh;
  clockM = mm;
  clockS = ss;
  clockOk = true;
  clockSyncMs = millis();
}

void renderLcd();

void paintTime() {
  if (lcd == nullptr || espSerial.available()) return;
  char hm[6];
  writeHm(hm);
  hm[5] = 0;
  if (memcmp(shownRow[0] + 11, hm, 5) == 0) return;
  memcpy(shownRow[0] + 11, hm, 5);
  lcd->setCursor(11, 0);
  lcd->print(hm);
}

void tickClock() {
  if (!clockOk) return;
  unsigned long elapsed = (millis() - clockSyncMs) / 1000UL;
  if (elapsed == 0) return;
  long total = (long)clockH * 3600L + clockM * 60L + clockS + (long)elapsed;
  total %= 24L * 3600L;
  if (total < 0) total += 24L * 3600L;
  int nh = (int)(total / 3600L);
  int nm = (int)((total % 3600L) / 60L);
  int ns = (int)(total % 60L);
  clockSyncMs += elapsed * 1000UL;
  clockS = ns;
  if (nh == clockH && nm == clockM) return;
  clockH = nh;
  clockM = nm;
  paintTime();
}

void renderLcd() {
  char row0[17];
  char row1[17];
  char value[13];
  char tbuf[8];
  dtostrf(temperature, 1, 1, tbuf);

  switch (page) {
    case 0:
      setTitle(row0, sizeof(row0), "Nhiet do");
      snprintf(value, sizeof(value), "%s C", tbuf);
      break;
    case 1:
      setTitle(row0, sizeof(row0), "Do am");
      if (flags & 0x02) snprintf(value, sizeof(value), "Loi DHT");
      else snprintf(value, sizeof(value), "%d %%", humidity);
      break;
    case 2:
      setTitle(row0, sizeof(row0), "Anh sang");
      snprintf(value, sizeof(value), "%d %%", darkness);
      break;
    case 3:
      setTitle(row0, sizeof(row0), "Muc nuoc");
      snprintf(value, sizeof(value), "%d mm", mmWater);
      break;
    case 4:
      setTitle(row0, sizeof(row0), "Ap suat");
      if (flags & 0x10) snprintf(value, sizeof(value), "Loi BMP");
      else {
        char pbuf[8];
        dtostrf(pressureHpa, 1, 1, pbuf);
        snprintf(value, sizeof(value), "%s hPa", pbuf);
      }
      break;
  }

  formatValue(row1, sizeof(row1), value);
  printRow(0, row0);
  printRow(1, row1);
}

void rotatePage() {
  if (millis() - lastPageMs < PAGE_MS) return;
  lastPageMs = millis();
  page = (page + 1) % PAGE_COUNT;
  renderLcd();
}

void copyToken(char* dest, size_t n, const char* src) {
  size_t i = 0;
  while (src[i] && src[i] != '|' && i + 1 < n) {
    dest[i] = src[i];
    i++;
  }
  dest[i] = 0;
}

bool twoDigits(const char* p, int* out) {
  if (p[0] < '0' || p[0] > '9' || p[1] < '0' || p[1] > '9') return false;
  *out = (p[0] - '0') * 10 + (p[1] - '0');
  return true;
}

void takeClock(const char* line) {
  const char* cKey = strstr(line, "C:");
  if (cKey == nullptr) return;
  if (cKey != line && cKey[-1] != '|') return;
  const char* p = cKey + 2;
  int hh = 0;
  int mm = 0;
  int ss = 0;
  if (!twoDigits(p, &hh) || !twoDigits(p + 2, &mm)) return;
  if (p[4] >= '0' && p[4] <= '9') {
    if (!twoDigits(p + 4, &ss)) return;
  }
  if (hh >= 24 || mm >= 60 || ss >= 60) return;
  applyClock(hh, mm, ss);
}

void handleStatus(char* line) {
  char* mark = strstr(line, "|X:");
  if (mark == nullptr || mark[3] == 0) return;
  *mark = 0;
  uint8_t expect = (uint8_t)strtol(mark + 3, nullptr, 16);
  if (xorAll(line) != expect) {
    Serial.println("Bo qua ban tin loi checksum");
    return;
  }
  takeClock(line);
  char* sKey = strstr(line, "S:");
  char* rKey = strstr(line, "|R:");
  if (sKey != nullptr && rKey != nullptr && (sKey == line || sKey[-1] == '|')) {
    copyToken(stationName, sizeof(stationName), sKey + 2);
    stationRank = atoi(rKey + 3);
    lastStatusMs = millis();
    linkFresh = true;
    Serial.print("Trang thai tram: ");
    Serial.println(stationName);
  }
}

void pollEsp() {
  while (espSerial.available()) {
    char c = (char)espSerial.read();
    if (c == '\n') {
      espBuf[espLen] = 0;
      if (espLen > 0) handleStatus(espBuf);
      espLen = 0;
    } else if (c != '\r' && espLen + 1 < sizeof(espBuf)) {
      espBuf[espLen++] = c;
    }
  }
}

void updateBuzzer() {
  static bool wasAlarm = false;
  static unsigned long lastAlarm = 0;
  bool alarm;
  if (linkFresh && millis() - lastStatusMs < LINK_TIMEOUT_MS) {
    alarm = stationRank >= 1;
  } else {
    bool preRain = mmWater <= 1 && humidity >= 85 && darkness >= 75 && (flags & 0x02) == 0;
    alarm = mmWater > 1 || preRain;
  }
  if (!alarm) {
    if (wasAlarm) imCoi();
    wasAlarm = false;
    return;
  }
  wasAlarm = true;
  if (millis() - lastAlarm < 4000) return;
  lastAlarm = millis();
  beepCoi(200);
  delay(120);
  beepCoi(200);
  delay(120);
  beepCoi(200);
}

uint8_t findLcd() {
  Wire.begin();
  uint8_t found = 0;
  for (uint8_t addr = 1; addr < 127; addr++) {
    Wire.beginTransmission(addr);
    if (Wire.endTransmission() != 0) continue;
    bool lcdAddr = (addr >= 0x20 && addr <= 0x27) || (addr >= 0x38 && addr <= 0x3F);
    if (found == 0 && lcdAddr) found = addr;
  }
  return found;
}

bool beginBmp() {
  if (bmp.begin(0x76)) return true;
  if (bmp.begin(0x77)) return true;
  return false;
}

void setup() {
  Serial.begin(9600);
  espSerial.begin(9600);
  imCoi();
  pinMode(LDR_PIN, INPUT);

  uint8_t addr = findLcd();
  Serial.print("LCD I2C addr=0x");
  if (addr == 0) Serial.println("?? (khong thay)");
  else Serial.println(addr, HEX);
  if (addr != 0) {
    lcd = new LiquidCrystal_I2C(addr, 16, 2);
    lcd->init();
    lcd->backlight();
    printRow(0, "Khoi dong...");
    printRow(1, "");
  }

  bmpOk = beginBmp();
  Serial.print("BMP280: ");
  Serial.println(bmpOk ? "OK" : "KHONG THAY");
  if (bmpOk) {
    bmp.setSampling(
      Adafruit_BMP280::MODE_NORMAL,
      Adafruit_BMP280::SAMPLING_X2,
      Adafruit_BMP280::SAMPLING_X16,
      Adafruit_BMP280::FILTER_X16,
      Adafruit_BMP280::STANDBY_MS_500);
  }

  delay(1200);

  unsigned long t0 = millis();
  readSensors();
  sendToD1();
  unsigned long spent = millis() - t0;
  Serial.print("Thoi gian 1 mau ms=");
  Serial.println(spent);
  renderLcd();
  lastRead = millis();
  lastPageMs = millis();
}

void loop() {
  rotatePage();
  pollEsp();
  tickClock();
  updateBuzzer();

  if (millis() - lastRead < SAMPLE_MS) return;
  lastRead = millis();

  unsigned long t0 = millis();
  readSensors();
  sendToD1();
  Serial.print("Thoi gian 1 mau ms=");
  Serial.println(millis() - t0);
  renderLcd();
}
