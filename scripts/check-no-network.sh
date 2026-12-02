#!/bin/sh
# Vortex goes online only for features you add that say so, and only to the hosts they list: every request goes through
# Platform's InternetClient, which lets a running feature reach the hosts it declares and nothing else. The only other
# network code is Keys' MCP server, which listens on this Mac's loopback. Commands, which can reach the network too, run
# only in Keys.
set -eu
cd "$(dirname "$0")/.."

# Lines of Swift matching $1, comments left out.
search() {
  grep -rEn "$1" --include='*.swift' --exclude-dir=.build --exclude-dir=.swiftpm \
    App Packages Tools 2>/dev/null | grep -vE '^[^:]+:[0-9]+:[[:space:]]*//' || true
}

# Every way to the network: URL loading, Network.framework, sockets and their streams, Bonjour and reachability, web
# views and link previews, maps and geocoding, a file read straight from a web address, and AppleScript's shell.
network='URLSession|URLRequest|URLProtocol|NSURLConnection|NWConnection|NWListener|NWBrowser|NWPathMonitor|import Network'
network="$network"'|CFSocket|CFStream|CF(Read|Write)Stream|CFHTTP|getStreamsToHost|(^|[^A-Za-z0-9_.])(socket|getaddrinfo|gethostbyname)\('
network="$network"'|NetService|SCNetworkReachability|WebSocket|AsyncImage|LinkPresentation|LPMetadataProvider|WebKit|WKWebView'
network="$network"'|MapKit|CLGeocoder|contentsOf: *URL\(string:|do shell script'
# By exact path: the internet client and its test, Keys' MCP server and its test.
allowed='^Packages/(Platform/(Sources/Clients/InternetClient|Tests/InternetClientTests)|Features/Secrets/(Sources/MCP/MCPServer|Tests/MCPServerTests))\.swift:'
matches=$(search "$network" | grep -vE "$allowed" || true)

if [ -n "$matches" ]; then
  echo "error: network APIs are allowed only in Platform's InternetClient and Keys' MCP server; a feature goes online through InternetClient:" >&2
  echo "$matches" >&2
  exit 1
fi

# HTTPS only: no exception to App Transport Security.
ats=$(grep -rnE 'NSAppTransportSecurity|NSAllowsArbitraryLoads|NSExceptionDomains' App Config project.yml 2>/dev/null || true)
if [ -n "$ats" ]; then
  echo "error: no App Transport Security exceptions: Vortex reaches the internet only by https:" >&2
  echo "$ats" >&2
  exit 1
fi

# A feature that uses the internet client declares the hosts it reaches, which the shell shows and allows.
undeclared=$(for feature in Packages/Features/*/; do
  uses=$(grep -rhE 'internetClient' --include='*.swift' "$feature" | grep -vE '^[[:space:]]*//' || true)
  if [ -n "$uses" ] && ! grep -rqE 'static (let|var) internetAccess' --include='*.swift' "$feature"; then
    echo "${feature%/}"
  fi
done)
if [ -n "$undeclared" ]; then
  echo "error: a feature that uses internetClient declares internetAccess, the hosts it reaches:" >&2
  echo "$undeclared" >&2
  exit 1
fi

# A command can reach the network (curl), so processes start only in the two Platform clients made for it, and
# commands run only in Keys.
processes=$(search '(^|[^A-Za-z0-9_])(Process(\(|\.run)|NSTask|posix_spawn)' |
  grep -vE '^Packages/Platform/(Sources/Clients/(CommandClient|SystemClient)|Tests/CommandClientTests)\.swift:' || true)
# The live command client is reached only in its own file and its tests.
live=$(search 'CommandClient\.liveValue' |
  grep -vE '^Packages/Platform/(Sources/Clients/CommandClient|Tests/CommandClientTests)\.swift:' || true)
# QA mode's stand-in runs nothing: in QAClients.swift only its declaration and taking the client's place may name it.
commands=$(search '(^|[^A-Za-z0-9_])(commandClient|CommandClient([^A-Za-z0-9_]|$))' |
  grep -vE '^Packages/Platform/(Sources/Clients/(CommandClient|SystemClient)|Tests/CommandClientTests)\.swift:' |
  grep -vE '^Packages/Features/Secrets/' |
  grep -vE '^Packages/Platform/Sources/QA/QAClients\.swift:[0-9]+:[[:space:]]*(extension CommandClient \{|commandClient = \.qa)[[:space:]]*$' || true)

if [ -n "$processes$live$commands" ]; then
  echo "error: processes start only in Platform's CommandClient and SystemClient, and commands run only in Packages/Features/Secrets:" >&2
  printf '%s\n' "$processes" "$live" "$commands" | grep -v '^$' >&2
  exit 1
fi

echo "OK: the network only through InternetClient and Keys' MCP server, commands only in Keys"
