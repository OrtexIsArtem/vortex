# Shell
The app shell: the notch window, the menu bar icon, the sidebar, the catalog, Home's utilities dock, the covers utilities show over the window, the shell settings and the onboarding.

| File | What it covers |
| --- | --- |
| behavior.md | when the window opens and closes, which tab it shows, the utilities dock, a utility's cover, permission statuses and blocking |
| cards.md, cards-inside.md, own-words.md | cards and lines of news features show at the closed notch: what holds them back, how long they stay, the mark; what stands on a card and how it moves; and answers in the person's own words |
| catalog.md | which features and utilities run, the catalog and a feature's page, Erase Data, window sizes, crashes and safe mode |
| onboarding.md | the first-run onboarding, the single permission page, blocked mode and the guide panel |
| settings.md | shell settings and their defaults |
| data.md | where the settings and the onboarding's progress live, what Vortex asked macOS for |
| contracts.md | what the shell gives the app and takes from features, Core and Platform |

Logic, tested: ShellFeature.swift, Cards/ (CardRules.swift, CardTime.swift, NotchCardsFeature.swift, which runs them), Permissions/, Onboarding/OnboardingFeature.swift, LaunchGuard/ (launch record, crash verdict), Settings/ShellSettings.swift (with the one-time feature migrations) and SettingsWrites.swift (how long a quit waits for a feature's settings write, and the answers to the quits that come meanwhile), Window/ScreenGeometry.swift, WindowSizeRules.swift and SidebarLayout.swift (the sidebar's one column or two), MoveToApplications/MoveToApplications.swift (the move to /Applications at launch, App/docs/README.md).
AppKit, SwiftUI: ShellController.swift (start-up, menu), FeatureViews.swift (features' views, made once), FeaturesClient.swift, Cards/ (CardController.swift: the panel; the card and the line; CardMotion.swift: how they move, CardClosing.swift: how one is closed; NotchBuddyView.swift: the one who waits), Window/ (notch, ears, menu bar icon, the main menu that never shows, WindowCoversClient), Views/, Catalog/, Settings/, Onboarding/ (window, panel, pages, illustration, animation), MoveToApplications/MoveAlertClient.swift (its alerts), LaunchGuard/CrashSignals.swift. Debug only: QA/, Onboarding/OnboardingQA.swift, OnlineFeaturePreview.swift (a feature that goes online, for the previews of what the shell shows of one).
