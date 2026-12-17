<h1 align="center">Rane SL4 macOS ARM Driver (Apple Silicon M1 / M2 / M3 / M4)</h1>

<p align="center">
  <strong>Native User-Space CoreAudio Driver + Serato DJ Pro 2.5.5 Bridge (<code>SL4Api.framework</code>) for Rane SL 4 on Modern Macs</strong><br>
  <em>Original idea & project by <strong>pepelee (PPLEE)</strong> — <a href="https://www.instagram.com/pepeleedj/">@pepeleedj</a> &nbsp;|&nbsp; Ultra-low-latency audio engine & CoreAudio architecture with <strong>Ben XO</strong> (<a href="https://github.com/ben-xo">@ben-xo</a>)</em>
</p>

> **Needs macOS 26 (Tahoe) or later for now.** On macOS 12 to 15, the driver installs but can't play or record audio. We're working on a fix.

> **Por ahora necesita macOS 26 (Tahoe) o posterior.** En macOS 12 a 15, el driver se instala, pero no puede reproducir ni grabar audio. Estamos trabajando en una solución.

<p align="center">
  <a href="https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/releases/latest/download/Rane-SL4-Installer-Mac-M1-M2-M3-M4.zip"><strong>⬇️ DOWNLOAD INSTALLER (.ZIP)</strong></a>
  &nbsp;|&nbsp;
  <a href="https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/releases/latest/download/RaneSL4-macOS-Universal.pkg"><strong>📦 DOWNLOAD .PKG DIRECTLY</strong></a>
  &nbsp;|&nbsp;
  <a href="https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/releases"><strong>📋 ALL RELEASES &amp; CHANGES</strong></a>
  &nbsp;|&nbsp;
  <a href="#-español-instrucciones-en-español"><strong>🇪🇸 LEER EN ESPAÑOL</strong></a>
</p>

> ℹ️ **Tested on one SL 4 so far.** Firmware 1.02, on an Apple Silicon Mac, at 48 and 96 kHz: audio both ways,
> thru, the channel order, the sample rate switch, latency, sleep and replugging, and Serato DJ Pro 2.5.5
> (its decks, thru, all five outputs and timecode control). **Not yet tested:** audio on the box's USB port A
> (it connects and streams there), two computers on ports A and B at once, Intel Macs and firmware updates. If
> you have an SL 4, the test kit in the download (`Test-Kit.command`) checks it in about 80 s: see
> `docs/COMMUNITY-TESTING.md`. Run
> `Diagnostic-Capture.command` for when something's wrong: no questions, one text file on your Desktop to attach to a Bug report.

---

## 🇬🇧 English

### Why does this exist?
When Apple transitioned to **Apple Silicon (M1 / M2 / M3 / M4)** and modern macOS versions, Rane and Serato discontinued support for the flagship **Rane SL 4** dual-USB DVS audio interface because the official Rane driver relied on a legacy Intel Kernel Extension (`SL4.10.9.kext`).

**This project brings the Rane SL 4 to Apple Silicon Macs (M1, M2, M3, M4 — Base, Pro, Max, Ultra) and modern macOS (Monterey, Ventura, Sonoma, Sequoia, and newer):**

* ✅ **Designed for Serato DJ Pro 2.5.5.** Serato DJ Pro 2.5.5 is the last official version to support the SL 4. It unlocks 4-deck DVS `ABS` / `REL` / `INT` modes, `THRU` per deck, and the USB A / USB B port status through a replacement `SL4Api.framework`.
* ✅ **NO SIP Disable Required. No restart needed, except on an Intel Mac that had Rane's original driver loaded.** Runs 100% in user space via Apple's `AudioServerPlugIn` (CoreAudio HAL) and `IOUSBHost` frameworks.
* ✅ **Includes the SL 4 Control Panel app** (in Applications, macOS 12+) and a terminal control utility (`sl4panel`): **Thru** per deck (decks 1–4), level meters, output volume, the sample rate, which USB port (A or B) the Mac is on and whether a computer is on the other, and the firmware version.
* ✅ **Works as a 10-In / 10-Out (24-bit) CoreAudio Soundcard** in **Mixxx, Traktor, Ableton Live, Rekordbox, Logic Pro**, and system-wide macOS audio.
* ✅ **48 kHz or 96 kHz, chosen on the SL 4 itself** (its SAMPLE RATE switch, on the back): the driver follows it (the SL 4 has no 44.1 kHz, and no computer can change its rate). Serato DJ Pro 2.5.5 should follow a change while it runs and show its sample-rate message; if it doesn't, restart it.
* ✅ **Low-latency DVS engine, shared with the Rane SL 2 and SL 3 drivers:** deep-scheduled late-write playback and early-read capture (`docs/SL4-AUDIO-ENGINE.md`). On the SL 4 it measures an 8.9 ms DVS round trip at a 64-frame buffer at 48 kHz, and 7.2 ms at 96 kHz.
* ✅ **Output volume and mute** from the menu bar and the volume keys, and per channel in Audio MIDI Setup (the SL 4 has no volume control of its own, so the driver provides one). It applies to everything the SL 4 plays, **Serato's decks included**, and macOS remembers it: if your decks sound quiet in Serato, check the SL 4's volume.

