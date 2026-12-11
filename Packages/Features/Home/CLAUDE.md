# Home

Docs are in docs/: read docs/README.md, then only the file your change touches (see "Feature docs" in the root CLAUDE.md).
The layout's rules live in HomeLayout (HomeLayoutTests); the editor, Add to Home and following the shell live in HomeFeature (HomeFeatureTests) — change each with its tests. A press outside the editor, a click or a hold, is told by PressRecognizer (PressRecognizerTests). Where the pointer hits the small controls, and what a click or a hold there does, is pinned by clicks in HomeTargetsTests.
