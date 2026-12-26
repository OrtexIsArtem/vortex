#!/bin/bash
# Vortex goes online only for features you add that say so, and only to the hosts they list: every request goes through
# Platform's InternetClient, which lets a running feature reach the hosts it declares and nothing else. Vortex listens in
# two places, both only on this Mac: Keys' MCP server with its token, and the socket file of Agents, which only this
# user's programs can open (Platform's LocalSocketClient). Commands, which can reach the network too, run only in Keys,
# but for the few of `claude` that Platform's ClaudeCodeClient knows.
#
# A grep reads names, not values: it can't tell a web address held in a variable from a file's, as in
# `Data(contentsOf: url)` or `url.lines`. Review covers those.
set -euo pipefail
cd "$(dirname "$0")/.."

# Lines of Swift matching $1 (after grep's own options, such as -i), comments left out: git's grep is quick, sees files
# not yet added, and works outside a repository, as in a source downloaded as a zip. No rule of git's leaves a file out:
# what .gitignore names, as a folder called build, is compiled all the same. Each name looked for here is used where it
# may be, so a search that finds nothing hasn't searched: it fails the check, as an error does.
search() {
  git grep --no-index --no-color --no-column -nE "$@" -- 'App/*.swift' 'Packages/*.swift' 'Tools/*.swift' \
    ':!*/.build/*' ':!*/.swiftpm/*' | but '^[^:]+:[0-9]+:[[:space:]]*//' || {
    echo "error: the search failed, or found nothing, not even where it may: $*" >&2
    return 1
  }
}

# The lines that don't match $1. None left is an answer; an error isn't.
but() {
  grep -vE "$1" || [ $? -eq 1 ]
}

# Every way to the network: URL loading, TCA's own `\.urlSession` among it (in any case), Network.framework, sockets and
# their streams, host lookups, Bonjour and reachability, web views and link previews, maps and geocoding, a file read
# straight from a web address, and AppleScript's shell.
network='URLRequest|URLProtocol|NSURLConnection|resourceBytes|NWConnection|NWListener|NWBrowser|NWPathMonitor|import[[:space:]]+Network'
network="$network"'|CFSocket|CFStream|CF(Read|Write)Stream|CFHTTP|CFHost|getStreamsToHost'
network="$network"'|(^|[^A-Za-z0-9_.]|Darwin\.|Glibc\.|Foundation\.)(socket|getaddrinfo|gethostbyname)\(|(^|[^A-Za-z0-9_.]|Foundation\.)Host\((name|address):'
network="$network"'|NetService|SCNetworkReachability|WebSocket|AsyncImage|LinkPresentation|LPMetadataProvider|WebKit|WKWebView'
network="$network"'|MapKit|CLGeocoder|contentsOf: *(URL(\.init)?|\.init)\(string:|do shell script'
# By exact path: the internet client, the socket file and Keys' MCP server, each with its test.
allowed='^Packages/(Platform/(Sources/Clients/(InternetClient|LocalSocketClient)|Tests/(InternetClientTests|LocalSocketClientTests))|Features/Secrets/(Sources/MCP/MCPServer|Tests/MCPServerTests))\.swift:'
# AppleScript's shell starts a process, so it may run where processes start, in SystemClient (below): there it runs as
# root after macOS's administrator prompt, the one way an app shows that prompt (Stay Awake's sleep rule).
shell='^Packages/Platform/Sources/Clients/SystemClient\.swift:[0-9]+:.*do shell script'
matches=$({ search "$network" && search -i 'urlsession'; } | but "$allowed" | but "$shell")

if [ -n "$matches" ]; then
  echo "error: network APIs are allowed only in Platform's InternetClient and LocalSocketClient and in Keys' MCP server; a feature goes online through InternetClient:" >&2
  echo "$matches" >&2
  exit 1
fi

# HTTPS only: no exception to App Transport Security.
ats=$(grep -rnE 'NSAppTransportSecurity|NSAllowsArbitraryLoads|NSExceptionDomains' App Config project.yml || [ $? -eq 1 ])
if [ -n "$ats" ]; then
  echo "error: no App Transport Security exceptions: Vortex reaches the internet only by https:" >&2
  echo "$ats" >&2
  exit 1
