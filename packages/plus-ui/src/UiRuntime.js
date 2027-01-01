// What a program in Dafny needs in the browser, instead of Dafny's own runtime: smaller and faster. `dafny-plus` changes the program to it and
// takes only the declarations that the page uses.
//
// An int is a number, and a BigInt only where a number is not exact. A char is a string of one character. A sequence is an array, or a string
// when each of its elements is a string with one unit: "ab" and ["a", "b"] are the same sequence. A tuple is an array too. An array of Dafny,
// which is equal only to itself, has $cells.

// What a page has in JavaScript of its own: scripts.NAME = input => answer. A <script> before this one can have made it.
globalThis.scripts ??= {};

// ---------------------------------------------------------------- numbers and characters

const _dafny$exact = r => r >= -9007199254740991n && r <= 9007199254740991n ? Number(r) : r;
const _dafny$ints = {
  plus(b) { if (typeof this === "number" && typeof b === "number") { const r = this + b; if (Number.isSafeInteger(r)) return r; } return _dafny$exact(BigInt(this) + BigInt(b)); },
  minus(b) { if (typeof this === "number" && typeof b === "number") { const r = this - b; if (Number.isSafeInteger(r)) return r; } return _dafny$exact(BigInt(this) - BigInt(b)); },
  multipliedBy(b) { if (typeof this === "number" && typeof b === "number") { const r = this * b; if (Number.isSafeInteger(r)) return r; } return _dafny$exact(BigInt(this) * BigInt(b)); },
  // What is left is never negative.
  mod(b) {
    if (typeof this === "number" && typeof b === "number") { const r = this % b; return r < 0 ? r + (b < 0 ? -b : b) : r; }
    const c = BigInt(b), r = BigInt(this) % c;
    return _dafny$exact(r < 0n ? r + (c < 0n ? -c : c) : r);
  },
  dividedToIntegerBy(b) { return typeof this === "number" && typeof b === "number" ? Math.trunc(this / b) : _dafny$exact(BigInt(this) / BigInt(b)); },
  exponentiatedBy(b) { return _dafny$exact(BigInt(this) ** BigInt(b)); },
  negated() { return -this; },
  isLessThan(b) { return this < b; }, isLessThanOrEqualTo(b) { return this <= b; },
  isGreaterThan(b) { return this > b; }, isGreaterThanOrEqualTo(b) { return this >= b; },
  isEqualTo(b) { return this === b; }, isZero() { return this === 0; },
  toNumber() { return Number(this); }, toFixed() { return String(this); },
};
const _dafny$texts = {
  isLessThan(b) { return this.codePointAt(0) < b.codePointAt(0); }, isLessThanOrEqual(b) { return this.codePointAt(0) <= b.codePointAt(0); },
  toVerbatimString(isQuoted) { return isQuoted ? '"' + _dafny$escaped(this) + '"' : this; },
};
for (const [p, all] of [[Number.prototype, _dafny$ints], [BigInt.prototype, _dafny$ints], [String.prototype, _dafny$texts], [Array.prototype, { toVerbatimString(isQuoted) { return this.join("").toVerbatimString(isQuoted); } }]]) {
  for (const name in all) if (name !== "toFixed" || p !== Number.prototype) Object.defineProperty(p, name, { value: all[name], configurable: true, writable: true });
}
// `dafny-plus` writes .$v for .value: a character has it too.
Object.defineProperty(String.prototype, "$v", { get() { return this.codePointAt(0); }, configurable: true });
for (const p of [String.prototype, Array.prototype]) for (const name of ["Elements", "UniqueElements"]) Object.defineProperty(p, name, { get() { return this; }, configurable: true });

function _dafny$EuclideanDivision(a, b) {
  if (typeof a === "number" && typeof b === "number") return _dafny$EuclideanDivisionNumber(a, b);
  return _dafny$exact((BigInt(a) - BigInt(a.mod(b))) / BigInt(b));
}
// First without what is left, which is exact for all numbers, and then one further when that was negative.
function _dafny$EuclideanDivisionNumber(a, b) { const r = a % b, q = (a - r) / b; return r < 0 ? (b < 0 ? q + 1 : q - 1) : q; }
function _dafny$EuclideanModuloNumber(a, b) { const r = a % b; return r < 0 ? r + (b < 0 ? -b : b) : r; }
const _dafny$Char = n => String.fromCodePoint(n);
const _dafny$CodePoint$isCodePoint = n => n >= 0 && n < 0x110000 && !(n >= 0xD800 && n < 0xE000);
const _dafny$UnicodePlusChar = (a, b) => String.fromCodePoint(a.codePointAt(0) + b.codePointAt(0));
const _dafny$UnicodeMinusChar = (a, b) => String.fromCodePoint(a.codePointAt(0) - b.codePointAt(0));

