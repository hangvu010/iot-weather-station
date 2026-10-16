#include <ESP8266WiFi.h>
#include <FirebaseESP8266.h>
#include <time.h>
#include <string.h>
#include <stdlib.h>

// Dien vao dung gia tri dang dung trong ban nap cu. Khong commit mat khau len git.
#define WIFI_SSID "HONOR X7d"
#define WIFI_PASSWORD "1234567890"
#define FIREBASE_URL "https://arduino-weather-station-2173f-default-rtdb.asia-southeast1.firebasedatabase.app"
#define FIREBASE_AUTH "uGiEKWil7U2NYi0INYhRWixzKkp8BYF81O557yib"

// UART cung: chan TX/RX in san tren D1 Mini (GPIO1 / GPIO3).
// Khong Serial.print log o day, vi cung day noi voi Uno.

const int QUEUE_LEN = 8;
const unsigned long NTP_RETRY_MS = 30000;

FirebaseData fbdo;
FirebaseAuth auth;
FirebaseConfig config;

struct Verdict {
  const char* status;
  int rank;
  const char* title;
  const char* message;
};

struct Pending {
  float temperature;
  float waterMm;
  float pressure;
  float pressureDelta;
  int humidity;
  int light;
  int water;
  uint8_t flags;
  time_t at;
  bool timeValid;
  char status[16];
  int rank;
  char title[48];
  char message[140];
  bool sun;
  char sunMessage[160];
  uint16_t seq;
  uint16_t missed;
  uint16_t badFrames;
  bool delayed;
  bool historySent;
};

Pending queue[QUEUE_LEN];
int qHead = 0;
int qCount = 0;

struct Snap {
  float temp;
  int hum;
  int light;
  int water;
  uint8_t flags;
};

Snap hist[3];
int histN = 0;
int histI = 0;

// Khoảng 40 mẫu, mỗi mẫu ~2 giây: so độ tối hiện tại với mẫu cũ nhất còn trong cửa sổ.
const int TREND_N = 40;
int trendLight[TREND_N];
unsigned long trendAt[TREND_N];
int trendN = 0;
int trendI = 0;

// Xu hướng áp suất: chỉ ghi ~ mỗi 30 giây → TREND_N mẫu ≈ 20 phút.
float trendPressure[TREND_N];
unsigned long trendPressureAt[TREND_N];
int trendPressureN = 0;
int trendPressureI = 0;
unsigned long lastPressureStoreMs = 0;
float lastPressureDelta = 0;
const unsigned long PRESSURE_STORE_MS = 30000UL;

int lastSeq = -1;
uint16_t missed = 0;
uint16_t badFrames = 0;
unsigned long nextUpload = 0;
unsigned long nextNtp = 0;
unsigned long nextClock = 0;
unsigned long nextClockTx = 0;
bool ntpStarted = false;
int clockH = -1;
int clockM = -1;
int clockS = 0;
unsigned long clockSetMs = 0;
bool clockOk = false;
const unsigned long CLOCK_POLL_MS = 20000;

uint8_t xorAll(const char* s) {
  uint8_t x = 0;
  while (*s) x ^= (uint8_t)(*s++);
  return x;
}

void showLink(bool online) {
  // LED onboard D1 Mini sang muc thap khi bat.
  digitalWrite(LED_BUILTIN, online ? HIGH : LOW);
}

bool timeReady() {
  return time(nullptr) > 1700000000;
}

void startNtp() {
  configTime(0, 0, "pool.ntp.org", "time.google.com");
  ntpStarted = true;
  nextNtp = millis() + NTP_RETRY_MS;
}

int pickInt(int* v, int n) {
  if (n <= 0) return 0;
  if (n == 1) return v[0];
  if (n == 2) return v[1];
  if (v[0] > v[1]) {
    int t = v[0];
    v[0] = v[1];
    v[1] = t;
  }
  if (v[1] > v[2]) {
    int t = v[1];
    v[1] = v[2];
    v[2] = t;
  }
  if (v[0] > v[1]) {
    int t = v[0];
    v[0] = v[1];
    v[1] = t;
  }
  return v[1];
}

float pickFloat(float* v, int n) {
  if (n <= 0) return 0;
  if (n == 1) return v[0];
  if (n == 2) return v[1];
  if (v[0] > v[1]) {
    float t = v[0];
    v[0] = v[1];
    v[1] = t;
  }
  if (v[1] > v[2]) {
    float t = v[1];
    v[1] = v[2];
    v[2] = t;
  }
  if (v[0] > v[1]) {
    float t = v[0];
    v[0] = v[1];
    v[1] = t;
  }
  return v[1];
}

