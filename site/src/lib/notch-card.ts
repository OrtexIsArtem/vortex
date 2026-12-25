// A card at the notch, as the app's NotchCard (Packages/Core) has it: who asks, the question, a box to read or rows to pick
// from, the answers and the limits. Pure: components/agents/Card.astro draws it, scripts/agents/card.ts brings it to life.

export interface CardButton {
  id: string;
  /** The white answer, one of the others, own words, or the way to the chat. */
  kind: 'main' | 'other' | 'write' | 'open';
  title: string;
}

export interface CardRow {
  id: string;
  title: string;
  /** What the answer means, under its title. */
  detail?: string;
  /** Beside the title, and at the row's end, as in the list of chats. */
  place?: string;
  note?: string;
  /** What Claude has drawn of it. */
  sample?: string;
  /** The card that a click on it brings out, in the place of this one: a chat's, in the list of chats. */
  opens?: string;
  /** Ticked from the start, on a card that takes several. */
  isOn?: boolean;
}

export interface CardLine {
  kind?: 'removed' | 'added';
  text: string;
}

export interface CardMeter {
  title: string;
  /** From 0 to 1. */
  value: number;
  note?: string;
}

export interface NotchCard {
  topic?: string;
  place?: string;
  title: string;
  text?: string;
  /** What is asked, word for word: more than `rows` lines scroll. Under it stands what is dangerous about it; the main answer
   * isn't white then, and the one who waits is worried. */
  box?: { lines: readonly CardLine[]; rows?: number; warning?: string };
  rows?: readonly CardRow[];
  takesSeveral?: boolean;
  buttons?: readonly CardButton[];
  meters?: readonly CardMeter[];
}

/** A line of news under the notch: no answers. */
export interface NotchLine {
  title: string;
  text: string;
}

export interface OrderedButtons {
  main: CardButton | undefined;
  others: readonly CardButton[];
  /** Bare words: own words at the answers, and the way to the chat at the left. */
  write: CardButton | undefined;
  open: CardButton | undefined;
}

/** The order the buttons stand in (CardButtons in the app's CardAnswers.swift). Without an answer on the card the white one is
 * own words; with none that is the main one it is the way to the chat, but for a card with rows. */
export function inOrder(card: NotchCard): OrderedButtons {
  const buttons = card.buttons ?? [];
  const first = (kind: CardButton['kind']) => buttons.find((button) => button.kind === kind);
  const others = buttons.filter((button) => button.kind === 'other');
  const main = first('main') ?? (card.rows ? undefined : ((others.length === 0 ? first('write') : undefined) ?? first('open')));
  return {
    main,
    others,
    write: main?.kind === 'write' ? undefined : first('write'),
    open: main?.kind === 'open' ? undefined : first('open'),
  };
}

/** Whether the box has more than fits: the main answer sleeps until its end was in sight. */
export const isLong = (card: NotchCard): boolean => card.box?.rows !== undefined && card.box.lines.length > card.box.rows;

/** On its way between the closed notch and a card, the black's sides are there before its lower edge, and go last on the way
 * back (CardOutline in CardMotion.swift): how far the sides are at `progress` of the way. */
export const sidesAt = (progress: number): number => 1 - (1 - Math.min(1, Math.max(0, progress))) ** 3;
