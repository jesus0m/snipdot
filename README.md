<p align="center">
  <img src="docs/icon.png" width="128" alt="Snipdot icon">
</p>

<h1 align="center">Snipdot</h1>

<p align="center">
  <b>A free, open-source screenshot & annotation tool for macOS — built with Liquid Glass.</b><br>
  Capture, mark up and share in seconds. No accounts, no subscriptions, no tracking.
</p>

<p align="center">
  <a href="https://github.com/jesus0m/snipdot/releases/latest/download/Snipdot.dmg"><b>⬇︎ Download the latest .dmg</b></a>
  ·
  <a href="https://snipdot.olivathedev.com">Website</a>
  ·
  <a href="#español">Español</a>
</p>

<p align="center">
  <a href="https://ko-fi.com/olivathedev"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Support me on Ko-fi"></a>
</p>

<p align="center">
  <img src="docs/screenshots/editor.png" width="860" alt="The Snipdot editor with an arrow, a rectangle, numbered steps and the blur brush">
</p>

---

## Features

- **Area capture** with a frozen-screen overlay, pixel loupe and live size readout
- **Click any window** to capture just that window (transparent rounded corners, no clutter)
- **Full-screen capture** of the display under your cursor
- **Text capture (OCR)** — select an area, its text lands on your clipboard (on-device Vision). QR codes are decoded too
- **Floating preview** after each capture (copy, save, edit, pin or drag it anywhere — like the paid apps)
- **Capture previous area** again with one shortcut, and an **eyedropper** that copies any pixel's hex color
- **Recent captures** history in the menu bar
- **Pin to screen** — float any capture above all windows (scroll to resize, right-click for opacity)
- **Editor** with a Liquid Glass toolbar:
  - Arrows (tapered, good-looking), lines, rectangles, ellipses, freehand pen
  - Highlighter, text, numbered step badges, **spotlight** and crop
  - **Redact**: blur, pixelate or black-out an area, or paint it with the **blur brush**
  - Click any annotation to move it, drag its handles to resize, change its colour or width
  - Hold **⇧** to snap angles / draw squares, arrow keys to nudge
  - Unlimited undo / redo
  - Optional gradient **background** for beautiful shareable screenshots
  - **Mockup frames**: wrap a capture in a macOS window, a browser window (with your own address) or a phone, light or dark (press **F** to cycle)
- **Global shortcuts you can reassign** (Carbon hot keys — no Accessibility permission needed)
- Copy, save (PNG/JPEG with correct Retina DPI), *Save As…*, or drag the thumbnail into any app
- Menu-bar app, tiny and native (Swift + SwiftUI + ScreenCaptureKit). English & Spanish.

## Screenshots

<table>
  <tr>
    <td width="68%"><img src="docs/screenshots/frame-browser.png" alt="A capture exported inside a browser frame"></td>
    <td><img src="docs/screenshots/settings.png" alt="Snipdot settings: shortcuts and what happens after a capture"></td>
  </tr>
  <tr>
    <td align="center"><sub>Mockup frames: window, browser or phone (press <b>F</b> in the editor)</sub></td>
    <td align="center"><sub>Shortcuts you can change, and what happens after each capture</sub></td>
  </tr>
</table>

## Default shortcuts

| Action | Shortcut |
| --- | --- |
| Capture area / window | `⇧⌘2` |
| Capture screen | `⇧⌘1` |
| Capture text (OCR) | `⇧⌘7` |
| Capture & pin | — (set it in Settings) |
| Capture previous area | — (set it in Settings) |
| Pick color | — (set it in Settings) |
| Reopen last capture | — (set it in Settings) |

### In the editor