Snap oldestFirst(int k) {
  int start = (histN == 3) ? histI : 0;
  return hist[(start + k) % 3];
}

void pushHist(const Snap& s) {
  hist[histI] = s;
  histI = (histI + 1) % 3;
  if (histN < 3) histN++;
}

float smoothTemp(uint8_t latestFlags, float latest) {
  if (latestFlags & 0x01) return latest;
  float v[3];
  int n = 0;
  for (int k = 0; k < histN; k++) {
    Snap s = oldestFirst(k);
    if ((s.flags & 0x01) == 0) v[n++] = s.temp;
  }
  return pickFloat(v, n);
}

int channelOf(const Snap& s, int which) {
  if (which == 0) return s.hum;
  if (which == 1) return s.light;
  return s.water;
}

int smoothChannel(uint8_t bit, uint8_t latestFlags, int latest, int which) {
  if (latestFlags & bit) return latest;
  int v[3];
  int n = 0;
  for (int k = 0; k < histN; k++) {
    Snap s = oldestFirst(k);
    if ((s.flags & bit) == 0) v[n++] = channelOf(s, which);
  }
  return pickInt(v, n);
}

void rememberLight(int light, bool ok) {
  if (!ok) return;
  trendLight[trendI] = light;
  trendAt[trendI] = millis();
  trendI = (trendI + 1) % TREND_N;
  if (trendN < TREND_N) trendN++;
}

bool gettingDark(int light, bool ok) {
  if (!ok || trendN < 4) return false;
  unsigned long now = millis();
  int reference = -1;
  for (int k = 0; k < trendN; k++) {
    int idx = (trendI - 1 - k + TREND_N * 2) % TREND_N;
    if (now - trendAt[idx] < 8000) continue;
    reference = trendLight[idx];
  }
  if (reference < 0) return false;
  return light >= reference + 15;
}

void rememberPressure(float pressure, bool ok) {
  if (!ok) return;
  unsigned long now = millis();
  if (trendPressureN > 0 && (long)(now - lastPressureStoreMs) < (long)PRESSURE_STORE_MS) {
    return;
  }
  trendPressure[trendPressureI] = pressure;
  trendPressureAt[trendPressureI] = now;
  lastPressureStoreMs = now;
  trendPressureI = (trendPressureI + 1) % TREND_N;
  if (trendPressureN < TREND_N) trendPressureN++;
}

// ΔP = hiện tại − mẫu cũ nhất trong buffer (ưu tiên mẫu ≥ ~10 phút nếu có).
// Áp suất giảm ≥ 1.5 hPa → sắp xấu đi.
float pressureDeltaNow(float pressure, bool ok) {
  lastPressureDelta = 0;
  if (!ok || trendPressureN < 2) return 0;
  unsigned long now = millis();
  float reference = -1;
  float oldest = -1;
  for (int k = 0; k < trendPressureN; k++) {
    int idx = (trendPressureI - 1 - k + TREND_N * 2) % TREND_N;
    unsigned long age = now - trendPressureAt[idx];
    if (age < PRESSURE_STORE_MS) continue;
    oldest = trendPressure[idx];
    if (age >= 600000UL) reference = trendPressure[idx];
  }
  if (reference < 0) reference = oldest;
  if (reference < 0) return 0;
  lastPressureDelta = pressure - reference;
  return lastPressureDelta;
}

bool pressureFalling(float delta) {
  return delta <= -1.5f;
}

