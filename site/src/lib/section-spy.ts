/** Where a section begins in the viewport and, when it has an end of its own, where it ends. */
export interface Extent {
  top: number;
  bottom?: number;
}

/** The section in view, by number: the last to begin above `line`, unless it has ended above it too; -1 for none. */
export function sectionAt(sections: readonly Extent[], line: number): number {
  const current = sections.findLastIndex(({ top }) => top <= line);
  const end = sections[current]?.bottom;
  return end !== undefined && end <= line ? -1 : current;
}

/** The id a link's hash leads to. A link percent-encodes every letter outside ASCII in it, as a German or Japanese
 * guide's headings have («#die-m%C3%B6glichkeiten…»), so the id is the hash decoded. */
export function idOf(hash: string): string {
  const id = hash.replace(/^#/, '');
  try {
    return decodeURIComponent(id);
  } catch {
    // A «%» that begins no escape: the id is as written.
    return id;
  }
}
