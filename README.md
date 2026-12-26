# Rane SL 4 macOS Driver (Apple Silicon and Intel)

**Looking for the Rane SL 2, SL 3, Sixty-One, Sixty-Two (and Sixty-Two Z), Sixty-Four or
Sixty-Eight?** → [SL 2 driver][sl2] · [SL 3 driver][sl3] · [Sixty-series driver][sixty]

**¿Buscas el Rane SL 2, SL 3, Sixty-One, Sixty-Two (y Sixty-Two Z), Sixty-Four o Sixty-Eight?** →
[driver del SL 2][sl2] · [driver del SL 3][sl3] · [driver de la serie Sixty][sixty]

**Native User-Space CoreAudio Driver + Serato DJ Pro 2.5.5 Bridge (`SL4Api.framework`) for Rane SL 4
on Modern Macs**

*Original idea & project by **pepelee (PPLEE)** — [@pepeleedj][pepelee] | Co-authored & maintained
with **Ben XO** ([@ben-xo][benxo-github], Instagram [@benxo][benxo])*

* [**⬇️ DOWNLOAD INSTALLER (.ZIP)**][zip]
* [**📋 ALL RELEASES & CHANGES**][releases]
* [**🇪🇸 LEER EN ESPAÑOL**][es] (más abajo)

---

## 🇬🇧 English

### Why does this exist?

When Apple transitioned to **Apple Silicon (M1 / M2 / M3 / M4)** and modern macOS versions, Rane and
Serato discontinued support for the flagship **Rane SL 4** dual-USB DVS audio interface because the
official Rane driver relied on a legacy Intel Kernel Extension (`SL4.10.9.kext`).

**This project brings the Rane SL 4 to Apple Silicon (M1 or later) and Intel Macs with modern macOS
(Monterey, Ventura, Sonoma, Sequoia, and newer):**

* ✅ **Designed for Serato DJ Pro 2.5.5.** Serato DJ Pro 2.5.5 is the last official version to
  support the SL 4. It unlocks 4-deck DVS `ABS` / `REL` / `INT` modes, `THRU` per deck, and the USB
  A / USB B port status through a replacement `SL4Api.framework`.
* ✅ **NO SIP Disable Required:** Runs 100% in user space via Apple's modern `AudioServerPlugIn`
  (CoreAudio HAL) and `IOUSBHost` frameworks, plus a custom Universal `SL4Api.framework` user-space
  bridge. It uses NO active kernel extensions (.kext), so it does NOT need the Mac's security
  lowered (SIP / Reduced Security).
* ✅ **Includes the SL 4 Control Panel app** (in Applications, macOS 12+) and a terminal control
  utility (`sl4panel`): **Thru** per deck (decks 1–4), level meters, output volume, the sample rate,
  which USB port (A or B) the Mac is on and whether a computer is on the other, and the firmware
  version.
* ✅ **Works as a 10-In / 10-Out (24-bit) CoreAudio Soundcard** in **Mixxx, Traktor, Ableton Live,
  Rekordbox, Logic Pro**, and system-wide macOS audio.
* ✅ **48 kHz or 96 kHz, chosen on the SL 4 itself** (its SAMPLE RATE switch, on the back): the
  driver follows it (the SL 4 has no 44.1 kHz, and no computer can change its rate).
* ✅ **Low-latency DVS engine, shared with the Rane SL 2 and SL 3 drivers:** deep-scheduled
  late-write playback and early-read capture ([docs/SL4-AUDIO-ENGINE.md][engine]). On the SL 4 it
  measures an 8.9 ms DVS round trip at a 64-frame buffer at 48 kHz, and 7.2 ms at 96 kHz.
* ✅ **Output volume and mute** from the menu bar and the volume keys, and per channel in Audio MIDI
  Setup.

### Install

1. [**Download `Rane-SL4-Installer-macOS-Universal.zip`**][zip] and unzip it on your Mac.
2. Open the **`Rane-SL4-Installer`** folder and double-click **`Install.command`** (or
   **`RaneSL4-macOS-Universal.pkg`**: both install exactly the same).
3. The first time, macOS blocks it, as it does any download not signed by Apple. Click **Done**,
   then open System Settings → Privacy & Security, scroll down and click **Open Anyway**. macOS may
   ask for your password or Touch ID, then asks once more: click **Open Anyway** again. (On macOS 12
   to 14, right-click the file and choose **Open** instead, then **Open** again.)