Verdict classify(float temp, int humidity, int light, int water, uint8_t flags,
                 bool darker, bool pressureDrop, bool pressureOk) {
  bool waterOk = (flags & 0x08) == 0;
  bool humOk = (flags & 0x02) == 0;
  bool lightOk = (flags & 0x04) == 0;

  if (waterOk && water >= 25) {
    return {"flood", 3, "CẢNH BÁO NGẬP LỤT!",
            "Mực nước đo được đạt mức nguy hiểm. Đề phòng ngập úng đồ đạc."};
  }
  if (waterOk && water > 1 && water < 25) {
    return {"raining", 2, "TRỜI ĐANG CÓ MƯA",
            "Mực nước tích lũy đang tăng. Hãy mang theo áo mưa khi ra ngoài."};
  }
  // Sắp mưa: ưu tiên khí áp. Chỉ khi BMP lỗi mới dùng nhánh ẩm + tối (giữa kỳ).
  // Tránh báo giả ban đêm / sương mù (tối + ẩm cao nhưng áp suất ổn).
  if (waterOk && water <= 1 && humOk) {
    if (pressureOk) {
      if (humidity >= 80 && pressureDrop) {
        return {"pre_rain", 1, "CẢNH BÁO SẮP CÓ MƯA DÔNG",
                "Độ ẩm cao và áp suất không khí đang giảm nhanh."};
      }
    } else if (lightOk && humidity >= 85 && light >= 75 && darker) {
      return {"pre_rain", 1, "CẢNH BÁO SẮP CÓ MƯA DÔNG",
              "Cảm biến áp suất lỗi. Dự báo tạm theo độ ẩm và trời đang tối lên."};
    }
  }
  if (waterOk && water <= 1 && lightOk && light >= 60) {
    return {"overcast", 0, "TRỜI NHIỀU MÂY / ÂM U",
            "Trời râm mát, bức xạ nhiệt thấp."};
  }
  if (waterOk && water <= 1 && lightOk && light < 60 && humOk && humidity < 80) {
    return {"sunny", 0, "TRỜI NẮNG RÁO",
            "Thời tiết thuận lợi cho các hoạt động ngoài trời."};
  }
  return {"monitoring", 0, "ĐANG THEO DÕI THỜI TIẾT",
          "Số liệu chưa khớp mẫu mưa đã biết. Trạm tiếp tục quan trắc theo thời gian thực."};
}

void clockNow(int* h, int* m, int* s) {
  unsigned long add = (millis() - clockSetMs) / 1000UL;
  long total = (long)clockH * 3600L + clockM * 60L + clockS + (long)add;
  total %= 24L * 3600L;
  if (total < 0) total += 24L * 3600L;
  *h = (int)(total / 3600L);
  *m = (int)((total % 3600L) / 60L);
  *s = (int)(total % 60L);
}

int fieldOf(const char* json, char key) {
  char pat[4] = {'"', key, '"', 0};
  const char* p = strstr(json, pat);
  if (p == nullptr) return -1;
  p = strchr(p, ':');
  if (p == nullptr) return -1;
  return atoi(p + 1);
}

void pollPhoneClock() {
  if (WiFi.status() != WL_CONNECTED) return;
  if (nextClock != 0 && (long)(millis() - nextClock) < 0) return;
  nextClock = millis() + CLOCK_POLL_MS;
  if (!Firebase.get(fbdo, "/phone_clock")) return;
  String payload = fbdo.payload();
  int h = fieldOf(payload.c_str(), 'h');
  int m = fieldOf(payload.c_str(), 'm');
  int s = fieldOf(payload.c_str(), 's');
  if (h < 0 || h > 23 || m < 0 || m > 59) return;
  if (s < 0 || s > 59) s = 0;
  clockH = h;
  clockM = m;
  clockS = s;
  clockSetMs = millis();
  clockOk = true;
}

bool clockForLcd(int* h, int* m, int* s) {
  if (clockOk) {
    clockNow(h, m, s);
    return true;
  }
  time_t now = time(nullptr);
  if (now < 1700000000) return false;
  now += 7L * 3600L;
  struct tm* parts = gmtime(&now);
  if (parts == nullptr) return false;
  *h = parts->tm_hour;
  *m = parts->tm_min;
  *s = parts->tm_sec;
  return true;
}

void sendLine(const char* body) {
  char line[64];
  snprintf(line, sizeof(line), "%s|X:%02X", body, xorAll(body));
  Serial.println(line);
}

void replyToUno(const Verdict& verdict) {
  char body[48];
  int h = 0;
  int m = 0;
  int s = 0;
  if (clockForLcd(&h, &m, &s)) {
    snprintf(body, sizeof(body), "S:%s|R:%d|C:%02d%02d", verdict.status, verdict.rank, h, m);
  } else {
    snprintf(body, sizeof(body), "S:%s|R:%d", verdict.status, verdict.rank);
  }
  sendLine(body);
}

void sendClockTick() {
  if (nextClockTx != 0 && (long)(millis() - nextClockTx) < 0) return;
  nextClockTx = millis() + 20000;
  int h = 0;
  int m = 0;
  int s = 0;
  if (!clockForLcd(&h, &m, &s)) return;
  char body[16];
  snprintf(body, sizeof(body), "C:%02d%02d", h, m);
  sendLine(body);
}