const _dafny$ShiftLeft = (a, n) => _dafny$exact(BigInt(a) << BigInt(n));
const _dafny$ShiftRight = (a, n) => _dafny$exact(BigInt(a) >> BigInt(n));
const _dafny$RotateLeft = (a, n, w) => _dafny$exact(BigInt.asUintN(w, BigInt(a) << BigInt(n)) | BigInt(a) >> BigInt(w - n));
const _dafny$RotateRight = (a, n, w) => _dafny$RotateLeft(a, w - n, w);
const _dafny$BitwiseAnd = (a, b) => _dafny$exact(BigInt(a) & BigInt(b));
const _dafny$BitwiseOr = (a, b) => _dafny$exact(BigInt(a) | BigInt(b));
const _dafny$BitwiseXor = (a, b) => _dafny$exact(BigInt(a) ^ BigInt(b));
const _dafny$BitwiseNot = (a, w) => _dafny$exact(BigInt.asUintN(w, ~BigInt(a)));

class _dafny$BigRational {
  constructor(num, den = 1) {
    let a = BigInt(num), b = BigInt(den);
    while (b) [a, b] = [b, a % b];
    const by = a < 0n ? -a : a || 1n;
    this.num = _dafny$exact(BigInt(num) / by); this.den = _dafny$exact(BigInt(den) / by);
  }
  plus(b) { return new _dafny$BigRational(this.num.multipliedBy(b.den).plus(b.num.multipliedBy(this.den)), this.den.multipliedBy(b.den)); }
  minus(b) { return this.plus(b.negated()); }
  negated() { return new _dafny$BigRational(-this.num, this.den); }
  multipliedBy(b) { return new _dafny$BigRational(this.num.multipliedBy(b.num), this.den.multipliedBy(b.den)); }
  dividedBy(b) { return b.num < 0 ? this.negated().dividedBy(b.negated()) : new _dafny$BigRational(this.num.multipliedBy(b.den), this.den.multipliedBy(b.num)); }
  compareTo(b) { const x = this.num.multipliedBy(b.den), y = b.num.multipliedBy(this.den); return x < y ? -1 : x > y ? 1 : 0; }
  equals(b) { return this.num === b.num && this.den === b.den; }
  isLessThan(b) { return this.compareTo(b) < 0; }
  isAtMost(b) { return this.compareTo(b) <= 0; }
  toBigNumber() { return _dafny$EuclideanDivision(this.num, this.den); }
  isInteger() { return this.den === 1; }
  toString() {
    let by = 0;
    for (let d = this.den; by < 400; by++, d = 10n ** BigInt(by)) if (BigInt(d === this.den ? 1 : d) % BigInt(this.den) === 0n) {
      const digits = String(BigInt(this.num) * 10n ** BigInt(by) / BigInt(this.den)).replace("-", "").padStart(by + 1, "0");
      return (this.num < 0 ? "-" : "") + digits.slice(0, digits.length - by) + "." + (digits.slice(digits.length - by) || "0");
    }
    return `(${this.num}.0 / ${this.den}.0)`;
  }
}
const _dafny$BigRational$ZERO = new _dafny$BigRational(0);
const _dafny$BigRational$Default = _dafny$BigRational$ZERO;

// ---------------------------------------------------------------- the same or not

function _dafny$areEqual(a, b) {
  if (a === b) return true;
  if (typeof a !== "object" && typeof b !== "object" || a === null || b === null) return false;
  if (typeof a !== "string" && !Array.isArray(a)) return typeof a.equals === "function" && a.equals(b);
  if (a.$cells || b.$cells || a.length !== b.length) return false;
  for (let i = 0; i < a.length; i++) if (!_dafny$areEqual(a[i], b[i])) return false;
  return true;
}

