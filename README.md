# Grammar Glow

> A free, privacy-first grammar checker GUI for Windows, built with Flutter.

Grammar Glow is a polished desktop template for checking and correcting English text without sending it to a cloud service. It includes a working local rule engine, a friendly Material 3 interface, Windows system-tray support, and a global shortcut that can check selected text from other applications.

Use it as a free learning project, a starter UI for your own writing assistant, or the foundation for a more advanced checker powered by an optional offline language model.

## Why Grammar Glow?

- **Free desktop GUI** — a ready-to-customize Flutter interface with no subscription screen or paid API requirement.
- **Private by default** — the included checker runs locally and does not upload the user's writing.
- **Works immediately** — the built-in rule engine requires no model download, account, API key, or internet connection.
- **Easy to extend** — keep the lightweight rules or connect an offline model when deeper rewriting is needed.
- **Windows-friendly** — includes a notification-area icon and a system-wide selection workflow.

## Features included today

### Writing interface

- Clean yellow, black, and warm-white Material 3 desktop design
- Responsive editor and suggestions panel
- Live word count
- Debounced checking while the user types
- Clear-text action and live checking status
- Individual suggestion cards with the original and replacement text
- One-click **Apply all fixes**
- Empty, checking, paused, and external-selection UI states

### Local grammar engine

The current engine is deterministic Dart code and works completely offline. It detects a useful starter set of issues, including:

- sentence capitalization and lowercase `i`
- common missing apostrophes such as `dont`, `cant`, `wont`, and `im`
- common misspellings such as `teh`, `recieve`, and `alot`
- repeated words
- duplicated spaces
- spaces before punctuation
- missing spaces after punctuation
- phrases such as `could of`, `should of`, and `would of`

Issues are classified as grammar, spelling, style, or punctuation. Corrections can be applied individually or safely from the end of the text with multiple cleanup passes.

### Preferences and desktop integration

- Enable or pause grammar checking
- Optional automatic correction
- Preferences saved locally with `shared_preferences`
- Closing the main window hides the app in the Windows notification area
- Tray actions to open, pause/resume, or quit the app
- Global **Ctrl + Alt + G** shortcut
- Check text selected in Word, Telegram, a browser, or another Windows application
- Send corrected text back to the original application

Grammar Glow only captures text after the user explicitly selects it and presses the shortcut. It is not a keylogger and does not continuously read typing from other applications.

## Optional offline AI ideas

The bundled rule engine is intentionally small, fast, and transparent. A developer can add an optional local model without changing the main UI. Good extensions include:

- sentence rewrites with formal, friendly, concise, or academic tones
- context-aware grammar and word-choice suggestions
- explanations that teach why a correction is recommended
- local translation and multilingual checking
- paragraph summaries and readability feedback
- a compare view that lets the user accept only selected AI changes
- custom dictionaries for names, technical terms, and organizations

An offline provider can be implemented behind a simple service interface and connected to a local runtime such as Ollama, `llama.cpp`, ONNX Runtime, or another on-device inference engine. Keep the existing `GrammarEngine` as the instant fallback when no model is installed.

A practical provider contract could look like this:

```dart
abstract interface class WritingProvider {
  Future<List<GrammarIssue>> check(String text);
  Future<String> rewrite(String text, {required String tone});
  Future<bool> isAvailable();
}
```

Recommended behavior for an AI extension:

1. Run the built-in rules immediately.
2. Run the local model only when it is installed and enabled.
3. Clearly label model-generated suggestions.
4. Never replace text automatically unless the user enables that option.
5. Keep all processing on the device unless a cloud provider is explicitly configured.

## Project structure

```text
grammar_glow/
├── lib/
│   ├── main.dart                 # App theme, editor UI, settings, tray, and shortcut flow
│   └── grammar_engine.dart       # Offline rules, issue model, and correction logic
├── test/
│   └── grammar_engine_test.dart  # Unit tests for detection and multi-fix behavior
├── windows/
│   ├── runner/
│   │   ├── flutter_window.cpp    # Global hotkey, selection capture, and paste-back bridge
│   │   ├── flutter_window.h      # Native Windows bridge declarations
│   │   ├── main.cpp              # Windows application entry point
│   │   └── resources/
│   │       └── app_icon.ico      # Window and notification-area icon
│   ├── flutter/                  # Generated Flutter Windows plugin integration
│   └── CMakeLists.txt            # Windows runner build configuration
├── pubspec.yaml                  # Package metadata, dependencies, and assets
├── analysis_options.yaml         # Dart analyzer and lint rules
└── README.md
```

The `.dart_tool/` and `build/` directories are generated locally and should not be committed or edited by hand.

## Requirements

- Windows 10 or Windows 11
- Flutter SDK with a Dart version compatible with `pubspec.yaml`
- Windows desktop development enabled in Flutter
- Visual Studio with the **Desktop development with C++** workload

Check the toolchain:

```powershell
flutter doctor
flutter config --enable-windows-desktop
```

## Run locally

Clone or download the project, open PowerShell in its root directory, and run:

```powershell
flutter pub get
flutter run -d windows
```

Try the included sample text or paste your own writing into the editor. To check text in another app:

1. Keep Grammar Glow running or hidden in the notification area.
2. Select editable text in the other application.
3. Press **Ctrl + Alt + G**.
4. Review or apply the suggestions.
5. Choose **Fix & replace selected text**.

## Test and analyze

```powershell
flutter analyze
flutter test
```

The unit tests cover issue detection, clean text, and applying multiple fixes without corrupting character positions.

## Build a Windows release

```powershell
flutter build windows --release
```

The generated application is located at:

```text
build/windows/x64/runner/Release/grammar_glow.exe
```

When distributing the program, package the entire `Release` directory. The executable depends on the DLLs and `data` folder beside it.

## Customize the template

- Change the colors and theme constants near the top of `lib/main.dart`.
- Add or edit regular-expression rules in `lib/grammar_engine.dart`.
- Add a test for every new correction in `test/grammar_engine_test.dart`.
- Replace `windows/runner/resources/app_icon.ico` with your own icon.
- Introduce a provider/service folder when adding an offline model.
- Add history, custom dictionaries, export, keyboard-shortcut settings, or multilingual modes as the app grows.

## Known limitations

- The included rules are a starter checker, not a full natural-language model.
- The global shortcut and paste-back bridge are implemented for Windows.
- Clipboard-based replacement depends on the target application accepting standard copy and paste shortcuts.
- Some protected or elevated applications may block simulated input.
- Automatic correction should be used carefully because deterministic rules cannot understand every context.

## Contributing

Ideas, fixes, new rules, tests, UI improvements, and offline-model adapters are welcome. Keep changes privacy-friendly, document new dependencies, and include tests for grammar rules whenever possible.

## Support the creator ☕

Grammar Glow is shared as a free template. If it saves you time or helps you build something fun, you can buy me a coffee—hahaha.

Visit **[Serey's portfolio](https://serey-portfolio.pages.dev/)** and use the coffee QR code provided there.

## License

No license file is included in this template yet. Add an appropriate open-source license before publishing or redistributing the project so that permitted uses are clear.