void enqueue(const Pending& item) {
  if (qCount == QUEUE_LEN) {
    qHead = (qHead + 1) % QUEUE_LEN;
    qCount--;
  }
  int tail = (qHead + qCount) % QUEUE_LEN;
  queue[tail] = item;
  qCount++;
}

bool uploadOne(Pending& item) {
  if (WiFi.status() != WL_CONNECTED) return false;

  FirebaseJson json;
  if ((item.flags & 0x01) == 0) json.set("temperature", item.temperature);
  json.set("temperature_error", (item.flags & 0x01) != 0);

  if ((item.flags & 0x02) == 0) json.set("humidity", item.humidity);
  json.set("humidity_error", (item.flags & 0x02) != 0);

  if ((item.flags & 0x04) == 0) json.set("light", item.light);
  json.set("light_error", (item.flags & 0x04) != 0);

  if ((item.flags & 0x08) == 0) {
    json.set("water", item.water);
    json.set("water_mm", item.waterMm);
  }
  json.set("water_error", (item.flags & 0x08) != 0);

  if ((item.flags & 0x10) == 0) {
    json.set("pressure", item.pressure);
    json.set("pressure_delta", item.pressureDelta);
  }
  json.set("pressure_error", (item.flags & 0x10) != 0);

  json.set("status", item.status);
  json.set("alert_rank", item.rank);
  json.set("title", item.title);
  json.set("message", item.message);
  json.set("sun_alert", item.sun);
  if (item.sun) {
    json.set("sun_title", "TRỜI QUÁ NẮNG");
    json.set("sun_message", item.sunMessage);
  }
  json.set("sampled_at", (int)item.at);
  json.set("time_valid", item.timeValid);
  json.set("seq", item.seq);
  json.set("missed", item.missed);
  json.set("bad_frames", item.badFrames);

  // Chi luu /history cho mau bi giu lai luc mat WiFi. Luc online chi cap nhat current_weather.
  if (item.delayed && !item.historySent) {
    if (!Firebase.pushJSON(fbdo, "/history", json)) return false;
    item.historySent = true;
  }
  return Firebase.setJSON(fbdo, "/current_weather", json);
}

void serviceQueue() {
  if (qCount == 0) return;
  if (WiFi.status() != WL_CONNECTED) return;
  if ((long)(millis() - nextUpload) < 0) return;

  int last = (qHead + qCount - 1) % QUEUE_LEN;
  Pending item = queue[last];
  for (int i = 0; i < qCount; i++) {
    if (queue[(qHead + i) % QUEUE_LEN].delayed) item.delayed = true;
  }
  qHead = 0;
  qCount = 0;

  if (uploadOne(item)) {
    nextUpload = millis() + 300;
  } else {
    enqueue(item);
    nextUpload = millis() + 1500;
  }
}

bool readKey(const char* body, const char* key, char* out, size_t outLen) {
  const char* p = body;
  size_t keyLen = strlen(key);
  while (*p) {
    if ((p == body || p[-1] == '|') && strncmp(p, key, keyLen) == 0) {
      p += keyLen;
      size_t i = 0;
      while (*p && *p != '|' && i + 1 < outLen) out[i++] = *p++;
      out[i] = 0;
      return true;
    }
    p++;
  }
  return false;
}

