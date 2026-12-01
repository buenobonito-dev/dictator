<p align="center">
  <img src="docs/img/icon.png" width="128" alt="Dictator icon: a grumpy cartoon face with a moustache">
</p>

<h1 align="center">Dictator</h1>

<p align="center">
  <b>Hold a key, speak, release — the text appears wherever your cursor is.</b><br>
  Voice dictation for macOS. 100% on-device, free and open source.
</p>

<p align="center">
  <a href="#english">English</a> · <a href="#español">Español</a> · <a href="#support-the-project">☕ Buy me a coffee</a>
</p>

<!-- TODO: replace with a real GIF (e.g. docs/img/demo.gif, ~800 px wide) -->
<p align="center">
  <img src="docs/img/demo-placeholder.svg" width="720" alt="Demo: a GIF of dictating into an app will go here">
</p>

---

## English

**Dictator** — the grumpy little tyrant who takes your dictation — is a free, open-source, fully local voice dictation app for macOS, in the spirit of *Superwhisper*. Hold a key, speak, release: Whisper transcribes your voice **on your Mac** and pastes the text wherever your cursor is.

While you record, a small grumpy face with a moustache floats at the bottom of the screen. **The moustache grows with your voice** — and if you keep talking for a long time, it turns red, starts sweating and eventually steams from the ears.

### Features

