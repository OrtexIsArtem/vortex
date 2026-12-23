#if DEBUG
  import ComposableArchitecture
  import Foundation
  import VortexCore

  /// What a feature would ask and tell at the notch, for QA runs and the debug command, as no feature does yet. In the
  /// run's language, the texts here: a release never has them.
  enum CardSamples {
    /// Who asks, and the app their chats are in: Notes stands for it.
    static let feature: FeatureID = "samples"
    private static let app = "com.apple.Notes"

    /// 1, a question with two answers; 2, a long one with none, from another chat; 3, answers too long for one row; 4, a
    /// problem, which starts in the mark; 5, what the person calls for: three chats, the first of which waits with 1; 6 to
    /// 8, permissions: for a command that doesn't fit, for a change and for something dangerous; 9, four options; 10, some of
    /// which can be chosen together; 11, each with a sample, the last one longer than its frame; 12, a plan, which can only
    /// be rejected here. 1, 2, 9, 10 and 11 take own words too.
    static let cards = [
      NotchCard(
        id: "1",
        sender: "Claude",
        topic: text("Agents", "Агенти"),
        place: "vortex",
        title: text("Push two commits?", "Запушити два коміти?"),
        text: text("The tests pass, everything is ready", "Тести пройшли, усе готово"),
        buttons: [
          open,
          write(text("Other…", "Інше…")),
          .init(id: "no", title: text("Not yet", "Ще ні"), kind: .other),
          .init(id: "yes", title: text("Yes, push", "Так, пуш"), kind: .main),
        ],
        meters: limits,
        app: app,
        life: .untilAnswered
      ),
      NotchCard(
        id: "2",
        sender: "Claude",
        topic: text("Fix the login tests that fail every other night", "Виправити тести входу, що падають через ніч"),
        place: "server",
        title: text(
          "The login tests depend on the order they run in. Make each of them independent, or fix only the two that fail now?",
          "Тести входу залежать від порядку запуску. Зробити кожен незалежним чи виправити лише два, що падають зараз?"
        ),
        text: text(
          "Independent tests take longer and touch eleven files. Fixing two is quick, but the next change may break the others.",
          "Незалежні тести — це довше й одинадцять файлів. Виправити два швидко, але наступна зміна може зламати решту."
        ),
        buttons: [open, write(text("Answer…", "Відповісти…"))],
        app: app
      ),
      NotchCard(
        id: "3",
        sender: "Claude",
        place: "archive",
        title: text("What about the old database?", "Що робити зі старою базою?"),
        text: text("It has 1,240 records, the last one is from November", "У ній 1 240 записів, останній — за листопад"),
        buttons: [
          .init(id: "open", title: text("Open chat in the Claude app", "Відкрити чат у застосунку Claude"), kind: .open),
          .init(id: "keep", title: text("Move the records and keep it", "Перенести записи й залишити її"), kind: .other),
          .init(id: "delete", title: text("Move the records and delete it", "Перенести записи й видалити її"), kind: .main),
        ],
        meters: [
          .init(id: "5h", title: text("5 hours", "5 годин"), value: 0.72),
          .init(id: "week", title: text("Week", "Тиждень")),
        ],
        metersNote: text("as of 14:05", "станом на 14:05"),
        life: .untilAnswered
      ),
      NotchCard(
        id: "4",
        sender: "Claude",
        topic: text("Agents", "Агенти"),
        place: "vortex",
        title: text("The servers are overloaded", "Сервери перевантажені"),
        text: text("Claude stopped in the middle of the work", "Claude зупинився посеред роботи"),
        buttons: [open],
        isProblem: true,
        startsInMark: true
      ),
      NotchCard(
        id: "5",
        sender: "Claude",
        title: text("Chats", "Чати"),
        rows: [
          .init(id: "agents", title: text("Agents", "Агенти"), text: "vortex", note: text("waits 3 min", "чекає 3 хв"), opens: "1"),
          .init(
            id: "login",
            title: text("Fix the login tests that fail every other night", "Виправити тести входу, що падають через ніч"),
            text: "server",
            note: text("works 12 min", "працює 12 хв")
          ),
          .init(id: "archive", title: "archive", note: text("done at 14:05", "готово о 14:05"), isButton: false),
        ],
        isCalledFor: true
      ),
      permission(
        "6", title: text("Run a command?", "Виконати команду?"), reason: text("Check every package", "Перевірити кожен пакет"),
        .init(lines: (1...24).flatMap { ["echo \"Package \($0)\"", "swift test --package-path Packages/Package\($0)"] }.map { .init(text: $0) })
      ),
      permission(
        "7", title: text("Edit Login.swift?", "Змінити Login.swift?"),
        .init(lines: [
          .init(text: "/Users/anna/server/Sources/Login.swift"),
          .init(text: "    guard let user = users[name] else { return nil }", kind: .removed),
          .init(text: "    guard let user = await users.find(name), user.isActive else {", kind: .added),
          .init(text: "      throw LoginError.unknownUser", kind: .added),
          .init(text: "    }", kind: .added),
        ])
      ),
      permission(
        "8", title: text("Run a command?", "Виконати команду?"), reason: text("Start from a clean build", "Почати з чистої збірки"),
        .init(lines: [.init(text: "sudo rm -rf build")],
          warning: text("Deletes files · Runs as administrator", "Видаляє файли · Виконується від імені адміністратора"))
      ),
      NotchCard(
        id: "9",
        sender: "Claude",
        topic: text("Agents", "Агенти"),
        place: "vortex",
        title: text("Where should the settings live?", "Де зберігати налаштування?"),
        rows: [
          .init(id: "0", title: text("A file", "Файл"), detail: text("Easy to read and to copy to another Mac", "Легко прочитати й перенести на інший Mac")),
          .init(id: "1", title: text("The database", "База даних"), detail: text("One place for everything, with migrations", "Усе в одному місці, з міграціями")),
          .init(id: "2", title: "UserDefaults", detail: text("The least code, but hard to look into", "Найменше коду, але важко зазирнути")),
          .init(id: "3", title: text("The Keychain", "В’язка"), detail: text("Only for what is secret", "Лише для таємного")),
        ],
        buttons: [open, write(text("Other…", "Інше…"))],
        meters: limits,
        app: app,
        life: .untilAnswered
      ),
      NotchCard(
        id: "10",
        sender: "Claude",
        topic: text("Agents", "Агенти"),
        place: "vortex",
        title: text("Which notifications should be on? You can choose several.", "Які сповіщення увімкнути? Можна вибрати кілька."),
        rows: [
          .init(id: "0", title: text("A sound", "Звук"), detail: text("Short, with a new request", "Короткий, з новим запитом")),
          .init(id: "1", title: text("A banner", "Банер"), detail: text("Pops up on the desktop", "Спливає на робочому столі")),
          .init(id: "2", title: text("A badge", "Бейдж"), detail: text("A number on the app’s icon", "Лічильник на іконці застосунку")),
        ],
        takesSeveral: true,
        buttons: [open, write(text("Other…", "Інше…")), .init(id: "answer", title: text("Answer", "Відповісти"), kind: .main)],
        meters: limits,
        app: app,
        life: .untilAnswered
      ),
      NotchCard(
        id: "11",
        sender: "Claude",
        topic: text("Agents", "Агенти"),
        place: "vortex",
        title: text("Which layout for the card?", "Який макет картки вибрати?"),
        rows: [
          .init(
            id: "0", title: text("Compact", "Компактний"), detail: text("One line, the least room", "Один рядок, найменше місця"),
            sample: layout([text("Command: ls -la", "Команда: ls -la") + "   " + text("[Yes] [No]", "[Так] [Ні]")])
          ),
          .init(
            id: "1", title: text("Regular", "Звичайний"), detail: text("A title, a text and buttons", "Заголовок, текст і кнопки"),
            sample: layout([text("Run a command?", "Виконати команду?"), "ls -la", "", text("[Yes] [No]", "[Так] [Ні]")])
          ),
          .init(
            id: "2", title: text("Detailed", "Докладний"),
            detail: text("With all it touches and one more button", "З усім, що вона зачіпає, і ще однією кнопкою"),
            sample: layout([
              text("Run a command?", "Виконати команду?"), "ls -la", "", text("It reads:", "Вона читає:"), "  ~/vortex", "  ~/vortex/Packages", "",
              text("It changes nothing.", "Вона нічого не змінює."), "", text("[Yes] [No] [Always]", "[Так] [Ні] [Завжди]"),
            ])
          ),
        ],
        buttons: [open, write(text("Other…", "Інше…"))],
        meters: limits,
        app: app,
        life: .untilAnswered
      ),
      NotchCard(
        id: "12",
        sender: "Claude",
        topic: text("Agents", "Агенти"),
        place: "vortex",
        title: text("The plan is ready", "План готовий"),
        text: text("The cards that are left", "Картки, що лишилися"),
        buttons: [open, .init(id: "reject", title: text("Reject", "Відхилити"), kind: .other)],
        meters: limits,
        app: app,
        life: .untilAnswered
      ),
    ]

    /// Lines in a frame, as Claude draws one.
    private static func layout(_ lines: [String]) -> [String] {
      let width = 36, edge = "+" + String(repeating: "-", count: width + 2) + "+"
      return [edge] + lines.map { "| " + $0.padding(toLength: width, withPad: " ", startingAt: 0) + " |" } + [edge]
    }

    private static func permission(_ id: String, title: String, reason: String? = nil, _ box: NotchCard.Box) -> NotchCard {
      NotchCard(
        id: id,
        sender: "Claude",
        topic: text("Agents", "Агенти"),
        place: "vortex",
        title: title,
        text: reason,
        box: box,
        buttons: [
          open,
          .init(id: "deny", title: text("Deny", "Заборонити"), kind: .other),
          .init(id: "allow", title: text("Allow", "Дозволити"), kind: .main),
        ],
        meters: limits,
        app: app,
        life: .untilAnswered
      )
    }

    private static let limits: [NotchCard.Meter] = [
      .init(id: "5h", title: text("5 hours", "5 годин"), value: 0.72),
      .init(id: "week", title: text("Week", "Тиждень"), value: 0.91),
      .init(id: "context", title: text("Context", "Контекст"), value: 0.48),
    ]

    /// a, one row; b, two rows, and less important.
    static let lines = [
      NotchLine(
        id: "a",
        title: text("The 5-hour limit is used up · resets at 16:27", "Ліміт на 5 годин вичерпано · оновиться о 16:27"),
        staysFor: .seconds(10),
        priority: 1
      ),
      NotchLine(
        id: "b",
        title: text("Done in 12 min · Fix the login tests", "Готово за 12 хв · Виправити тести входу"),
        text: text("Each test stands on its own now, all 24 pass", "Кожен тест тепер незалежний, усі 24 проходять"),
        staysFor: .seconds(3),
        app: app
      ),
    ]

    /// Its feature asks it, or tells it: anew if it did before, as an id taken back and written again is new.
    @MainActor
    static func show(_ id: String) {
      takeBack(id)
      @Shared(.notchCards) var asked
      $asked.withLock {
        $0[feature, default: NotchCards()].cards += cards.filter { $0.id == id }
        $0[feature]?.lines += lines.filter { $0.id == id }
      }
    }

    @MainActor
    static func takeBack(_ id: String) {
      @Shared(.notchCards) var asked
      $asked.withLock {
        $0[feature]?.cards.removeAll { $0.id == id }
        $0[feature]?.lines.removeAll { $0.id == id }
      }
    }

    @MainActor private static var next = 0

    /// 1, 2 and 3 in turn, each time the next.
    @MainActor
    static func showNext() {
      show(cards[next].id)
      next = (next + 1) % 3
    }

    private static let open = NotchCard.Button(id: "open", title: text("Open chat", "Відкрити чат"), kind: .open)
    private static func write(_ title: String) -> NotchCard.Button { .init(id: "write", title: title, kind: .write) }

    private static func text(_ english: String, _ ukrainian: String) -> String {
      Bundle.module.preferredLocalizations.first == "uk" ? ukrainian : english
    }
  }
#endif
