# Contracts

## Provides
- `ScreenTextModule`: id `screentext`, a utility (`UtilityModule`): no tab, a button in Home's utilities dock; settings; `setEnabled` starts and stops the feature.
- The catalog's description: one line, details, author; Recommended; keeps nothing; media in Resources/Catalog: a looping preview of a frame copying a build log off a chat, and its still.
- One utility action, `screentext.copy` ("Copy Text", help "Copy text from the screen", `text.viewfinder`): window `.closed`, permission Screen Recording, shortcut `copyScreenText`; it sends `captureRequested`.
- Its own shortcut `Hotkey.copyScreenText`, which the shell records on its page in Settings › Features and listens for, through the utility action.
- Its notch indicator `screentext`, priority `.outcome`, while a message shows: its words as text items.
- `permissionNeeds`: Screen Recording, "Reads the text in a frame you draw on the screen."
- QA mode (debug builds, ScreenTextQA.swift): the command `screentext capture|drag|frame x= y= w= h=|release|cancel|fixture [background=]`, the state section `screentext` and the windows `screentext` (the frozen screen) and `screentext-settings`.

## Uses
- VortexCore: `FeatureModule`, `UtilityAction`, `@Shared(.notchIndicators)`, `@SharedReader(.permissionStatuses)` and `@SharedReader(.appBlocked)`, `permissionPage.open(.screenRecording)` instead of asking macOS, design system.
- VortexPlatform:
  - `ActiveAppClient.frontmost`: the app the text comes from;
  - `ScreenCaptureClient`: the display under the pointer, refused while another frozen screen shows;
  - `ScreenOverlay`: the frozen screen above everything, one at a time (`FrozenScreen`);
  - `ScreenFraming`, `NotchPill`: drawing the frame, and the notch over the frozen screen;
  - `TextRecognitionClient`: `warmUp` as the screen freezes; `readQRCode`, then `recognizeAsWritten`, for the frame;
  - `PasteboardClient.copy`: a copy of the user's own, which Clipboard keeps, concealed for a secret;
  - `PermissionRows`: the Screen Recording row in the settings.