- **One key** (right ⌘ by default): *hold* to talk, *tap* for hands-free (tap again to finish), *Esc* to cancel. Using the key for a shortcut (⌘C, ⌘Tab…) cancels automatically.
- **Local transcription** with [WhisperKit](https://github.com/argmaxinc/WhisperKit) and Whisper *large-v3-turbo* on the Neural Engine, or with **Parakeet Ultra** via [FluidAudio](https://github.com/FluidInference/FluidAudio): about 10× faster, 25 European languages. Models are downloaded once and can be deleted from the app.
- Fixed or automatic **language**, style prompt, **custom vocabulary** and **automatic replacements**.
- **Fast:** it transcribes while you speak, at every natural pause, so the text is usually ready the moment you release the key.
- **Pastes and restores your clipboard**; optional Enter after pasting.
- Searchable **history** with stats.
- **AI modes:** before pasting, an AI can rewrite your dictation as an email, a chat message, notes, natural English, or with your own instructions. Use Claude (Anthropic API key) or any OpenAI-compatible server — including **Ollama or LM Studio running on your Mac**, so nothing leaves it. Modes can switch automatically per app and can use context (the app and your selected text).
- **Translate to English** (Whisper Small/Base), **transcribe audio and video files** (drag them onto History), **replay and re-transcribe** past dictations, and **mute your Mac's audio while recording**.
- Menu bar icon, optional Dock icon, launch at login. The microphone is **only open while recording**.

The app is in **English and Spanish** and follows your Mac's language. Want it in yours? Add `Resources/<language>.lproj/Localizable.strings` (copy the English one) and open a pull request.

<p align="center">
  <img src="docs/img/recorder-frames.png" width="720" alt="The dictator's face: idle, talking, shouting, sweating, steaming and transcribing">
</p>

<p align="center">
  <img src="docs/img/settings.png" width="600" alt="Dictator settings: shortcut, behavior and usage stats">
</p>

### Install

1. Download the latest `Dictator-x.y.z.dmg` from [Releases](../../releases) and drag **Dictator** into **Applications**.
2. **First launch:** if the build is not notarized, macOS will block it. **Right-click Dictator → Open → Open** (on macOS 15+: try to open it once, then go to *System Settings → Privacy & Security* and click **Open Anyway**).
3. Grant the permissions and wait for the model download (~630 MB). The first load compiles the model for the Neural Engine and can take a couple of minutes.

**Requirements:** macOS 14 Sonoma or later, Apple Silicon Mac.

### Permissions

- **Microphone** — to hear you, only while recording.
- **Input Monitoring** — to detect the dictation key in any app (listen-only; keystrokes are not recorded).
- **Accessibility** — to paste with ⌘V. Without it, the text is left on the clipboard.

### Privacy

Everything runs **on your Mac**. No accounts, no servers, no analytics. **Exception:** AI modes send the dictated text (and, if enabled, the context) to the AI service you choose — unless it's a local server like Ollama. Normal mode sends nothing. The only network access is the one-time model download from Hugging Face. Data lives in `~/Library/Application Support/io.github.dictator.Dictator/`.

### Build from source

Xcode Command Line Tools are enough:

```bash
./scripts/build-app.sh && open build/Dictator.app
```

Releases are built by GitHub Actions (`.github/workflows/release.yml`); Developer ID signing and notarization are optional and enabled through repository secrets.

### A note on the name

*Dictator* is a pun: it's the app you **dictate** to. Its mascot is a caricature of the pompous, short-tempered tyrant — the kind of figure comedians have been mocking since Chaplin's *The Great Dictator* — who gets angrier the longer you talk. It is a joke **at the expense of** dictators, not a tribute to any of them. It doesn't represent any real person, and this project rejects every form of authoritarianism, hatred and discrimination. If the character offends you, that was never the intention; please open an issue and tell us.

### Support the project

Dictator is free. If it saves you time, you can [☕ buy me a coffee](https://example.com/TODO-donation-link) <!-- TODO: your link -->. Donations are voluntary and unlock nothing — every feature is for everyone.

### License

[MIT](LICENSE). Uses WhisperKit (MIT), OpenAI Whisper models (MIT), FluidAudio (Apache 2.0) and the [Parakeet Ultra](https://huggingface.co/moondream/parakeet-ultra) model (CC BY 4.0, based on NVIDIA Parakeet TDT 0.6B v3).

---

## Español

Dictator es un clon libre de las apps de dictado tipo *Superwhisper*: mantienes una tecla, hablas y, al soltarla, Whisper transcribe tu voz **en tu propio Mac** y la pega en la app que estés usando (correo, Slack, Notas, tu editor, un chat con una IA…).

Mientras grabas, en la parte inferior de la pantalla aparece la cara del dictador: **el bigote crece con tu voz**. Y si hablas mucho rato seguido, se va poniendo rojo, empieza a sudar y acaba echando humo por las orejas.

<p align="center">
  <img src="docs/img/recorder-frames.png" width="720" alt="La cara del dictador: quieta, hablando, gritando, sudando, echando humo y transcribiendo">
</p>

### Funciones

- **Una tecla para todo** (por defecto ⌘ derecho):
  - *Mantener* → graba mientras la mantienes; al soltar, pega.
  - *Toque corto* → manos libres; otro toque termina.
  - *Esc* → cancela. Si usas la tecla para un atajo (⌘C, ⌘Tab…), la grabación se cancela sola.
- **Transcripción local** con [WhisperKit](https://github.com/argmaxinc/WhisperKit) y Whisper *large-v3-turbo* en el Neural Engine, o con **Parakeet Ultra** vía [FluidAudio](https://github.com/FluidInference/FluidAudio): unas 10 veces más rápido, 25 idiomas europeos. Los modelos se descargan una vez y se pueden borrar desde la app.
- **Idioma fijo o automático**, frase de estilo, **vocabulario propio** (nombres, marcas, jerga) y **reemplazos automáticos** («cloud code» → «Claude Code»).
- **Rápido:** transcribe mientras hablas, en cada pausa natural, así que al soltar la tecla el texto suele estar ya listo.
- **Pega y restaura tu portapapeles**. Opción de pulsar Enter tras pegar (ideal para chats).
- **Historial** buscable con estadísticas: palabras dictadas y tiempo ahorrado frente a teclear.
- **Modos con IA:** antes de pegar, una IA puede reescribir el dictado como correo, mensaje, notas, inglés natural o con tus propias instrucciones. Funciona con Claude (clave de API de Anthropic) o con cualquier servidor compatible con OpenAI, incluidos **Ollama o LM Studio en tu propio Mac**, para que nada salga de él. Los modos pueden cambiar solos según la app y usar contexto (la app y el texto seleccionado).
- **Traducir al inglés** (Whisper Small/Base), **transcribir archivos de audio y vídeo** (arrástralos al Historial), **volver a escuchar y transcribir** dictados anteriores y **silenciar el audio del Mac mientras grabas**.
- Icono en la barra de menús, Dock opcional, abrir al iniciar sesión.
- Interfaz en **español e inglés**, según el idioma de tu Mac.
- El micrófono **solo se abre mientras grabas**.

| Ajustes | Mini grabador (gritando) |
|---|---|
| <img src="docs/img/settings-es.png" width="480" alt="Ajustes de Dictator: atajo, comportamiento y estadísticas"> | <img src="docs/img/recorder.png" width="120" alt="La cara del dictador con el bigote crecido"> |

> Para regenerar estas capturas: `build/Dictator.app/Contents/MacOS/Dictator --snapshot docs/img/capturas` (cuidado: incluye tu historial real).

### Instalación

1. Descarga el último `Dictator-x.y.z.dmg` de [Releases](../../releases).
2. Abre el `.dmg` y arrastra **Dictator** a **Aplicaciones**.
3. **Primera apertura:** si la versión no está notarizada por Apple, macOS dirá que no puede comprobar el desarrollador. Haz **clic derecho sobre Dictator → Abrir → Abrir**. (En macOS 15 o posterior: intenta abrirla una vez, luego ve a *Ajustes del Sistema → Privacidad y seguridad* y pulsa **Abrir igualmente**.)
4. Dictator te guiará para conceder los permisos y descargará el modelo (≈ 630 MB). La primera carga prepara el modelo para el Neural Engine y puede tardar un par de minutos; las siguientes son casi instantáneas.

**Requisitos:** macOS 14 Sonoma o posterior y un Mac con Apple Silicon (M1 o superior).

### Permisos

| Permiso | Para qué |
|---|---|
| **Micrófono** | Oír tu voz. Solo mientras grabas. |
| **Monitorización de entrada** | Detectar tu tecla de dictado en cualquier app (solo escucha; no registra lo que tecleas). |
| **Accesibilidad** | Pegar el texto con ⌘V. Sin este permiso, el texto queda copiado y lo pegas tú. |

La sección **Permisos** de la app comprueba cada uno y abre su panel en *Ajustes del Sistema*.

> Si tras actualizar la app un permiso deja de funcionar, quita Dictator de la lista con «−», vuelve a añadirlo y reinicia la app. macOS asocia los permisos a la firma del ejecutable.

### Privacidad

- Todo se procesa **en tu Mac**. Tu voz y tus textos nunca salen del ordenador.
- **Excepción:** los modos con IA envían el texto dictado (y el contexto, si lo activas) al servicio de IA que elijas, salvo que sea un servidor local como Ollama. El modo Normal no envía nada. Las claves de API se guardan en el Llavero.
- Sin cuentas, sin servidores, sin analíticas ni telemetría.
- La única conexión a internet es la **descarga del modelo** desde Hugging Face ([argmaxinc/whisperkit-coreml](https://huggingface.co/argmaxinc/whisperkit-coreml)).
- Datos guardados en `~/Library/Application Support/io.github.dictator.Dictator/` (ajustes, historial y modelos). Puedes borrar el historial desde la app o eliminar esa carpeta.

### Compilar desde el código

Basta con las *Command Line Tools* de Xcode (`xcode-select --install`); no hace falta Xcode completo.

```bash
git clone https://github.com/buenobonito-dev/dictator.git
cd dictator
./scripts/build-app.sh        # crea build/Dictator.app
./scripts/make-dmg.sh         # opcional: crea build/Dictator-<versión>.dmg
open build/Dictator.app
```

Prueba de transcripción sin interfaz:

```bash
build/Dictator.app/Contents/MacOS/Dictator --transcribe audio.wav --language es
```

Notas para desarrollar:

- Cada compilación firmada «ad hoc» cambia la firma, y macOS vuelve a pedir los permisos. Para evitarlo, crea una vez un certificado local llamado **Dictator Local Signing** (Acceso a Llaveros → Asistente para certificados → Crear un certificado → tipo «Firma de código»). `build-app.sh` lo usa automáticamente y los permisos se conservan entre compilaciones.
- Los enlaces del repositorio y de donaciones están en un solo sitio: [`Sources/Dictator/AppInfo.swift`](Sources/Dictator/AppInfo.swift).

#### Publicar una versión

El workflow [`.github/workflows/release.yml`](.github/workflows/release.yml) compila la app y adjunta el `.dmg` a cada *release* de GitHub (crea una release con un tag tipo `v1.0.0`). La firma con *Developer ID* y la notarización son opcionales: se activan añadiendo los *secrets* descritos al principio del workflow. Sin ellos, la app funciona igual, pero los usuarios tendrán que abrirla con clic derecho → Abrir la primera vez.

### Estructura

```
Sources/Dictator/
  main.swift            arranque, ventana de ajustes, modo --transcribe
  Dictator.swift        lógica: tecla → grabar → transcribir → pegar
  HotkeyMonitor.swift   CGEventTap (solo escucha)
  Recorder.swift        AVAudioEngine a 16 kHz mono
  Transcriber.swift     WhisperKit: descarga, carga y transcripción
  TextTools.swift       reemplazos, filtro de alucinaciones, pegado
  FaceView.swift        la cara del dictador y el mini grabador
  MenuBar.swift         icono y menú de la barra de menús
  SettingsView.swift    ajustes en SwiftUI
  Settings.swift, History.swift, Permissions.swift, Theme.swift, AppInfo.swift
```

### Contribuir

Se agradecen *issues* y *pull requests*. Si algo no funciona, abre un issue con tu versión de macOS, tu modelo de Mac y lo que ves en *Consola.app* filtrando por «Dictator».

### Sobre el nombre

*Dictator* es un juego de palabras: es la app a la que le **dictas**. Su mascota es una caricatura del tirano pomposo y gruñón —el tipo de personaje del que el humor se ríe desde *El gran dictador* de Chaplin— que se enfada más cuanto más hablas. Es una broma **a costa de** los dictadores, no un homenaje a ninguno. No representa a ninguna persona real, y este proyecto rechaza cualquier forma de autoritarismo, odio o discriminación. Si el personaje te ofende, nunca fue esa la intención: abre un *issue* y cuéntanoslo.

<a id="donaciones"></a>
### ☕ Invítame a un café

Dictator es y será **gratis**. Si te ahorra tiempo y quieres apoyar su desarrollo, puedes invitarme a un café:

<!-- TODO: sustituye por tu enlace (Ko-fi, Buy Me a Coffee, GitHub Sponsors…) -->
**[☕ Invítame a un café](https://example.com/TODO-enlace-de-donaciones)**

Cualquier aportación es voluntaria y no desbloquea nada: todas las funciones son para todo el mundo.

### Licencia

[MIT](LICENSE). Usa WhisperKit (MIT, Argmax) y los modelos Whisper de OpenAI (MIT), FluidAudio (Apache 2.0, FluidInference) y el modelo [Parakeet Ultra](https://huggingface.co/moondream/parakeet-ultra) (CC BY 4.0, basado en NVIDIA Parakeet TDT 0.6B v3).
