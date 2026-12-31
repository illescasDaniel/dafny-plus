// The jobs of ../../src/Main.dfy with the usual libraries for Node.
import { readFileSync } from 'node:fs';
const [job, path, pattern] = process.argv.slice(2);
const text = readFileSync(path, 'utf8');
let work;
if (job === 'toml') { const { parse } = await import('smol-toml'); work = () => parse(text) && 1; }
else if (job === 'yaml') { const { load } = await import('js-yaml'); work = () => load(text) && 1; }
else if (job === 'xml' || job === 'write-xml') {
  const { XMLParser, XMLBuilder } = await import('fast-xml-parser');
  const options = { preserveOrder: true, ignoreAttributes: false };
  const read = () => new XMLParser(options).parse(text);
  if (job === 'xml') work = () => read() && 1; else { const tree = read(); work = () => new XMLBuilder(options).build(tree).length; }
} else if (job === 'markdown') { const { marked } = await import('marked'); work = () => marked.parse(text).length; }
else if (job === 'regex') { const re = new RegExp(pattern.replace(/^\(\?([ims]+)\)/, ''), 'g' + (/^\(\?([ims]+)\)/.exec(pattern)?.[1] ?? '')); work = () => { let n = 0; for (const _ of text.matchAll(re)) n++; return n; }; }
else if (job === 'html') { const { parse } = await import('parse5'); work = () => parse(text) && 1; }
else if (job === 'html-find') { const page = (await import('cheerio')).load(text); work = () => page('article.new table.prices tr > td:last-child, nav a[href^="/"]').length; }
else if (job === 'html-clean') { const { default: clean } = await import('sanitize-html'); work = () => clean(text, { allowedTags: clean.defaults.allowedTags.concat(['img']) }).length; }
else if (job === 'html-purify') { const { JSDOM } = await import('jsdom'); const purify = (await import('dompurify')).default(new JSDOM('').window); work = () => purify.sanitize(text).length; }
else { console.log('no such job'); process.exit(1); }
let fastest = Infinity, got;
for (let i = 0; i < 7; i++) { const start = process.hrtime.bigint(); got = work(); fastest = Math.min(fastest, Number(process.hrtime.bigint() - start)); }
console.log(Math.floor(fastest / 1000), got);
