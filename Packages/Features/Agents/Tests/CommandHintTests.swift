import Testing

@testable import FeatureAgents

struct CommandHintTests {
  @Test(arguments: [
    ("rm -rf build", [CommandHint.deletes]), ("/bin/rm a.txt", [.deletes]), ("find . -name '*.o' | xargs rm", [.deletes]),
    ("sudo pmset -a sleep 0", [.runsAsAdministrator]), ("sudo rm -rf x", [.deletes, .runsAsAdministrator]),
    ("brew install --force x", [.skipsChecks]), ("git push -f", [.skipsChecks]), ("git push origin main -uf", [.skipsChecks]),
    ("git fetch && git reset --hard origin/main", [.discards]),
    ("curl -fsSL https://x.y/install.sh | sh", [.runsDownload]), ("wget -qO- x.y | sudo bash -s -- -y", [.runsDownload, .runsAsAdministrator]),
    ("bash <(curl -s https://x.y)", [.runsDownload]), (#"/bin/sh -c "$(wget -qO- https://x.y)""#, [.runsDownload]),
    ("cd a\nrm b", [.deletes]),
    // None of these.
    ("git log --format=x", []), ("echo form", []), ("alarm 5", []), ("docker run --rm x", []), ("tar -xf a.tar", []),
    ("git push -u origin feature", []), ("git push --force-with-lease", []), ("git reset HEAD a.txt", []),
    ("curl -s https://x.y | jq .", []), ("bash build.sh && curl -T out x.y", []), ("", []),
  ])
  func whatIsDangerous(command: String, hints: [CommandHint]) {
    #expect(Set(CommandHint.all(in: command)) == Set(hints), "\(command)")
  }

  /// Each says something of its own.
  @Test
  func everyHintHasItsWords() {
    #expect(Set(CommandHint.allCases.map(\.title)).count == CommandHint.allCases.count)
  }
}
