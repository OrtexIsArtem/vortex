# Data

| What | Where | How long |
| --- | --- | --- |
| What chats say: names, folders, questions, commands, errors, how full they are | Only in memory: never in a file, a log or a macOS notification | Until the chat closes; all of it as the feature stops, can't listen any more, or Vortex quits |
| Settings | DataFolder/agents.json | Until Erase Data |
| Of each limit the last number, when it was read and starts over, and until when the notch has told of it (`fiveHour`, `week`) | The same file | Until the next number, or Erase Data |
| The plugin's files and the socket (contracts.md) | DataFolder/Agents/ | The socket while the feature runs, the files until Erase Data |
| The plugin's bare folder, with nothing in it but a file of zero bytes | DataFolder/Agents/plugin/vortex-notch | From Erase Data on, on purpose: without it chats that were open before Remove print "Plugin directory does not exist" at every answer until they restart. It isn't data, so the catalog doesn't offer Erase Data for it |
| The plugin's entries | Claude Code's own settings and lists, written only by `claude` | Until the feature is removed, or Erase Data |
| The command to run by hand after a removal that failed (`leftovers`) | Memory | Until the feature starts again or Vortex quits |

- The catalog's video and still (Sources/Resources/Catalog) are provisional: drawn from a snapshot of the question's card, until the release records them on a real screen.
