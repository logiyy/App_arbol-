# Guía para la llamada — poner la app en el árbol

Léela tú en voz alta, paso por paso. Entre paréntesis está lo que debe pasar.

## Antes de la llamada

Mándale por WhatsApp a quien tiene el árbol:
1. `arbol_completo.bin` (se carga a la ESP32 desde la computadora).
2. `Arbol_navideno.apk` (se instala en su celular Android).

Necesita: una **computadora con Chrome o Edge** (Windows o Mac, puede ser prestada), el **cable USB-C** de la ESP32 (que sea de datos, no solo de carga), el **celular Android**, el árbol y su **cargador USB-A de 2 A** con cable USB-A a tipo C.

---

## Parte 1 — Revisar el árbol (3 min)

1. **"Desconecta el cargador del árbol y apaga el switch."**
2. **"Revisa que ningún cable esté suelto, sobre todo el de datos de la tira (el del pin 10) y los del servo."**
3. **"Busca el capacitor grande junto al servo: un cilindro con una franja de rayitas (−). ¿Está?"**
   - **Sí:** perfecto, sigue.
   - **No:** anótalo. Si el árbol se reinicia cuando se mueve, hay que ponerlo: **1000 µF, 16 V**, pata larga (+) al 5 V y franja (−) a GND.

## Parte 2 — Cargar el programa nuevo (5 min)

4. **"En la computadora, descarga el archivo `arbol_completo.bin` que te mandé. Guárdalo donde lo encuentres, por ejemplo en el Escritorio."**
5. **"Abre Chrome y entra a esta página:"** `https://espressif.github.io/esptool-js/`
6. **"Con el switch APAGADO, conecta la ESP32 a la computadora con el cable USB-C."**
7. **"En la parte de *Program*, en *Baudrate* elige `460800` y toca el botón *Connect*."**
8. **"Sale una ventanita con una lista. Elige el que dice *USB JTAG/serial debug unit* (o un puerto COM / usbmodem) y toca *Conectar*."**
   - (Abajo, en la consola, aparecen letras y dice *ESP32-C3*.)
   - **Si no aparece nada en la lista:** desconecta el cable, **mantén presionado el botón BOOT** de la ESP32 (el pequeño que dice B o BOOT), conecta el cable sin soltarlo, suelta y vuelve a tocar *Connect*.
9. **"En *Flash Address* debe decir `0x0`. Al lado, toca *Elegir archivo* y selecciona `arbol_completo.bin`."**
10. **"Toca *Program* y espera. No desconectes nada."**
    - (Avanza una barra; tarda 1 o 2 minutos. Al terminar dice algo como *Leaving…* o *Hard resetting*.)
11. **"Desconecta el cable USB de la computadora."**

## Parte 3 — Probar el árbol (2 min)

12. **"Conecta el cargador USB-A de 2 A al árbol y prende el switch."**
    - (El servo se acomoda al centro y se prenden los focos de colores.)
    - **Si no prende nada:** revisa el switch y que el cargador sea USB-A con cable USB-A a tipo C (los de tipo C a tipo C no funcionan con este árbol).
    - **Si solo prenden algunos focos o hay focos "locos":** revisa el cable de datos y la GND de la tira.

## Parte 4 — Instalar la app (3 min)

13. **"En el celular Android, abre WhatsApp y toca el archivo `Arbol_navideno.apk`."**
14. **"Si dice que no se permiten apps de origen desconocido, toca *Configuración* y activa *Permitir de esta fuente*. Regresa y toca *Instalar*."**
    - Si sale "Google Play Protect" o "app no reconocida": **Más detalles → Instalar de todas formas**.
15. **"Abre la app *Árbol navideño*. Cuando pida permiso de *Dispositivos cercanos* o Bluetooth, toca *Permitir*."** (Si lo pide, que active el Bluetooth.)
    - (En unos segundos, la etiqueta de arriba cambia a *Conectado*.)
    - **Si no se conecta:** toca la etiqueta de arriba para reintentar. Revisa que el árbol esté prendido y cerca (menos de 5 m).

## Parte 5 — Probar todo con la app (3 min)

16. **"Toca el cuadro rojo y luego toca un foco del árbol en la pantalla."** (Ese foco se pone rojo en el árbol de verdad.)
17. **"Toca *TODO* a la izquierda y luego el cuadro verde, y toca cualquier foco."** (Todo el árbol se pone verde.)
18. **"Toca *Parpadeo*."** (Las luces prenden y apagan.) **"Ahora *Secuencia*."** (Corre la secuencia del alumno.)
19. **"Toca las flechas."** (El árbol gira a un lado y al otro.) **"Toca el círculo."** (Regresa al centro.)
20. **"Toca *Baile*."** (El árbol se mueve solo.) **"Tócalo otra vez para detenerlo."**
21. **"Ve a *Ajustes* (el engrane) y mueve la barra de *Brillo*."** (Las luces cambian de brillo.) 🎄

---

## Si algo falla

| Qué pasa | Qué hacer |
|---|---|
| Al moverse el árbol, todo se apaga y se vuelve a prender | Falta corriente. Usar el cargador USB-A de 2 A y revisar el capacitor de 1000 µF junto al servo. Bajar el **Brillo** en Ajustes. |
| Unos focos se ponen de colores raros de repente | Problema de la señal de datos: GND corta de la tira al ESP32 y la resistencia de 330 Ω pegada a la tira. Si sigue, poner el LED "traductor" (P0) con el diodo 1N4148. |
| El árbol no queda derecho en el centro | **Ajustes → Corregir centro**, mover la barra hasta que quede derecho. |
| El árbol gira muy poco o muy rápido | **Ajustes → Giro máximo** y **Velocidad**. |
| La app dice "Sin conexión" | Prender el árbol, tocar la etiqueta de arriba, o **Ajustes → Buscar árbol**. |
| La Parte 2 no conecta | Probar otro cable USB (algunos solo cargan) y el truco del botón BOOT. |

## Después: actualizar sin computadora

Si después hay que corregir algo, te mando `arbol_actualizacion.bin`. Desde la app: **Ajustes → Programa del árbol → Actualizar → elegir el archivo**. Tarda unos 2 o 3 minutos y el árbol se reinicia solo.
