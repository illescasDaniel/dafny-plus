// The words and the generator, the same for every implementation. It starts anew with each page, so all of them make the same rows.
const adjectives = ["pretty", "large", "big", "small", "tall", "short", "long", "handsome", "plain", "quaint", "clean", "elegant", "easy", "angry",
  "crazy", "helpful", "mushy", "odd", "unsightly", "adorable", "important", "inexpensive", "cheap", "expensive", "fancy"];
const colours = ["red", "yellow", "blue", "green", "pink", "brown", "purple", "brown", "white", "black", "orange"];
const nouns = ["table", "chair", "house", "bbq", "desk", "car", "pony", "cookie", "sandwich", "burger", "pizza", "mouse", "keyboard"];

let seed = 1;
const pick = (words) => words[(seed = (seed * 16807) % 2147483647) % words.length];   // MINSTD: no product has more than 46 bits

export const nextLabel = () => `${pick(adjectives)} ${pick(colours)} ${pick(nouns)}`;

/** How many rows the page shows from the beginning: index.html?rows=1000 */
export const rowsAtStart = Number(new URLSearchParams(location.search).get("rows"));