void handleLine(char* line) {
  char* mark = strstr(line, "|X:");
  if (mark == nullptr || mark[3] == 0) {
    badFrames++;
    return;
  }
  *mark = 0;
  uint8_t expect = (uint8_t)strtol(mark + 3, nullptr, 16);
  if (xorAll(line) != expect) {
    badFrames++;
    return;
  }

  char tBuf[12], hBuf[8], lBuf[8], wBuf[8], mBuf[12], pBuf[12], fBuf[8], nBuf[8];
  if (!readKey(line, "T:", tBuf, sizeof(tBuf)) ||
      !readKey(line, "H:", hBuf, sizeof(hBuf)) ||
      !readKey(line, "L:", lBuf, sizeof(lBuf)) ||
      !readKey(line, "W:", wBuf, sizeof(wBuf)) ||
      !readKey(line, "F:", fBuf, sizeof(fBuf)) ||
      !readKey(line, "N:", nBuf, sizeof(nBuf))) {
    badFrames++;
    return;
  }

  Snap raw;
  raw.temp = atof(tBuf);
  raw.hum = atoi(hBuf);
  raw.light = atoi(lBuf);
  raw.water = atoi(wBuf);
  float waterMm = readKey(line, "M:", mBuf, sizeof(mBuf)) ? atof(mBuf) : raw.water;
  float pressure = 0;
  bool hasP = readKey(line, "P:", pBuf, sizeof(pBuf));
  if (hasP) pressure = atof(pBuf);
  raw.flags = (uint8_t)strtol(fBuf, nullptr, 16);
  // Ban tin cu khong co P: coi la loi ap suat de khong bia so.
  if (!hasP) raw.flags |= 0x10;
  int seq = atoi(nBuf);
  if (lastSeq >= 0 && seq > lastSeq + 1) {
    missed = (uint16_t)(missed + (seq - lastSeq - 1));
  }
  lastSeq = seq;

  pushHist(raw);

  float temp = smoothTemp(raw.flags, raw.temp);
  int humidity = smoothChannel(0x02, raw.flags, raw.hum, 0);
  int light = smoothChannel(0x04, raw.flags, raw.light, 1);
  int water = smoothChannel(0x08, raw.flags, raw.water, 2);
  bool lightOk = (raw.flags & 0x04) == 0;
  bool pressureOk = (raw.flags & 0x10) == 0;
  rememberLight(light, lightOk);
  float deltaP = pressureDeltaNow(pressure, pressureOk);
  rememberPressure(pressure, pressureOk);
  bool drop = pressureFalling(deltaP);

  Verdict verdict = classify(temp, humidity, light, water, raw.flags,
                             gettingDark(light, lightOk), drop, pressureOk);
  bool tempOk = (raw.flags & 0x01) == 0;
  bool waterOk = (raw.flags & 0x08) == 0;
  bool sun = tempOk && waterOk && lightOk && temp >= 35.0f && light < 60 && water <= 1;
  replyToUno(verdict);

  Pending item;
  memset(&item, 0, sizeof(item));
  item.temperature = temp;
  item.waterMm = waterMm;
  item.pressure = pressure;
  item.pressureDelta = deltaP;
  item.delayed = WiFi.status() != WL_CONNECTED;
  item.humidity = humidity;
  item.light = light;
  item.water = water;
  item.flags = raw.flags;
  item.timeValid = timeReady();
  item.at = item.timeValid ? time(nullptr) : 0;
  strncpy(item.status, verdict.status, sizeof(item.status) - 1);
  item.rank = verdict.rank;
  strncpy(item.title, verdict.title, sizeof(item.title) - 1);
  strncpy(item.message, verdict.message, sizeof(item.message) - 1);
  item.sun = sun;
  if (sun) {
    snprintf(item.sunMessage, sizeof(item.sunMessage),
             "Nhiệt độ %.1f°C và trời đang nắng gắt. Mặc áo chống nắng, đội nón và uống nhiều nước.",
             temp);
  }
  item.seq = (uint16_t)seq;
  item.missed = missed;
  item.badFrames = badFrames;
  enqueue(item);
}

void pollUno() {
  static char buf[128];
  static uint8_t len = 0;
  while (Serial.available()) {
    char c = (char)Serial.read();
    if (c == '\n') {
      buf[len] = 0;
      if (len > 0) handleLine(buf);
      len = 0;
    } else if (c != '\r' && len + 1 < sizeof(buf)) {
      buf[len++] = c;
    }
  }
}

void setup() {
  Serial.begin(9600);
  Serial.setTimeout(20);
  pinMode(LED_BUILTIN, OUTPUT);
  showLink(false);

  WiFi.mode(WIFI_STA);
  WiFi.setSleepMode(WIFI_NONE_SLEEP);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  unsigned long start = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - start < 20000) {
    delay(50);
    pollUno();
    showLink(((millis() / 250) % 2) == 0);
  }
  showLink(WiFi.status() == WL_CONNECTED);

  if (WiFi.status() == WL_CONNECTED) startNtp();

  config.database_url = FIREBASE_URL;
  config.signer.tokens.legacy_token = FIREBASE_AUTH;
  config.timeout.serverResponse = 8000;
  config.timeout.socketConnection = 8000;
  config.timeout.sslHandshake = 10000;
  Firebase.begin(&config, &auth);
  Firebase.reconnectWiFi(true);
}

void loop() {
  showLink(WiFi.status() == WL_CONNECTED);
  if (WiFi.status() == WL_CONNECTED && !timeReady() && (long)(millis() - nextNtp) >= 0) {
    startNtp();
  }
  sendClockTick();
  pollUno();
  serviceQueue();
  pollPhoneClock();
}