// Something that a Map of JavaScript finds: the same for two values that are equal, and only for them.
const _dafny$names = new WeakMap();
let _dafny$count = 0;
function _dafny$keyOf(x) {
  if (typeof x !== "object" && typeof x !== "function" || x === null) return x;
  if (Array.isArray(x) && !x.$cells) {
    const keys = x.map(_dafny$keyOf);
    return keys.every(k => typeof k === "string" && k.length === 1) ? keys.join("") : "\ud800[" + keys.map(_dafny$measured).join("");
  }
  if (x instanceof _dafny$All) return "\ud800{" + [...x.all].map(([k, v]) => _dafny$measured(k) + (x.isMap ? _dafny$measured(_dafny$keyOf(v[1])) : "")).sort().join("");
  if (typeof x.equals === "function") { let r = "\ud800("; for (const name in x) r += _dafny$measured(_dafny$keyOf(x[name])); return r; }
  let name = _dafny$names.get(x);
  if (!name) _dafny$names.set(x, name = "\ud800#" + ++_dafny$count);
  return name;
}
const _dafny$measured = key => { const s = String(key); return s.length + ":" + s; };

// ---------------------------------------------------------------- sequences and arrays

function _dafny$Seq$Create(n, f) { const r = new Array(n); for (let i = 0; i < n; i++) r[i] = f(i); return r; }
function _dafny$Seq$Concat(a, b) {
  if (!b.length) return a;
  if (!a.length) return b;
  if (typeof a === "string") return typeof b === "string" ? a + b : [...a].concat(b);
  return a.concat(typeof b === "string" ? [...b] : b);
}
function _dafny$Seq$update(s, i, x) {
  if (typeof s === "string") { if (typeof x === "string" && x.length === 1) return s.slice(0, i) + x + s.slice(i + 1); s = [...s]; }
  return s.with ? s.with(i, x) : s.map((y, j) => j === i ? x : y);
}
const _dafny$Seq$contains = (s, x) => typeof s === "string" ? typeof x === "string" && x.length === 1 && s.includes(x) : s.some(y => _dafny$areEqual(x, y));
function _dafny$Seq$IsPrefixOf(a, b) { if (a.length > b.length) return false; for (let i = 0; i < a.length; i++) if (!_dafny$areEqual(a[i], b[i])) return false; return true; }
const _dafny$Seq$IsProperPrefixOf = (a, b) => a.length < b.length && _dafny$Seq$IsPrefixOf(a, b);
const _dafny$Seq$JoinIfPossible = s => s;
const _dafny$Seq$Default = "";

const _dafny$Cells = n => { const r = Array(n); r.$cells = true; return r; };
const _dafny$newArray = (value, ...dims) => {
  const part = i => i === dims.length ? value : Array.from({ length: Number(dims[i]) }, () => part(i + 1));
  return { dims, elmts: part(0) };
};

// ---------------------------------------------------------------- sets, maps, multisets

class _dafny$All {
  constructor() { this.all = new Map(); }
  get length() { return this.all.size; }
  contains(x) { return this.all.has(_dafny$keyOf(x)); }
}
class _dafny$Set extends _dafny$All {
  add(x) { const key = _dafny$keyOf(x); if (!this.all.has(key)) this.all.set(key, x); return this; }
  push(x) { this.add(x); }
  [Symbol.iterator]() { return this.all.values(); }
  get Elements() { return this; }
  equals(b) { return this === b || this.length === b.length && this.IsSubsetOf(b); }
  where(is) { const r = new _dafny$Set(); for (const [key, x] of this.all) if (is(key)) r.all.set(key, x); return r; }
  Union(b) { const r = new _dafny$Set(); r.all = new Map(this.all); for (const x of b) r.add(x); return r; }
  Intersect(b) { return this.where(key => b.all.has(key)); }
  Difference(b) { return this.where(key => !b.all.has(key)); }
  IsDisjointFrom(b) { for (const key of this.all.keys()) if (b.all.has(key)) return false; return true; }
  IsSubsetOf(b) { for (const key of this.all.keys()) if (!b.all.has(key)) return false; return true; }
  IsProperSubsetOf(b) { return this.length < b.length && this.IsSubsetOf(b); }
  get AllSubsets() { return _dafny$subsets([...this]); }
  toString() { return "{" + [...this].map(_dafny$toString).join(", ") + "}"; }
}
function* _dafny$subsets(all) {
  if (!all.length) { yield new _dafny$Set(); return; }
  for (const s of _dafny$subsets(all.slice(1))) { yield s; yield new _dafny$Set().add(all[0]).Union(s); }
}
const _dafny$Set$fromElements = (...all) => { const r = new _dafny$Set(); for (const x of all) r.add(x); return r; };
const _dafny$Set$Empty = new _dafny$Set();
const _dafny$Set$Default = _dafny$Set$Empty;

