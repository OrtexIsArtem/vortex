# Contracts

## Provides
- `AgentsModule`: id `agents`; not registered yet.

## Uses
- VortexCore: `UtilityModule`.

## Inside
- Sources/AgentsBridge.swift is what its two halves say to each other: `ChatEvent`s of chats one way, an answer as two numbers the other.
- The bridge, Sources/Bridge, knows nothing of cards; the feature knows nothing of hooks, sockets or commands.
