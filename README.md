<p align="center">
  <img src="docs/icon.png" width="128" alt="Vistazo icon">
</p>

<h1 align="center">Vistazo</h1>

<p align="center">
  <b>A free, open-source screenshot & annotation tool for macOS — built with Liquid Glass.</b><br>
  Capture, mark up and share in seconds. No accounts, no subscriptions, no tracking.
</p>

<p align="center">
  <a href="https://github.com/jesus0m/vistazo/releases/latest"><b>⬇︎ Download the latest .dmg</b></a>
  ·
  <a href="#español">Español</a>
</p>

---

## Features

- **Area capture** with a frozen-screen overlay, pixel loupe and live size readout
- **Click any window** to capture just that window (transparent rounded corners, no clutter)
- **Full-screen capture** of the display under your cursor
- **Text capture (OCR)** — select an area, its text lands on your clipboard (on-device Vision)
- **Pin to screen** — float any capture above all windows (scroll to resize, right-click for opacity)
- **Editor** with a Liquid Glass toolbar:
  - Arrows (tapered, good-looking), lines, rectangles, ellipses, freehand pen
  - Highlighter, text, numbered step badges, pixelate (redact) and crop
  - Click any annotation to move it, drag its handles to resize, change its colour or width
  - Hold **⇧** to snap angles / draw squares, arrow keys to nudge
  - Unlimited undo / redo
  - Optional gradient **background** for beautiful shareable screenshots
- **Global shortcuts you can reassign** (Carbon hot keys — no Accessibility permission needed)
- Copy, save (PNG/JPEG with correct Retina DPI), *Save As…*, or drag the thumbnail into any app
- Menu-bar app, tiny and native (Swift + SwiftUI + ScreenCaptureKit). English & Spanish.

## Default shortcuts

| Action | Shortcut |
| --- | --- |
| Capture area / window | `⇧⌘2` |
| Capture screen | `⇧⌘1` |
| Capture text (OCR) | `⇧⌘7` |
| Capture & pin | — (set it in Settings) |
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
| `B` | Pixelate | | | |
| `C` | Crop | | | |

## Install

1. Download `Vistazo-x.y.z.dmg` from [Releases](https://github.com/jesus0m/vistazo/releases/latest) and drag **Vistazo** into **Applications**.
2. Vistazo isn't notarized by Apple (it's a free project without a paid developer account), so the first time macOS will block it. Either:
   - open **System Settings → Privacy & Security** and click **Open Anyway**, or
   - run `xattr -dr com.apple.quarantine /Applications/Vistazo.app`
3. Grant **Screen & System Audio Recording** permission when asked, then relaunch.

> **Updating?** macOS ties the screen-recording permission to the app's signature. After installing a new version, remove the old *Vistazo* entry in *Privacy & Security → Screen & System Audio Recording* and grant it again.

Requires **macOS 26 Tahoe or later** (Apple Silicon and Intel).

## Build from source

```bash
git clone https://github.com/jesus0m/vistazo.git
cd vistazo
./scripts/build.sh          # → dist/Vistazo.app and dist/Vistazo-x.y.z.dmg
```

Needs Xcode 26+. Set `SIGN_IDENTITY="<your certificate>"` to sign with a stable identity (keeps the screen permission across rebuilds), or `ARCHS=arm64` for a faster local build. `swift build` alone compiles the executable for quick iteration.

## Privacy

Everything happens on your Mac. Vistazo makes no network requests, has no analytics and stores only your preferences (in `UserDefaults`).

## Contributing

Issues and pull requests are welcome. The code is small and organised by feature in `Sources/Vistazo/`:
`ScreenCapturer` (ScreenCaptureKit), `SelectionOverlay` (area/window picker), `EditorModel` + `Annotation` + `AnnotationCanvas` (editor), `HotKeys` (global shortcuts), `SettingsView`.

## License

[MIT](LICENSE)

---

## Español

**Vistazo** es una herramienta de capturas de pantalla para macOS gratuita y de código abierto, con interfaz Liquid Glass.

- Captura de área (con lupa y medidas), de ventana con un clic, de pantalla completa y de texto (OCR)
- Editor con flechas, líneas, rectángulos, elipses, lápiz, resaltador, texto, contadores numerados, pixelado y recorte
- Todo se puede mover, redimensionar y recolorear; deshacer/rehacer ilimitado; fondos degradados para compartir
- Fijar capturas flotando sobre todas las ventanas
- Atajos globales configurables, sin permisos de accesibilidad
- App de barra de menús, nativa y ligera. Sin cuentas, sin rastreo, sin red.

**Instalación:** descarga el `.dmg` desde [Releases](https://github.com/jesus0m/vistazo/releases/latest), arrastra Vistazo a Aplicaciones y, la primera vez, ve a *Ajustes del Sistema → Privacidad y seguridad → Abrir igualmente* (la app no está notarizada). Luego concede el permiso de *Grabación de pantalla* y reinicia la app.