fi

# A feature that uses the internet client (`\.internetClient`, `InternetClient.self`) declares the hosts it reaches in its
# Sources, outside a comment: the shell shows them and allows only them.
# The features that lines are in; with `Sources/`, only lines from there.
features() { sed -nE "s#^(Packages/Features/[^/]+)/$1.*#\\1#p" | sort -u; }
uses=$(search '[iI]nternetClient' | features '')
declares=$(search 'static (let|var) internetAccess' | features Sources/)
undeclared=$(comm -23 <(echo "$uses") <(echo "$declares"))
if [ -n "$undeclared" ]; then
  echo "error: a feature that uses internetClient declares internetAccess, the hosts it reaches, in its Sources:" >&2
  echo "$undeclared" >&2
  exit 1
fi

# Only the shell lets a feature reach hosts, those it declares: the gate is named only there, in the client's file and
# its test, and in QAClients.swift by the stand-in's declaration and taking the gate's place. A feature never names it.
gate=$(search '[iI]nternetGate' |
  but '^Packages/(Shell/|Platform/(Sources/Clients/InternetClient|Tests/InternetClientTests)\.swift:)' |
  but '^Packages/Platform/Sources/QA/QAClients\.swift:[0-9]+:[[:space:]]*(extension InternetGate \{|internetGate = \.qa)[[:space:]]*$')
if [ -n "$gate" ]; then
  echo "error: only the shell uses InternetGate, which lets a feature reach its hosts:" >&2
  echo "$gate" >&2
  exit 1
fi

# `@testable import` reaches a module's internals, Platform's gatekeeper and raw session among them: tests only.
testable=$(search '@testable[[:space:]]+import' | but '^[^:]*/Tests/')
if [ -n "$testable" ]; then
  echo "error: @testable import is only for tests, in a Tests folder:" >&2
  echo "$testable" >&2
  exit 1
fi

# A command can reach the network (curl), so processes start only in the two Platform clients made for it, and
# commands run only in Keys and, a fixed few of `claude` alone, in Platform's ClaudeCodeClient. A test of Agents runs
# Claude Code's part: the hook that Vortex writes for it, in the shell.
processes=$(search '(^|[^A-Za-z0-9_])(Process(\(|\.run)|NSTask|posix_spawn)' |
  but '^Packages/(Platform/(Sources/Clients/(CommandClient|SystemClient)|Tests/CommandClientTests)|Features/Agents/Tests/Bridge/HookShellTests)\.swift:')
# The live command client is reached only in its own file and its tests.
live=$(search 'CommandClient\.liveValue' |
  but '^Packages/Platform/(Sources/Clients/CommandClient|Tests/CommandClientTests)\.swift:')
# QA mode's stand-in runs nothing: in QAClients.swift only its declaration and taking the client's place may name it.
commands=$(search '(^|[^A-Za-z0-9_])(commandClient|CommandClient([^A-Za-z0-9_]|$))' |
  but '^Packages/Platform/(Sources/Clients/(CommandClient|SystemClient|ClaudeCodeClient)|Tests/(Command|ClaudeCode)ClientTests)\.swift:' |
  but '^Packages/Features/Secrets/' |
  but '^Packages/Platform/Sources/QA/QAClients\.swift:[0-9]+:[[:space:]]*(extension CommandClient \{|commandClient = \.qa)[[:space:]]*$')

if [ -n "$processes$live$commands" ]; then
  echo "error: processes start only in Platform's CommandClient and SystemClient, and commands run only in Packages/Features/Secrets and Platform's ClaudeCodeClient:" >&2
  printf '%s\n' "$processes" "$live" "$commands" | grep -v '^$' >&2
  exit 1
fi

echo "OK: the network only through InternetClient, LocalSocketClient and Keys' MCP server, commands only in Keys and ClaudeCodeClient"
