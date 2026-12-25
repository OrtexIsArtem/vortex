// The words of Claude Code's page while pages are built, in the language of its address: English until another is here.
import { defaultLocale, localeOf, type LocaleCode } from '../locales';
import type { Widen } from '../types';
import { en } from './en';

export type AgentsCopy = Widen<typeof en>;

const dictionaries: Partial<Record<LocaleCode, AgentsCopy>> = { [defaultLocale]: en };

export function agentsCopyFor(url: URL): AgentsCopy {
  return dictionaries[localeOf(url.pathname)] ?? en;
}