| Key | Tool | | Key | Action |
| --- | --- | --- | --- | --- |
| `V` | Select & move | | `⌘C` | Copy |
| `A` | Arrow | | `⌘S` | Save to folder |
| `L` | Line | | `⇧⌘S` | Save As… |
| `R` | Rectangle | | `⌘P` | Pin |
| `O` | Ellipse | | `⌘Z` / `⇧⌘Z` | Undo / Redo |
| `P` | Pen | | `⌫` | Delete selection |
| `H` | Highlighter | | `←↑→↓` | Nudge (⇧ = 10 pt) |
| `T` | Text | | `↩` | Apply crop |
| `N` | Step counter | | `Esc` | Deselect / close |
| `S` | Spotlight | | | |
| `B` | Blur area | | | |
| `U` | Blur brush | | | |
| `C` | Crop | | | |

## Install

1. Download `Snipdot-x.y.z.dmg` from [Releases](https://github.com/jesus0m/snipdot/releases/latest) and drag **Snipdot** into **Applications**.
2. Snipdot isn't notarized by Apple (it's a free project without a paid developer account), so the first time macOS will block it. Either:
   - open **System Settings → Privacy & Security** and click **Open Anyway**, or
   - run `xattr -dr com.apple.quarantine /Applications/Snipdot.app`
3. Grant **Screen & System Audio Recording** permission when asked, then relaunch.

**Updates** are built in: Snipdot checks GitHub once a day and can install the new version and relaunch with one click (*menu → Check for Updates…*). Releases are signed with the same certificate every time, so the screen-recording permission is kept.

Requires **macOS 26 Tahoe or later** (Apple Silicon and Intel).

## Build from source

```bash
git clone https://github.com/jesus0m/snipdot.git
cd snipdot
./scripts/build.sh          # → dist/Snipdot.app and dist/Snipdot-x.y.z.dmg
```

Needs Xcode 26+. Set `SIGN_IDENTITY="<your certificate>"` to sign with a stable identity (keeps the screen permission across rebuilds), or `ARCHS=arm64` for a faster local build. `swift build` alone compiles the executable for quick iteration.

## Privacy

Everything happens on your Mac. No analytics, no accounts. The only network request is the update check against GitHub Releases (once a day, can be turned off in Settings). Your last 20 captures are kept locally in `~/Library/Application Support/Snipdot/History` (clear them from the menu).

## Contributing

Issues and pull requests are welcome. The code is small and organised by feature in `Sources/Snipdot/`:
`ScreenCapturer` (ScreenCaptureKit), `SelectionOverlay` (area/window picker), `EditorModel` + `Annotation` + `AnnotationCanvas` (editor), `HotKeys` (global shortcuts), `SettingsView`.

## Support

Snipdot is and will stay free. If it saves you time, you can [buy me a coffee on Ko-fi](https://ko-fi.com/olivathedev) ☕️

## License

[MIT](LICENSE)

---

## Español

**Snipdot** es una herramienta de capturas de pantalla para macOS gratuita y de código abierto, con interfaz Liquid Glass.

- Captura de área (con lupa y medidas), de ventana con un clic, de pantalla completa y de texto (OCR)
- Editor con flechas, líneas, rectángulos, elipses, lápiz, resaltador, texto, contadores numerados, pixelado y recorte
- Todo se puede mover, redimensionar y recolorear; deshacer/rehacer ilimitado; fondos degradados para compartir; **marcos** de ventana, navegador o móvil (tecla **F**)
- Vista previa flotante tras cada captura, repetir la última área, cuentagotas de color, historial y lectura de QR
- Desenfocar, pixelar o tapar en negro, pincel de desenfoque y foco (spotlight)
- Fijar capturas flotando sobre todas las ventanas
- Actualizaciones automáticas desde GitHub
- Atajos globales configurables, sin permisos de accesibilidad
- App de barra de menús, nativa y ligera. Sin cuentas ni rastreo.

¿Te ahorra tiempo? [Invítame a un café en Ko-fi](https://ko-fi.com/olivathedev) ☕️

**Instalación:** descarga el `.dmg` desde [Releases](https://github.com/jesus0m/snipdot/releases/latest), arrastra Snipdot a Aplicaciones y, la primera vez, ve a *Ajustes del Sistema → Privacidad y seguridad → Abrir igualmente* (la app no está notarizada). Luego concede el permiso de *Grabación de pantalla* y reinicia la app.
