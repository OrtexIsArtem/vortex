# Agents

Docs are in docs/: read docs/README.md, then only the file your change touches (see "Feature docs" in the root CLAUDE.md).
Two halves with plain events between them (Sources/AgentsBridge.swift): the bridge in Sources/Bridge knows nothing of cards, the feature around it nothing of hooks, sockets or commands. Change what they say to each other in both at once.