class _dafny$Map extends _dafny$All {
  get isMap() { return true; }
  get(k) { const pair = this.all.get(_dafny$keyOf(k)); return pair && pair[1]; }
  updateUnsafe(k, v) { this.all.set(_dafny$keyOf(k), [k, v]); return this; }
  push([k, v]) { this.updateUnsafe(k, v); }
  slice() { const r = new _dafny$Map(); r.all = new Map(this.all); return r; }
  update(k, v) { return this.slice().updateUnsafe(k, v); }
  [Symbol.iterator]() { return this.all.values(); }
  equals(b) { if (this === b) return true; if (this.length !== b.length) return false; for (const [key, [, v]] of this.all) { const w = b.all.get(key); if (!w || !_dafny$areEqual(v, w[1])) return false; } return true; }
  get Keys() { const r = new _dafny$Set(); for (const [key, [k]] of this.all) r.all.set(key, k); return r; }
  get Values() { const r = new _dafny$Set(); for (const [, v] of this) r.add(v); return r; }
  get Items() { const r = new _dafny$Set(); for (const pair of this) r.add(pair); return r; }
  Merge(b) { const r = this.slice(); for (const [key, pair] of b.all) r.all.set(key, pair); return r; }
  Subtract(keys) { const r = new _dafny$Map(); for (const [key, pair] of this.all) if (!keys.all.has(key)) r.all.set(key, pair); return r; }
  toString() { return "map[" + [...this].map(([k, v]) => _dafny$toString(k) + " := " + _dafny$toString(v)).join(", ") + "]"; }
}
const _dafny$Map$Empty = new _dafny$Map();
const _dafny$Map$Default = _dafny$Map$Empty;

// How often each one is in it is in a pair with it.
class _dafny$MultiSet extends _dafny$All {
  get isMap() { return true; }
  get(x) { const pair = this.all.get(_dafny$keyOf(x)); return pair ? pair[1] : 0; }
  put(key, x, n) { if (n > 0) this.all.set(key, [x, n]); else this.all.delete(key); return this; }
  add(x, n) { return this.put(_dafny$keyOf(x), x, this.get(x).plus(n)); }
  clone() { const r = new _dafny$MultiSet(); r.all = new Map(this.all); return r; }
  update(x, n) { return this.clone().put(_dafny$keyOf(x), x, n); }
  cardinality() { let n = 0; for (const [, m] of this.all.values()) n = n.plus(m); return n; }
  by(b, f) { const r = new _dafny$MultiSet(); for (const [key, [x, n]] of this.all) r.put(key, x, f(n, b.all.get(key)?.[1] ?? 0)); return r; }
  Union(b) { const r = this.clone(); for (const [x, n] of b.all.values()) r.add(x, n); return r; }
  Intersect(b) { return this.by(b, (n, m) => n < m ? n : m); }
  Difference(b) { return this.by(b, (n, m) => n.minus(m)); }
  IsDisjointFrom(b) { return !this.Intersect(b).length; }
  IsSubsetOf(b) { return !this.Difference(b).length; }
  IsProperSubsetOf(b) { return this.IsSubsetOf(b) && this.cardinality() < b.cardinality(); }
  equals(b) { return this.IsSubsetOf(b) && b.IsSubsetOf(this); }
  *[Symbol.iterator]() { for (const [x, n] of this.all.values()) for (let i = 0; i < n; i++) yield x; }
  get Elements() { return this; }
  get UniqueElements() { return [...this.all.values()].map(pair => pair[0]); }
  toString() { return "multiset{" + [...this].map(_dafny$toString).join(", ") + "}"; }
}
const _dafny$MultiSet$FromArray = all => { const r = new _dafny$MultiSet(); for (const x of all) r.add(x, 1); return r; };
const _dafny$MultiSet$fromElements = (...all) => _dafny$MultiSet$FromArray(all);
const _dafny$MultiSet$Empty = new _dafny$MultiSet();
const _dafny$MultiSet$Default = _dafny$MultiSet$Empty;

