// =====================================================================
//  ÁRBOL NAVIDEÑO — Programa de la ESP32 con Bluetooth (BLE)
//  ESP32-C3 Super Mini + tira WS2812B (80 focos + estrella) + servo SG90
// ---------------------------------------------------------------------
//  Placa en Arduino IDE: "ESP32C3 Dev Module" (núcleo ESP32 versión 3.x)
//  Partition Scheme:     "Minimal SPIFFS (1.9MB APP with OTA)"
//                        (necesario para poder actualizar desde la app)
//  USB CDC On Boot:      "Enabled"
//  Biblioteca:           FastLED (el servo no necesita biblioteca)
// ---------------------------------------------------------------------
//  PENSADO PARA CUIDAR LA CORRIENTE
//   - Bluetooth de baja energía (BLE) con potencia de radio baja (0 dBm).
//   - Límite de corriente de las luces (900 mA de fábrica, se cambia en la app).
//   - Las luces solo se vuelven a mandar a la tira cuando algo cambia.
//   - El servo nunca brinca: llega poco a poco a cada ángulo.
// ---------------------------------------------------------------------
//  CONEXIONES
//   Tira de LEDs: GPIO10 -> resistencia 330 ohm -> DIN del primer LED
//   Servo:        GPIO7  -> cable naranja (rojo al bus de 5 V, café a GND)
//   Opcional: primer LED "traductor" (P0) alimentado con un diodo 1N4148.
//             Si lo pusiste, actívalo en la app: Ajustes -> Luces.
// =====================================================================

#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>
#include <Update.h>
#include <Preferences.h>
#include <FastLED.h>
#include "secuencia.h"

#define VERSION "Arbol v1.0"

// ---------- Pines ----------
#define PIN_LED   10
#define PIN_SERVO 7
#define MAX_LEDS  201          // hasta 200 LEDs + el P0
#define N_FOCOS   81           // P1..P80 y la estrella P81 (lo que se pinta en la app)

// ---------- Bluetooth (mismos UUID que la app) ----------
#define UUID_SERVICIO "c0de0001-4152-424f-8000-000000000001"
#define UUID_ORDENES  "c0de0002-4152-424f-8000-000000000001"
#define UUID_OTA      "c0de0003-4152-424f-8000-000000000001"
#define UUID_INFO     "c0de0004-4152-424f-8000-000000000001"

CRGB leds[MAX_LEDS];
CLEDController* tira;
Preferences prefs;

// =====================================================================
//  AJUSTES (los manda la app y se guardan en la ESP32)
// =====================================================================
int  nLeds = 81;           // LEDs de la tira (sin contar el P0)
bool usarP0 = false;       // primer LED "traductor" con diodo
int  limiteMA = 900;       // corriente máxima de las luces
int  velMov = 170;         // velocidad de los movimientos en % (50-300)
int  giroMax = 30;         // grados hacia cada lado (10-35: la ranura de los cables es de ±38°)
int  corrCentro = 0;       // corrige el centro del servo (-15..15)

// =====================================================================
//  LUCES
// =====================================================================
uint8_t pintado[N_FOCOS * 3];   // colores que se pintaron en la app (R, G, B de cada foco)
bool lucesOn = true;
int  modo = 0;                  // 0 fijo, 1 parpadeo, 2 secuencia
int  brillo = 60;               // 10-100 %
uint32_t t0Modo = 0;
uint16_t cuadro = 0;
uint32_t inicioCuadro = 0;

CRGB colorSeq(uint16_t k, uint8_t i) {
  const uint8_t* p = &SEQ[k][i * 3];
  return CRGB(pgm_read_byte(p), pgm_read_byte(p + 1), pgm_read_byte(p + 2));
}

// Arma los 81 colores que tocan ahora, según el modo
void coloresDeAhora(CRGB* c) {
  if (!lucesOn) { for (int i = 0; i < N_FOCOS; i++) c[i] = CRGB::Black; return; }
  if (modo == 2) {
    uint32_t t = millis() - inicioCuadro;
    if (t >= SEQ_MS[cuadro]) { cuadro = (cuadro + 1) % SEQ_CUADROS; inicioCuadro = millis(); t = 0; }
    uint16_t antes = (cuadro + SEQ_CUADROS - 1) % SEQ_CUADROS;
    uint32_t m = SEQ_SUAVE[cuadro] ? t * 255UL / SEQ_MS[cuadro] : 255;
    if (m > 255) m = 255;
    for (int i = 0; i < N_FOCOS; i++) c[i] = blend(colorSeq(antes, i), colorSeq(cuadro, i), (uint8_t)m);
    return;
  }
  bool apagado = (modo == 1) && ((millis() - t0Modo) / 500) % 2;
  for (int i = 0; i < N_FOCOS; i++)
    c[i] = apagado ? CRGB::Black : CRGB(pintado[i * 3], pintado[i * 3 + 1], pintado[i * 3 + 2]);
}