4. Approve it when macOS asks (with your Mac's password or Touch ID).
5. **Done!** The audio engine (coreaudiod) restarts by itself. No restart needed, except on an Intel
   Mac that had Rane's original driver loaded. Plug in your Rane SL 4 via USB A or USB B.

If Rane's original driver is installed, the installer removes it: this driver replaces it.

### How the driver works day to day

* Download and install Serato DJ Pro 2.5.5. Connect your Rane SL 4 by USB and open **Serato DJ Pro
  2.5.5**: it finds the interface at once and turns on the `ABS` / `REL` / `INT` and `THRU` modes.
  On a Mac with M1 or later, the first time you open an Intel app such as Serato DJ Pro 2.5.5, macOS
  offers to install Rosetta 2 if it isn't installed yet.
* **Audio channels (10 inputs / 10 outputs, 24-bit, 48 or 96 kHz):**
  * Channels 1 and 2: Deck 1
  * Channels 3 and 4: Deck 2
  * Channels 5 and 6: Deck 3
  * Channels 7 and 8: Deck 4
  * Channels 9 and 10: Aux (auxiliary input / output)
* **Sample rate:** to change it, set the SAMPLE RATE switch on the SL 4. It can't be changed from
  Audio MIDI Setup or from the app. If Serato DJ Pro 2.5.5 is open when you change it, it should
  follow the change and show its sample-rate message; if it doesn't, restart it.
* **The SL 4 Control Panel app** (in Applications) switches **Thru** on or off for each deck (Decks
  1-4; Aux has no Thru) and sets the output volume, and shows the SL 4's sample rate, which of the
  SL 4's USB ports this Mac is on, and level meters. The SL 4 doesn't report where its **PHONO /
  CD** switches are, so they aren't shown: check them on the SL 4 itself.
* **Output volume:** the SL 4 has no volume control of its own, so the driver provides one. It
  applies to everything the SL 4 plays, **Serato's decks included**, and macOS remembers it: if your
  decks sound quiet in Serato, check the SL 4's volume.
* **Hot plugging:** you can plug and unplug the Rane SL 4's USB cable at any time.
* **On an older Mac with USB 2 only** (such as a 2010 MacBook Air), heavy background work can cause
  brief input dropouts, which Serato in `REL` hears as a dropout and a small slip. Close other apps
  while you play.

### The commands in the folder

* **`Install.command`** installs the CoreAudio driver, the `SL4Api.framework` library for Serato DJ
  Pro 2.5.5, the SL 4 Control Panel app and the `sl4panel`, `sl4dump` and `sl4flash` tools;
  **`Uninstall.command`** removes them. macOS keeps the driver's settings (the volume, the input
  safety offset and Serato's decks), so a later install starts with them.
* **`Control-Panel.command`** opens the SL 4 Control Panel app.
* **`Test-Kit.command`** and **`Diagnostic-Capture.command`** are for the next section.
* **`Español`** has the install, uninstall, control-panel and test-kit commands in Spanish, and
  **`tools`** has what the commands use, and the firmware tools. Rane's firmware isn't included.

### Help to test, or report a problem

You can help by running the test kit on your SL 4. Never test before a gig.
[How to test, and what each step finds out][testing].

1. Install the driver and connect the SL 4. Keep the mixer's master, booth and headphone levels low.
2. Double-click **`Test-Kit.command`**. It checks the driver by itself, then asks a few short
   questions.
3. At the end, a zip of results appears on your Desktop. Open a new issue with the
   ["SL 4 test report"][report] form, attach the zip, and send it.

**`Diagnostic-Capture.command`** is for when something's wrong: no questions, one text file on your
Desktop to attach to a [Bug report][report]. It works before installing too.

Run one of the two, not both: the test kit's zip has the diagnostic in it. Neither keeps names,
serial numbers or personal files.

Working on the code: [CONTRIBUTING.md][contributing].

---

## 🇪🇸 Español (Instrucciones en Español)

### ¿Qué es este proyecto?

Con la llegada de los procesadores **Apple Silicon (M1 / M2 / M3 / M4)** y los nuevos sistemas
macOS, las míticas tarjetas **Rane SL 4** quedaron sin soporte oficial porque el driver original de
Rane dependía de una extensión de kernel antigua (`SL4.10.9.kext`) para procesadores Intel.

**Este proyecto lleva la Rane SL 4 a cualquier Mac moderno (M1 o posterior, así como Macs Intel) con
macOS Monterey, Ventura, Sonoma, Sequoia o posterior:**

* ✅ **Compatible con Serato DJ Pro 2.5.5.** Serato DJ Pro 2.5.5 es la última versión oficial
  compatible con la SL 4. Activa los 4 platos en modo DVS `ABS` / `REL` / `INT`, `THRU` por plato y
  el estado de los puertos USB A/B, mediante un `SL4Api.framework` de reemplazo.
* ✅ **SIN desactivar la seguridad del Mac (SIP).** Todo funciona en espacio de usuario (plugin HAL
  de CoreAudio `SL4Device.driver` sobre `IOUSBHost`). NO utiliza extensiones de kernel (.kext)
  activas, por lo que NO requiere desactivar la seguridad del Mac (SIP / Reduced Security).
* ✅ **Incluye la app SL 4 Control Panel** (en Aplicaciones, macOS 12+) y la utilidad `sl4panel`:
  **Thru** por plato (1–4), medidores, volumen de salida, frecuencia de muestreo, puerto USB (A o B)
  y el estado del otro puerto, y la versión del firmware.
* ✅ **Tarjeta de sonido de 10 Entradas y 10 Salidas (24-bit)** en **Ableton Live, Traktor, Mixxx,
  Rekordbox, Logic Pro** y el audio general de macOS.
* ✅ **48 kHz o 96 kHz, elegido en la propia SL 4** (su interruptor SAMPLE RATE, en la parte
  trasera): el driver la sigue (la SL 4 no tiene 44.1 kHz y ningún ordenador puede cambiarla).
* ✅ **Motor de audio de baja latencia, compartido con los drivers de la SL 2 y la SL 3** (en la
  SL 4 mide 8.9 ms de ida y vuelta DVS con un búfer de 64 muestras a 48 kHz, y 7.2 ms a 96 kHz).
* ✅ **Volumen y silencio de salida** desde la barra de menús y las teclas de volumen, y por canal en
  Configuración de Audio MIDI.

### Instalar

1. [**Descarga `Rane-SL4-Installer-macOS-Universal.zip`**][zip] y descomprímelo.
2. Abre la carpeta **`Español`**, dentro de **`Rane-SL4-Installer`**, y haz doble clic en
   **`Instalar.command`** (o abre **`RaneSL4-macOS-Universal.pkg`**, en la carpeta de arriba: ambos
   instalan exactamente lo mismo).
3. La primera vez, macOS lo bloquea, como cualquier descarga no firmada por Apple. Cierra el aviso
   sin trasladar el archivo a la Papelera, abre Ajustes del Sistema → Privacidad y seguridad, baja y
   pulsa **Abrir igualmente**. macOS puede pedirte la contraseña o Touch ID, y después pregunta otra
   vez: pulsa de nuevo **Abrir igualmente**. (En macOS 12 a 14, haz clic derecho en el archivo y
   elige **Abrir**, y otra vez **Abrir**.)
4. Apruébalo cuando macOS lo pida (con la contraseña de tu Mac o con Touch ID).
5. **¡Listo!** El motor de audio (coreaudiod) se reinicia solo. No hace falta reiniciar el Mac,
   salvo en un Mac Intel que tuviera cargado el driver original de Rane. Conecta tu Rane SL 4 por
   USB A o USB B.

Si el driver original de Rane está instalado, el instalador lo quita: este driver lo sustituye.

### Cómo funciona el driver en el día a día

* Descarga e instala Serato DJ Pro 2.5.5. Conecta tu Rane SL 4 por USB y abre **Serato DJ Pro
  2.5.5**: detectará la tarjeta al instante y activará los modos `ABS` / `REL` / `INT` y `THRU`. En
  un Mac con M1 o posterior, si es la primera vez que abres una app Intel como Serato DJ Pro 2.5.5,
  macOS te ofrecerá instalar Rosetta 2 si aún no lo tenías instalado.
* **Canales de Audio (10 Entradas / 10 Salidas a 24-bit / 48 o 96 kHz):**
  * Canales 1 y 2: Deck 1
  * Canales 3 y 4: Deck 2
  * Canales 5 y 6: Deck 3
  * Canales 7 y 8: Deck 4
  * Canales 9 y 10: Aux (Entrada / Salida Auxiliar)
* **Frecuencia de muestreo:** para cambiarla, cambia el interruptor SAMPLE RATE en la SL 4. No se
  puede cambiar desde Configuración de Audio MIDI ni desde la app. Si Serato DJ Pro 2.5.5 está
  abierto al cambiarla, debería seguir el cambio y mostrar su aviso de frecuencia de muestreo; si no
  lo hace, reinícialo.
* **La app SL 4 Control Panel** (en Aplicaciones) activa o desactiva **Thru** en cada plato (Decks
  1-4; Aux no tiene Thru) y ajusta el volumen de salida, y muestra la frecuencia de muestreo de la
  SL 4, el puerto USB de la SL 4 al que está conectado este Mac y medidores de nivel. La SL 4 no
  informa de la posición de sus selectores **PHONO / CD**, así que no se muestran: revísalos en la
  propia SL 4.
* **Volumen de salida:** la SL 4 no tiene control de volumen propio, así que lo aporta el driver.
  Afecta a todo lo que suena por la SL 4, **incluidos los platos de Serato**, y macOS lo recuerda:
  si suenan bajos, revisa el volumen de la SL 4.
* **Conexión en caliente:** puedes enchufar y desenchufar la Rane SL 4 por USB en cualquier momento.
* **En un Mac antiguo con USB 2 solamente** (como un MacBook Air de 2010), el trabajo pesado de
  fondo puede causar cortes breves en la entrada, que Serato en `REL` oye como un corte y un pequeño
  desfase. Cierra las demás apps mientras pinchas.

### Los comandos de la carpeta

En `Español`:

* **`Instalar.command`** instala el driver CoreAudio, la librería `SL4Api.framework` para Serato DJ
  Pro 2.5.5, la app SL 4 Control Panel y las utilidades `sl4panel`, `sl4dump` y `sl4flash`;
  **`Desinstalar.command`** lo elimina todo. macOS guarda los ajustes del driver (el volumen, el
  margen de seguridad de entrada y los decks de Serato), así que una instalación posterior empieza
  con ellos.
* **`Panel-de-Control.command`** abre la app SL 4 Control Panel.
* **`Pruebas.command`** es para la sección siguiente.

En la carpeta de arriba están los mismos comandos en inglés, **`Diagnostic-Capture.command`** (solo
en inglés, también para la sección siguiente) y **`tools`**, con lo que usan los comandos y las
herramientas de firmware. El firmware de Rane no se incluye.

### Ayudar a probarlo, o informar de un problema

Puedes ayudar ejecutando el kit de pruebas con tu SL 4. Nunca pruebes antes de una actuación.
[Cómo probarlo, y qué averigua cada paso][testing] (en inglés).

1. Instala el driver y conecta la SL 4. Mantén bajos el master, la cabina y los auriculares del
   mezclador.
2. Haz doble clic en **`Pruebas.command`**. Comprueba el driver por sí solo y después te hace unas
   preguntas cortas.
3. Al final aparece en tu Escritorio un zip con los resultados. Abre un issue nuevo con el
   formulario ["SL 4 test report"][report], adjunta el zip y envíalo.

**`Diagnostic-Capture.command`** es para cuando algo falla: sin preguntas, un archivo de texto en el
Escritorio para adjuntar a un ["Bug report"][report]. También funciona antes de instalar.

Ejecuta uno de los dos, no ambos: el zip del kit de pruebas ya incluye el diagnóstico. Ninguno de
los dos guarda nombres, números de serie ni archivos personales.

Para trabajar en el código: [CONTRIBUTING.md][contributing] (en inglés).

---

### 🙌 Créditos y Licencia / Credits & License

* **Idea original, puente Serato (`SL4Api.framework`), utilidad `sl4panel` e instalador macOS
  Universal:** **pepelee (PPLEE)** — Instagram: [@pepeleedj][pepelee]
* **Motor de audio de baja latencia (del driver de la SL 2), controles de volumen/mute,
  `SL 4 Control Panel.app`, herramientas de firmware, pruebas de hardware y documentación del
  protocolo:** **Ben XO** — GitHub: [@ben-xo][benxo-github] · Instagram: [@benxo][benxo]
* **Colaboradores y testers / Contributors and testers:** [CREDITS.md][credits]
* **Licencia:** [GPL-3.0-or-later][license].
* *Disclaimer:* Proyecto independiente no afiliado con Rane ni Serato. "Rane", "SL 4" y "Serato" son
  marcas registradas de sus respectivos propietarios.

[sl2]: https://github.com/pepeleedj/Rane-SL2-Macos-ARM-Driver
[sl3]: https://github.com/pepeleedj/Rane-SL3-Macos-ARM-Driver
[sixty]: https://github.com/ben-xo/Rane-SL2-SL3-SL4-Sixty-macOS-ARM-Driver
[pepelee]: https://www.instagram.com/pepeleedj/
[benxo-github]: https://github.com/ben-xo
[benxo]: https://www.instagram.com/benxo/
[zip]: https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/releases/latest/download/Rane-SL4-Installer-macOS-Universal.zip
[releases]: https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/releases
[es]: #-español-instrucciones-en-español
[engine]: https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/blob/main/docs/SL4-AUDIO-ENGINE.md
[report]: https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/issues/new/choose
[testing]: https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/blob/main/docs/COMMUNITY-TESTING.md
[contributing]: https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/blob/main/CONTRIBUTING.md
[credits]: https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/blob/main/CREDITS.md
[license]: https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/blob/main/LICENSE