// ---------------------------------------------------------------- instead of code in Dafny

// Plus.Buffers.Buffer: an array of JavaScript grows by itself.
class Plus_Buffers$Buffer {
  constructor() { this.all = []; this.isTaken = false; }
  __ctor() {}
  own() { if (this.isTaken) { this.all = this.all.slice(); this.isTaken = false; } return this.all; }
  Put(x) { this.own().push(x); }
  PutAll(s) { const all = this.own(); for (let i = 0; i < s.length; i++) all.push(s[i]); }
  PutPart(s, from, to) { this.PutAll(s.slice(from, to)); }
  // The array belongs to the program from now on. Characters become a string.
  Contents() {
    this.isTaken = true;
    return this.all.length && this.all.every(x => typeof x === "string" && x.length === 1) ? this.all.join("") : this.all;
  }
}

// The numbers of Plus.Format.
const Plus_Format$Nat = n => String(n);
const Plus_Format$Int = n => String(n);

// ---------------------------------------------------------------- types, as values

const _dafny$Rtd_bool = { Default: false };
const _dafny$Rtd_codepoint = { Default: "D" };
const _dafny$Rtd_int = { Default: 0 };
const _dafny$Rtd_number = { Default: 0 };
const _dafny$Rtd_ref = { Default: null };
// Dafny passes the class itself for these types.
const _dafny$Seq = { Default: _dafny$Seq$Default };
_dafny$Set.Default = _dafny$Set$Default;
_dafny$Map.Default = _dafny$Map$Default;
_dafny$MultiSet.Default = _dafny$MultiSet$Default;
_dafny$BigRational.Default = _dafny$BigRational$Default;
const _dafny$Rtd_array = { get Default() { return _dafny$Cells(0); } };
const _dafny$Tuple$Default = (...all) => all;
const _dafny$Tuple$Rtd = (...all) => ({ get Default() { return all.map(t => t.Default); } });
const _dafny$NewObject = () => ({ _tname: "object" });
const _dafny$InstanceOfTrait = (x, trait) => x._parentTraits !== undefined && x._parentTraits().includes(trait);

// ---------------------------------------------------------------- loops and what is said

function* _dafny$IntegerRange(a, b) {
  if (a === null) while (true) yield b = b.minus(1);
  for (; b === null || a < b; a = a.plus(1)) yield a;
}
function* _dafny$AllIntegers() { yield 0; for (let i = 1; ; i = i.plus(1)) { yield i; yield -i; } }
function* _dafny$AllUnicodeChars() { for (let i = 0; i < 0x110000; i++) if (_dafny$CodePoint$isCodePoint(i)) yield String.fromCodePoint(i); }
const _dafny$AllBooleans = () => [false, true];
const _dafny$SingleValue = x => [x];
function _dafny$Quantifier(all, isForall, f) { for (const x of all) if (f(x) !== isForall) return !isForall; return isForall; }

class _dafny$HaltException extends Error {}
const _dafny$escapes = { "\n": "\\n", "\r": "\\r", "\t": "\\t", "\0": "\\0", "\\": "\\\\", "'": "\\'", '"': '\\"' };
const _dafny$escaped = s => s.replace(/[\n\r\t\0\\'"]/g, c => _dafny$escapes[c]);
function _dafny$toString(x) {
  // A text of one character is the character here, and so it says 'a' where .NET says ['a']; and a tuple is an array, [1, 2] and not (1, 2).
  if (typeof x === "string") { const all = [...x]; const each = all.map(c => "'" + _dafny$escaped(c) + "'").join(", "); return all.length === 1 ? each : "[" + each + "]"; }
  if (Array.isArray(x)) return "[" + x.map(_dafny$toString).join(", ") + "]";
  return x === null ? "null" : typeof x === "object" && x._tname ? x._tname : String(x);
}
let _dafny$line = "";
function _dafny$print(text) {
  const lines = (_dafny$line + text).split("\n");
  _dafny$line = lines.pop();
  for (const line of lines) console.log(line);
}
