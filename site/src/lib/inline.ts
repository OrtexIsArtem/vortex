// Copy with a little markup, `code`, [a link](https://…) and **what matters**: HTML for the page, plain text for structured
// data, so one sentence serves both.

/** `text` for HTML, where it is only text. */
export const escape = (text: string) =>
  text.replace(/[&<>"']/g, (char) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[char] ?? char);

const marks = /`([^`]+)`|\[([^\]]+)\]\(([^)\s]+)\)|\*\*([^*]+)\*\*/g;

/** The copy as HTML: everything escaped, `code` in <code>, links in <a>, what matters in <b>. */
export function inlineHtml(text: string): string {
  let html = '';
  let last = 0;
  for (const match of text.matchAll(marks)) {
    const [whole, code, label, href, matters] = match;
    html += escape(text.slice(last, match.index));
    if (code !== undefined) html += `<code>${escape(code)}</code>`;
    else if (matters !== undefined) html += `<b>${escape(matters)}</b>`;
    else html += `<a href="${escape(href ?? '')}">${escape(label ?? '')}</a>`;
    last = match.index + whole.length;
  }
  return html + escape(text.slice(last));
}

/** The copy as plain text: the marks gone, a link's label kept. */
export function inlineText(text: string): string {
  return text.replace(
    marks,
    (_whole, code: string | undefined, label: string | undefined, _href: string | undefined, matters: string | undefined) =>
      code ?? label ?? matters ?? '',
  );
}