CRGB ultimos[N_FOCOS];
uint32_t tLuces = 0, tEnvio = 0;
bool forzar = true;

void actualizarLuces() {
  if (millis() - tLuces < 20) return;
  tLuces = millis();
  CRGB c[N_FOCOS];
  coloresDeAhora(c);
  // Solo se manda a la tira si algo cambió (y una vez cada 2 s para corregir cualquier error).
  // Menos envíos = menos oportunidad de que un dato llegue dañado.
  bool igual = !forzar && memcmp(c, ultimos, sizeof(c)) == 0;
  if (igual && millis() - tEnvio < 2000) return;
  memcpy(ultimos, c, sizeof(c));
  forzar = false;
  tEnvio = millis();
  int p0 = usarP0 ? 1 : 0;
  for (int j = 0; j < nLeds; j++) leds[j + p0] = c[j % N_FOCOS];   // después del foco 81 se repite
  if (usarP0) leds[0] = CRGB(0, 0, 6);                             // P0 tenue (y el MH-CD42 no se apaga)
  FastLED.setBrightness(brillo * 255 / 100);
  FastLED.show();
}

void prepararTira() {
  tira->setLeds(leds, nLeds + (usarP0 ? 1 : 0));
  FastLED.setMaxPowerInVoltsAndMilliamps(5, limiteMA);
  FastLED.clear(true);
  forzar = true;
}

// =====================================================================
//  SERVO (generador de pulsos interno, sin biblioteca)
// =====================================================================
#define SERVO_BITS 14
float ang = 90;               // ángulo actual
int   metaManual = 90;        // a dónde va cuando se mueve con las flechas
int   mov = 0;                // 0 a mano, 1 vaivén, 2 baile, 3 mirar a los lados
uint8_t paso = 0;
float desde = 0;
uint32_t tPaso = 0, tServo = 0;

// Movimientos: ángulo respecto al centro (escala de ±35°), ms para llegar, ms de pausa
struct Paso { int8_t ang; uint16_t ms; uint16_t pausa; };
const Paso VAIVEN[] = { { 35, 1400, 400}, {-35, 2200, 400}, {  0, 1200, 300} };
const Paso BAILE[]  = { {-25,  600, 150}, { 25,  900, 150}, {  0,  500, 100},
                        {-12,  220,   0}, { 12,  300,   0}, {-12,  300,   0}, { 12,  300,   0}, {  0,  220, 600} };
const Paso MIRAR[]  = { {  0,  300, 800}, {-35, 1300, 1500}, { 35, 2400, 1500}, {  0, 1300, 1000} };
const Paso* const MOVS[] = { nullptr, VAIVEN, BAILE, MIRAR };
const uint8_t MOVS_N[] = { 0, 3, 8, 4 };

int centro() { return 90 + corrCentro; }

void servoIniciar() {
#if ESP_ARDUINO_VERSION_MAJOR >= 3
  ledcAttach(PIN_SERVO, 50, SERVO_BITS);
#else
  ledcSetup(0, 50, SERVO_BITS);
  ledcAttachPin(PIN_SERVO, 0);
#endif
}

void servoAngulo(float a) {
  a = constrain(a, (float)(centro() - giroMax), (float)(centro() + giroMax));
  float us = 500 + a * (2400 - 500) / 180.0;            // 500 us = 0°, 2400 us = 180°
  uint32_t d = (uint32_t)(us * (1 << SERVO_BITS) / 20000.0);
#if ESP_ARDUINO_VERSION_MAJOR >= 3
  ledcWrite(PIN_SERVO, d);
#else
  ledcWrite(0, d);
#endif
}

void empezarMovimiento(int m) {
  mov = constrain(m, 0, 3);
  paso = 0; desde = ang - centro(); tPaso = millis();
}

