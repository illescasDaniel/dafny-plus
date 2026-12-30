// Made by dafny-plus from the calls of the program. Do not change it by hand.

export type Note = {
  id: number;
  text: string;
  done: boolean;
};

declare global { interface Window { dafny: Record<string, (input?: unknown) => Promise<unknown>> } }

export const all = (): Promise<Note[]> =>
  window.dafny.all() as Promise<never>;

export const add = (input: string): Promise<Note[]> =>
  window.dafny.add(input) as Promise<never>;

export const toggle = (input: number): Promise<Note[]> =>
  window.dafny.toggle(input) as Promise<never>;

export const exportNotes = (): Promise<string | null> =>
  window.dafny.exportNotes() as Promise<never>;
