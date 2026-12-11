# Stay Awake

Docs are in docs/: read docs/README.md, then only the file your change touches (see "Feature docs" in the root CLAUDE.md).
The modes, the rule and the countdown live in KeepAwakeFeature and are covered by KeepAwakeFeatureTests — change them together. Never run `pmset`, `sudo`, `visudo` or the administrator prompt yourself: tests and QA substitute `SystemClient` and `PowerClient`.
