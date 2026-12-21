# Security requirements

BioKeyStroke is a local-only macOS password typing utility. Do not use development builds with real administrator credentials until reviewed and tested.

- Store each secret in the data-protection Keychain, with device-only accessibility and biometryCurrentSet access control. Never store secrets in preferences, files, logs or clipboard.
- Require fresh Touch ID for every retrieval, reveal, mutation, configuration change and active-profile change. Fail closed if biometrics are unavailable. No password fallback or reusable authentication session.
- No network code, telemetry, update client, cloud sync, third-party packages, clipboard monitoring or screen capture.
- Register only explicit global hotkeys; do not monitor ordinary keyboard input.
- Capture the target before authentication, verify it again before and during typing, abort on focus changes, never submit automatically. Remote applications may obscure the actual focused field; local checks cannot guarantee remote focus.
- Minimize plaintext lifetime; Swift and OS copies cannot be guaranteed to be erased.
- Accessibility permission is required for synthetic input. Verify sandbox compatibility and network isolation before release.
- Test with dummy credentials in Terminal, AnyDesk and Parallels, including cancellation, focus changes, keyboard layouts and secure input.