void actualizarServo() {
  if (millis() - tServo < 15) return;
  tServo = millis();
  float escala = giroMax / 35.0;
  if (mov) {
    const Paso& p = MOVS[mov][paso];
    uint32_t t = (millis() - tPaso) * velMov / 100;
    float meta = p.ang * escala;
    if (t < p.ms) ang = centro() + desde + (meta - desde) * (1 - cos(t / (float)p.ms * PI)) / 2;   // arranca y frena suave
    else {
      ang = centro() + meta;
      if (t >= (uint32_t)p.ms + p.pausa) { paso = (paso + 1) % MOVS_N[mov]; desde = meta; tPaso = millis(); }
    }
  } else {
    float meta = metaManual + corrCentro;
    float v = 0.8 * velMov / 100;                                  // grados por paso de 15 ms
    if (fabs(meta - ang) <= v) ang = meta; else ang += (meta > ang ? v : -v);
  }
  servoAngulo(ang);
}

// =====================================================================
//  GUARDAR (se espera 3 s después del último cambio para no gastar la memoria)
// =====================================================================
uint32_t tCambio = 0;
bool porGuardar = false;
void cambio() { porGuardar = true; tCambio = millis(); }

void guardar() {
  prefs.putBytes("col", pintado, sizeof(pintado));
  prefs.putBool("on", lucesOn);  prefs.putUChar("modo", modo);  prefs.putUChar("bri", brillo);
  prefs.putUChar("mov", mov);    prefs.putUChar("ang", metaManual);
  prefs.putUChar("n", nLeds);    prefs.putBool("p0", usarP0);   prefs.putUShort("mA", limiteMA);
  prefs.putUShort("vel", velMov); prefs.putUChar("giro", giroMax); prefs.putChar("corr", corrCentro);
}

void cargar() {
  // De fábrica: focos de colores como en la app
  const uint32_t C7[7] = {0xff2a2a, 0x2f7bff, 0xffffff, 0xffd23f, 0xff8a1f, 0x22d36b, 0xb44dff};
  for (int i = 0; i < N_FOCOS; i++) {
    uint32_t c = (i == 80) ? 0xffd23f : C7[(i * 3) % 7];
    pintado[i * 3] = c >> 16; pintado[i * 3 + 1] = c >> 8; pintado[i * 3 + 2] = c;
  }
  if (prefs.getBytesLength("col") == sizeof(pintado)) prefs.getBytes("col", pintado, sizeof(pintado));
  lucesOn = prefs.getBool("on", true);   modo = prefs.getUChar("modo", 0);   brillo = prefs.getUChar("bri", 60);
  mov = prefs.getUChar("mov", 0);        metaManual = prefs.getUChar("ang", 90);
  nLeds = prefs.getUChar("n", 81);       usarP0 = prefs.getBool("p0", false); limiteMA = prefs.getUShort("mA", 900);
  velMov = prefs.getUShort("vel", 170);  giroMax = prefs.getUChar("giro", 30); corrCentro = prefs.getChar("corr", 0);
}

// =====================================================================
//  BLUETOOTH
// =====================================================================
BLEServer* servidor;
BLECharacteristic* chOta;
bool otaActivo = false, otaReiniciar = false;

class AlConectar : public BLEServerCallbacks {
  void onConnect(BLEServer* s) {}
  void onDisconnect(BLEServer* s) {
    // Las luces y el movimiento siguen como estaban: el árbol funciona sin el teléfono.
    delay(50);
    BLEDevice::startAdvertising();             // vuelve a ser visible
  }
};

class AlRecibirOrden : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic* c) {
    auto v = c->getValue();
    const uint8_t* d = (const uint8_t*)v.c_str();
    size_t n = v.length();
    if (n < 1 || otaActivo) return;
    switch (d[0]) {
      case 'K':                                                    // colores: K, primer foco, R G B, R G B...
        if (n >= 5) {
          int i0 = d[1];
          for (size_t k = 2; k + 2 < n; k += 3) {
            int i = i0 + (k - 2) / 3;
            if (i < N_FOCOS) { pintado[i * 3] = d[k]; pintado[i * 3 + 1] = d[k + 1]; pintado[i * 3 + 2] = d[k + 2]; }
          }
          cambio();
        }
        break;
      case 'L':                                                    // luces: modo, brillo, encendidas
        if (n >= 4) {
          int m = constrain(d[1], 0, 2);
          if (m != modo) { t0Modo = millis(); cuadro = 0; inicioCuadro = millis(); }
          modo = m; brillo = constrain(d[2], 10, 100); lucesOn = d[3] != 0;
          cambio();
        }
        break;
      case 'S':                                                    // ángulo a mano (55..125)
        if (n >= 2) { mov = 0; metaManual = constrain(d[1], 55, 125); cambio(); }
        break;
      case 'V':                                                    // movimiento: 0 ninguno, 1 vaivén, 2 baile, 3 mirar
        if (n >= 2) { int antes = mov; if (d[1] != mov) empezarMovimiento(d[1]); if (antes && !mov) metaManual = 90; cambio(); }
        break;
      case 'A':                                                    // ajustes
        if (n >= 7) {
          velMov = constrain(d[1] * 2, 50, 300);
          giroMax = constrain(d[2], 10, 35);
          corrCentro = constrain((int8_t)d[3], -15, 15);
          limiteMA = constrain(d[4] * 10, 300, 1500);
          int nn = constrain(d[5], 10, 200);
          bool p0 = d[6] != 0;
          bool otraTira = (nn != nLeds) || (p0 != usarP0);
          nLeds = nn; usarP0 = p0;
          if (otraTira) prepararTira();
          else { FastLED.setMaxPowerInVoltsAndMilliamps(5, limiteMA); forzar = true; }
          cambio();
        }
        break;
    }
  }
};

