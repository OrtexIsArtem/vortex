---
# Claude Code's landing: src/pages/claude-code-notch.astro draws it, with its words in src/copy/claude-code-notch. Every line is
# true by the docs of the app's Agents (Packages/Features/Agents/docs): answering is tried in the Claude app and in a terminal,
# VS Code is only heard. It is no guide to Keys, so no chapter of the landing ends with it.
title: 'Notch App for Claude Code: Know When It Needs You · Vortex'
description: When Claude Code needs your input or a permission, a card comes out of your MacBook’s notch. Answer there, and see when it’s done. Free and open source.
heading: Claude Code asks. Answer from the notch.
label: Claude Code at the notch
published: 2026-12-25
updated: 2026-12-25
ownRoute: true
landingLine: 'For Claude Code: answer its questions from the notch'
preview:
  image: og-claude-code-notch.png
  alt: 'A card hanging from a MacBook’s notch: “Push two commits?”, with the answers “Not yet” and “Yes, push”, and the line “Claude Code asks. Answer from the notch.”'
faq:
  - q: How do I get notified when Claude Code is waiting for input?
    a: >-
      Ghostty, Kitty and iTerm2 can show a notification, the Claude app has its own, and VS Code has a setting that is off
      by default. For other terminals, [Anthropic’s docs](https://code.claude.com/docs/en/hooks-guide) show a hook that does
      it. With Vortex, a card comes out of the notch with the question on it and the buttons to answer.
  - q: Is there a free notch app for Claude Code?
    a: >-
      Yes, several, and Vortex is one of them: like a Dynamic Island for Claude Code, on your Mac. It’s free and open source
      under GPL-3.0, for macOS 14 or later on Apple silicon. On a Mac without a notch, the card drops from the menu bar icon.
  - q: Can I approve Claude Code’s permission prompts without going back to the terminal?
    a: >-
      Yes: read the whole command or change on the card, and press Allow. In auto and plan mode Claude Code may take some
      answers only in the chat; the card then leads there. What the card can’t show whole you can only deny there or open in
      the chat. A plan can be rejected at the notch, but approved only in the chat.
  - q: Does it work in VS Code and the Claude desktop app, or only in a terminal?
    a: >-
      You can answer chats in the Claude app and in a terminal, with Claude Code 2.1.287 or later. Ready answers like those on
      the first card come from the Claude app; from a terminal, a question at the end of a turn comes with a line for your own
      words. An older Claude Code in a terminal only gets a card that leads to the chat. Vortex hears chats in VS Code too,
      from the same version on. `claude -p`, scripts and background sessions aren’t heard.
  - q: How do I know which Claude Code session is waiting for me?
    a: >-
      Each card carries the chat’s name and folder. A button in Vortex, “Claude's chats”, lists your open chats, the ones that
      wait first; a click brings out a chat’s card, or takes you to its app. A permission stays until it has an answer, a
      question at the end of a turn for an hour at the Mac at most. Once the Claude app has put an idle chat to sleep, its
      question can be answered only there.
  - q: How do I know when Claude Code is done?
    a: >-
      When a task of over 5 minutes ends, a line shows at the notch for 3 seconds. You can change that to
      any task, 1 or 10 minutes, or never. There is no sound.
  - q: Can I see my Claude Code usage limits?
    a: >-
      Yes, at the bottom of every card, once Claude Code has reported them: how much of the 5-hour and the weekly limit is
      used. The notch also says so once 70% of the 5 hours or 90% of the week is used, and you can change both. It isn’t a
      meter that always stays in the menu bar.
  - q: Does it work with Codex or Cursor, or from my phone?
    a: >-
      Not with Codex, nor with Cursor’s own agent. Agents hears Claude Code only, and you answer on the Mac it runs on.
  - q: Is it safe, and what does it change in Claude Code?
    a: >-
      Nothing is answered without your click or Return, and Allow counts for that one call. Vortex keeps what your chats say
      in memory on your Mac, never in a file or a log, and sends it nowhere. It adds a small plugin to Claude Code’s settings;
      remove Agents in Features, and the plugin goes with it.
---
