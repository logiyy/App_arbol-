# Árbol navideño — app Bluetooth y programa de la ESP32

En esta carpeta va todo lo necesario para que el árbol funcione con la app:

| Carpeta | Qué es |
|---|---|
| `firmware/arbol_ble/arbol_ble.ino` | Programa de la ESP32 (Bluetooth BLE, 80 focos + estrella, servo, actualización desde la app) |
| `firmware/arbol_ble/secuencia.h` | La secuencia de luces del alumno ("Pino de navidad 2026", 24 cuadros) |
| `app/` | App Android hecha en Flutter, con el diseño de las 3 pantallas (Control, Ajustes, Cuidados) |
| `.github/workflows/compilar.yml` | Receta para que GitHub compile todo solo, sin instalar nada |
| `GUIA_LLAMADA.md` | Pasos para dictarle por teléfono a quien tiene el árbol |

---

## 1. Conseguir los archivos listos (`.apk` y `.bin`) con GitHub

GitHub compila la app y el programa en sus computadoras. Tú no instalas nada.

1. Crea una cuenta gratis en **github.com** (si no tienes).
2. Arriba a la derecha: **+ → New repository**. Nombre: `arbol-navideno`. Déjalo **Private** y dale **Create repository**.
3. En la página del repositorio nuevo, toca **uploading an existing file**.
4. Arrastra **el contenido** de esta carpeta (las carpetas `app`, `firmware` y los archivos `.md`) y dale **Commit changes**.
5. La carpeta `.github` empieza con punto y a veces la computadora la esconde y no se sube. Para asegurarte:
   - Toca **Add file → Create new file**.
   - En el nombre escribe exactamente: `.github/workflows/compilar.yml`
   - Copia y pega el contenido del archivo `compilar.yml` de esta carpeta.
   - **Commit changes**.
6. Entra a la pestaña **Actions**. Verás "Compilar Arbol navideno" trabajando (unos 10 minutos). Si no arranca solo, entra a "Compilar Arbol navideno" y toca **Run workflow**.
7. Cuando salga la palomita verde ✅, entra a esa ejecución y abajo, en **Artifacts**, descarga:
   - **app-android** → adentro está `Arbol_navideno.apk` (la app para el celular).
   - **programa-esp32** → adentro están:
     - `arbol_completo.bin` → para cargarlo **la primera vez** con Chrome (ver la guía de la llamada).
     - `arbol_actualizacion.bin` → para actualizar después **desde la app**, sin computadora.

Si sale una ❌ roja, entra a la ejecución, copia el error y pásamelo.

---

## 2. Si prefieres compilar en tu computadora

**Programa de la ESP32 (Arduino IDE):**
1. Placa: **ESP32C3 Dev Module** (núcleo ESP32 de Espressif, versión 3.x).
2. Biblioteca: **Adafruit NeoPixel** (Herramientas → Administrar bibliotecas). Ya no se usa FastLED: con la ESP32-C3 no mandaba señal a la tira.
3. Herramientas → **Partition Scheme: "Minimal SPIFFS (1.9MB APP with OTA)"**.
4. Herramientas → **USB CDC On Boot: Enabled**.
5. Programa → **Exportar binario compilado**. En la carpeta del programa aparece `build/…/arbol_ble.ino.merged.bin` (es el "completo").

**App (Flutter 3.24):** dentro de `app/` corre
`flutter create --platforms=android --project-name arbol_navideno .`, luego `python3 tool/preparar_android.py` y `flutter build apk --release`.

---

## 3. Cómo se usa la app

- Al abrirla pide permiso de **Dispositivos cercanos** (Bluetooth): hay que aceptarlo.
- Se conecta sola al árbol. La etiqueta de arriba en **Control** cambia a "Conectado".
- **Pintar focos:** elige un color (8 cuadros o la barra arcoíris) y toca un foco del árbol. Con los botones de la izquierda pintas **1 foco**, una **fila**, un **piso** o **todo** de un toque. Arrastra el fondo para ver la parte de atrás.
- **Modos:** **Fijo** (los colores que pintaste), **Parpadeo** (esos colores prenden y apagan) y **Secuencia** (la del alumno).
- **Movimiento:** las flechas giran el árbol de 10 en 10 grados; el círculo lo centra. **Vaivén**, **Baile** y **Mirar** lo mueven solo; tócalo otra vez para detenerlo.
- **Ajustes:** velocidad del movimiento, giro máximo, corregir el centro, brillo, buscar el árbol y actualizar el programa.
- **El árbol recuerda todo:** si lo apagas y lo prendes, vuelve con los mismos colores, modo y movimiento, aunque el teléfono no esté.
- **Actualizar el programa sin computadora:** en **Ajustes → Programa del árbol → Actualizar** y elige `arbol_actualizacion.bin`.

## 4. Datos de la tira (si tu árbol es distinto)

Están al inicio de `firmware/arbol_ble/arbol_ble.ino`. Cámbialos ahí; GitHub vuelve a compilar solo:

| Dato | De fábrica | Para qué |
|---|---|---|
| `NUM_LEDS` | 200 | LEDs de la tira. Pon el número real: si pones de más no pasa nada, pero las luces se ven más tenues porque el programa cuenta corriente de LEDs que no existen. Después del foco 81 se repite la secuencia. |
| `USAR_P0` | 0 | `1` si pusiste el primer LED con el diodo 1N4148 (P0). |
| `PIN_LED` / `PIN_SERVO` | 10 / 7 | Pines de la tira y del servo. |

El límite de corriente de las luces (900 mA) lo manda la app; está al inicio de `app/lib/ble.dart` (`limiteCorrienteMA`). Como NeoPixel no limita la corriente solo, el programa calcula cuánto pide la tira y baja el brillo para no pasarse.

## 5. Cuidado de la corriente (ya viene así)

- Bluetooth BLE a 0 dBm: consume poco y alcanza unos 10 m.
- Luces limitadas a 900 mA (el programa baja el brillo solo si hace falta) y brillo de 60 % de fábrica (se cambia en Ajustes).
- Las luces solo se vuelven a mandar a la tira cuando algo cambia: menos parpadeos raros.
- El servo nunca brinca: arranca y frena suave, y no pasa de ±35° para no jalar los cables.
- Usa un **cargador USB-A de 5 V y 2 A** con cable USB-A a tipo C. Los cargadores tipo C a tipo C no mandan corriente a este conector.