// ---------- Actualización desde la app ----------
size_t otaTotal = 0, otaRecibido = 0;
void otaAviso(const char* txt) { chOta->setValue((uint8_t*)txt, strlen(txt)); chOta->notify(); }

class AlRecibirOta : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic* c) {
    auto v = c->getValue();
    const uint8_t* d = (const uint8_t*)v.c_str();
    size_t n = v.length();
    if (n < 1) return;
    if (d[0] == 'B' && n >= 5) {                                  // inicio + tamaño
      otaTotal = d[1] | (d[2] << 8) | (d[3] << 16) | ((uint32_t)d[4] << 24);
      otaRecibido = 0;
      mov = 0;
      FastLED.clear(true);                                        // apaga las luces mientras se actualiza
      otaActivo = Update.begin(otaTotal);
      otaAviso(otaActivo ? "OK" : "ERR");
    } else if (d[0] == 'D' && otaActivo) {                        // datos
      if (Update.write((uint8_t*)d + 1, n - 1) != n - 1) { otaActivo = false; Update.abort(); otaAviso("ERR"); return; }
      otaRecibido += n - 1;
    } else if (d[0] == 'E' && otaActivo) {                        // fin
      otaActivo = false;
      if (otaRecibido == otaTotal && Update.end(true)) { otaAviso("DONE"); otaReiniciar = true; }
      else { Update.abort(); otaAviso("ERR"); forzar = true; }
    }
  }
};

// =====================================================================
void setup() {
  Serial.begin(115200);
  prefs.begin("arbol", false);
  cargar();

  // Servo: primero al centro
  servoIniciar();
  ang = centro();
  servoAngulo(ang);
  if (mov) empezarMovimiento(mov);

  // Tira de LEDs
  tira = &FastLED.addLeds<WS2812B, PIN_LED, GRB>(leds, MAX_LEDS);
  prepararTira();
  t0Modo = inicioCuadro = millis();

  // Bluetooth
  BLEDevice::init("Arbol navideno");
  BLEDevice::setPower(ESP_PWR_LVL_N0);          // 0 dBm: alcanza ~10 m y consume poco
  BLEDevice::setMTU(247);
  servidor = BLEDevice::createServer();
  servidor->setCallbacks(new AlConectar());
  BLEService* serv = servidor->createService(UUID_SERVICIO);

  BLECharacteristic* chOrd = serv->createCharacteristic(UUID_ORDENES,
      BLECharacteristic::PROPERTY_WRITE | BLECharacteristic::PROPERTY_WRITE_NR);
  chOrd->setCallbacks(new AlRecibirOrden());

  chOta = serv->createCharacteristic(UUID_OTA,
      BLECharacteristic::PROPERTY_WRITE | BLECharacteristic::PROPERTY_NOTIFY);
  chOta->addDescriptor(new BLE2902());
  chOta->setCallbacks(new AlRecibirOta());

  BLECharacteristic* chInfo = serv->createCharacteristic(UUID_INFO, BLECharacteristic::PROPERTY_READ);
  chInfo->setValue((uint8_t*)VERSION, strlen(VERSION));

  serv->start();
  BLEAdvertising* anuncio = BLEDevice::getAdvertising();
  anuncio->addServiceUUID(UUID_SERVICIO);
  anuncio->setScanResponse(true);
  BLEDevice::startAdvertising();
  Serial.println(VERSION " listo");
}

void loop() {
  if (!otaActivo) {
    actualizarServo();
    actualizarLuces();
    if (porGuardar && millis() - tCambio > 3000) { porGuardar = false; guardar(); }
  }
  if (otaReiniciar) { delay(500); ESP.restart(); }
  delay(1);
}