---

### 🚀 Quick Installation (1-Click)

1. [**Download `Rane-SL4-Installer-Mac-M1-M2-M3-M4.zip`**](https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/releases/latest/download/Rane-SL4-Installer-Mac-M1-M2-M3-M4.zip) and unzip it on your Mac.
2. Open Terminal and clear macOS Gatekeeper quarantine on the downloaded folder (type `xattr -cr ` with a space at the end, drag the unzipped folder into Terminal, and press **Return**):
   ```bash
   xattr -cr ~/Downloads/Rane-SL4-Installer
   ```
3. Open the **`Rane-SL4-Installer`** folder: `README.txt` says which command to run. Double-click **`Install.command`** (or **`RaneSL4-macOS-Universal.pkg`**). If macOS blocks it, `README.txt` ("IF MACOS BLOCKS IT") has the steps.
4. Approve it when macOS asks (with your Mac's password or Touch ID).
5. **Done!** The audio engine (coreaudiod) restarts by itself. No restart needed, except on an Intel Mac that had Rane's original driver loaded. Plug in your Rane SL 4 via USB A or USB B.

#### Audio channels (10 in / 10 out, 24-bit, 48 / 96 kHz)
* **Channels 1–2:** Deck 1 · **3–4:** Deck 2 · **5–6:** Deck 3 · **7–8:** Deck 4 · **9–10:** Aux

Working on the code: [`CONTRIBUTING.md`](CONTRIBUTING.md).

---

### 🔗 Rane drivers for current Macs

Four separate projects, one per family of Rane hardware: install the one for yours.

| Project | Supports | Status |
|---|---|---|
| [Rane SL 2 driver](https://github.com/pepeleedj/Rane-SL2-Macos-ARM-Driver) | Rane SL 2 | Released |
| [Rane SL 3 driver](https://github.com/pepeleedj/Rane-SL3-Macos-ARM-Driver) | Rane SL 3 | Released |
| [Rane SL 4 driver](https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver) | Rane SL 4 | Released |
| [Rane Sixty-series driver](https://github.com/ben-xo/Rane-SL2-SL3-SL4-Sixty-macOS-ARM-Driver) | Rane Sixty-One, Sixty-Two (and Sixty-Two Z), Sixty-Four, Sixty-Eight | Test builds: working on a Sixty-Four; the other models not yet confirmed |

---
---

## 🇪🇸 Español (Instrucciones en Español)

> ℹ️ **De momento, probado con una SL 4.** Firmware 1.02, en un Mac con Apple Silicon, a 48 y 96 kHz: audio en ambos
> sentidos, thru, el orden de los canales, el interruptor de frecuencia, la latencia, reposo y desconexión, y
> Serato DJ Pro 2.5.5 (sus decks, el thru, las cinco salidas y el control por timecode). **Aún sin probar:** el
> audio por el puerto USB A de la tarjeta (conecta y transmite por él), dos ordenadores a la vez en los
> puertos A y B, Macs Intel y la actualización del firmware. Si tienes una SL 4, el kit de pruebas de la descarga
> (`Español/Pruebas.command`) la comprueba en unos 80 s: mira `docs/COMMUNITY-TESTING.md`.

### ¿Qué es este proyecto?
Con la llegada de los procesadores **Apple Silicon (M1 / M2 / M3 / M4)** y los nuevos sistemas macOS, las míticas tarjetas **Rane SL 4** quedaron sin soporte oficial porque el driver original de Rane dependía de una extensión de kernel antigua (`SL4.10.9.kext`) para procesadores Intel.

* ✅ **Compatible con Serato DJ Pro 2.5.5.** Serato DJ Pro 2.5.5 es la última versión oficial compatible con la SL 4. Activa los 4 platos en modo DVS `ABS` / `REL` / `INT`, `THRU` por plato y el estado de los puertos USB A/B, mediante un `SL4Api.framework` de reemplazo.
* ✅ **SIN desactivar la seguridad del Mac (SIP). No hace falta reiniciar el Mac, salvo en un Mac Intel que tuviera cargado el driver original de Rane.** Todo funciona en espacio de usuario (plugin HAL de CoreAudio `SL4Device.driver` sobre `IOUSBHost`).
* ✅ **Incluye la app SL 4 Control Panel** (en Aplicaciones, macOS 12+) y la utilidad `sl4panel`: **Thru** por plato (1–4), medidores, volumen de salida, frecuencia de muestreo, puerto USB (A o B) y el estado del otro puerto, y la versión del firmware.
* ✅ **Tarjeta de sonido de 10 Entradas y 10 Salidas (24-bit)** en **Ableton Live, Traktor, Mixxx, Rekordbox, Logic Pro** y el audio general de macOS.
* ✅ **48 kHz o 96 kHz, elegido en la propia SL 4** (su interruptor SAMPLE RATE, en la parte trasera): el driver la sigue (la SL 4 no tiene 44.1 kHz y ningún ordenador puede cambiarla). Si Serato DJ Pro 2.5.5 está abierto al cambiarla, debería seguir el cambio y mostrar su aviso de frecuencia de muestreo; si no lo hace, reinícialo.
* ✅ **Motor de audio de baja latencia, compartido con los drivers de la SL 2 y la SL 3** (en la SL 4 mide 8.9 ms de ida y vuelta DVS con un búfer de 64 muestras a 48 kHz, y 7.2 ms a 96 kHz).
* ✅ **Volumen y silencio de salida** desde la barra de menús y las teclas de volumen, y por canal en Configuración de Audio MIDI. Afecta a todo lo que suena por la SL 4, **incluidos los platos de Serato**.

---

### 🚀 Instalación Paso a Paso

1. [**Descarga `Rane-SL4-Installer-Mac-M1-M2-M3-M4.zip`**](https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver/releases/latest/download/Rane-SL4-Installer-Mac-M1-M2-M3-M4.zip) y descomprímelo.
2. Si macOS bloquea los archivos descargados de Internet, abre la app Terminal y escribe: `xattr -cr ` (con un espacio al final), arrastra la carpeta descomprimida dentro de la Terminal y pulsa **Retorno**.
3. Abre la carpeta **`Español`**, dentro de **`Rane-SL4-Installer`**: `LEEME.txt` dice qué comando ejecutar. Haz doble clic en **`Instalar.command`** (o abre **`RaneSL4-macOS-Universal.pkg`**, en la carpeta de arriba), y apruébalo cuando macOS lo pida (con la contraseña de tu Mac o con Touch ID).

#### Canales de Audio (10 Entradas / 10 Salidas a 24-bit, 48 / 96 kHz)
* **Canales 1–2:** Deck 1 · **3–4:** Deck 2 · **5–6:** Deck 3 · **7–8:** Deck 4 · **9–10:** Aux

Para trabajar en el código: [`CONTRIBUTING.md`](CONTRIBUTING.md).

### 🔗 Drivers de Rane para Macs actuales

Cuatro proyectos distintos, uno por familia de equipos Rane: instala el del tuyo.

| Proyecto | Equipos | Estado |
|---|---|---|
| [Driver para Rane SL 2](https://github.com/pepeleedj/Rane-SL2-Macos-ARM-Driver) | Rane SL 2 | Publicado |
| [Driver para Rane SL 3](https://github.com/pepeleedj/Rane-SL3-Macos-ARM-Driver) | Rane SL 3 | Publicado |
| [Driver para Rane SL 4](https://github.com/pepeleedj/Rane-SL4-macOS-ARM-Driver) | Rane SL 4 | Publicado |
| [Driver para la serie Sixty de Rane](https://github.com/ben-xo/Rane-SL2-SL3-SL4-Sixty-macOS-ARM-Driver) | Rane Sixty-One, Sixty-Two (y Sixty-Two Z), Sixty-Four, Sixty-Eight | Versiones de prueba: funcionando en un Sixty-Four; los demás modelos, aún sin confirmar |

---

### 🙌 Créditos y Licencia / Credits & License
* **Idea original, puente Serato (`SL4Api.framework`), utilidad `sl4panel` e instalador macOS Universal:** **pepelee (PPLEE)** — Instagram: [@pepeleedj](https://www.instagram.com/pepeleedj/)
* **Motor de audio de baja latencia (del driver de la SL 2), controles de volumen/mute, `SL 4 Control Panel.app`, herramientas de firmware, pruebas de hardware y documentación del protocolo:** **Ben XO** — GitHub: [@ben-xo](https://github.com/ben-xo)
* **Licencia:** [GPL-3.0-or-later](LICENSE).
* *Disclaimer:* Proyecto independiente no afiliado con Rane ni Serato. "Rane", "SL 4" y "Serato" son marcas registradas de sus respectivos propietarios.
