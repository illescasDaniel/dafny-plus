// Sequences for Dafny 4.11 in C#. `dafny-plus build` puts them in place of those that `dafny translate` writes into each program; Dafny itself
// is not changed. They do the same, which scripts/check.sh programs checks by running tools/sequences-check with both. This code
// is trusted, as is the one it replaces.
//
// A program from Dafny spends much of its time reading s[i], which there goes through two calls of an interface. What is different here:
//   - s[i] is a check and a read, at the place of the call;
//   - texts are compared many characters at a time, and not as two objects for each pair of them;
//   - s[i..j] shares the array of s, so that recursion over s[1..] is no longer quadratic;
//   - short sequences are joined at once, and an array that is new is not copied;
//   - the hash of a sequence depends on all of its elements. There, 100,000 e-mail addresses with the same end have one hash, so a map or a set
//     of them compares each with all others.
internal static class _PlusSequences {
  // s[i], without a call through an interface. Every ISequence<T> is a Dafny.Sequence<U>, where U is T, or a class or an interface that is
  // a T as well. Then the fields are at the same places, and reading an element as a T is right.
  [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.AggressiveInlining)]
  public static T Select<T>(this Dafny.ISequence<T> s, uint index) {
    var all = System.Runtime.CompilerServices.Unsafe.As<Dafny.Sequence<T>>(s);
    var array = all.array ?? all.Fill();
    if (index >= (uint)all.count) { Outside(); }
    return System.Runtime.CompilerServices.Unsafe.Add(
      ref System.Runtime.InteropServices.MemoryMarshal.GetArrayDataReference(array), (nint)(uint)all.first + (nint)index);
  }
  [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.AggressiveInlining)]
  public static T Select<T>(this Dafny.ISequence<T> s, int index) { return Select(s, (uint)index); }   // below 0 is far above the end
  [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.AggressiveInlining)]
  public static T Select<T>(this Dafny.ISequence<T> s, ulong index) {
    if (index > int.MaxValue) { Outside(); }
    return Select(s, (uint)index);
  }
  [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.AggressiveInlining)]
  public static T Select<T>(this Dafny.ISequence<T> s, long index) { return Select(s, (ulong)index); }
  public static T Select<T>(this Dafny.ISequence<T> s, System.Numerics.BigInteger index) { return Select(s, (long)index); }
  private static void Outside() { throw new System.IndexOutOfRangeException(); }

  // a[..n] with one copy of these elements, and not one of the whole array before it.
  public static Dafny.ISequence<T> Start<T>(T[] a, long n) {
    return n == 0 ? Dafny.Sequence<T>.Empty
                  : new Dafny.ArraySequence<T>(new System.ReadOnlySpan<T>(a, 0, checked((int)n)).ToArray(), 0, (int)n);
  }
  public static Dafny.ISequence<T> Start<T>(T[] a, ulong n) { return Start(a, checked((long)n)); }
  public static Dafny.ISequence<T> Start<T>(T[] a, System.Numerics.BigInteger n) { return Start(a, (long)n); }
}

namespace Dafny {
  using System;
  using System.Collections;
  using System.Collections.Generic;
  using System.Collections.Immutable;
  using System.Linq;
  using System.Numerics;
  using System.Runtime.CompilerServices;
  using System.Runtime.InteropServices;

  public interface ISequence<out T> : IEnumerable<T> {
    long LongCount { get; }
    int Count { get; }
    [Obsolete("Use CloneAsArray() instead of Elements (both perform a copy).")]
    T[] Elements { get; }
    T[] CloneAsArray();
    IEnumerable<T> UniqueElements { get; }
    bool Contains<G>(G g);
    ISequence<T> Take(long m);
    ISequence<T> Take(ulong n);
    ISequence<T> Take(BigInteger n);
    ISequence<T> Drop(long m);
    ISequence<T> Drop(ulong n);
    ISequence<T> Drop(BigInteger n);
    ISequence<T> Subsequence(long lo, long hi);
    ISequence<T> Subsequence(long lo, ulong hi);
    ISequence<T> Subsequence(long lo, BigInteger hi);
    ISequence<T> Subsequence(ulong lo, long hi);
    ISequence<T> Subsequence(ulong lo, ulong hi);
    ISequence<T> Subsequence(ulong lo, BigInteger hi);
    ISequence<T> Subsequence(BigInteger lo, long hi);
    ISequence<T> Subsequence(BigInteger lo, ulong hi);
    ISequence<T> Subsequence(BigInteger lo, BigInteger hi);
    bool EqualsAux(ISequence<object> other);
    ISequence<U> DowncastClone<U>(Func<T, U> converter);
    string ToVerbatimString(bool asLiteral);
  }

  public abstract class Sequence<T> : ISequence<T> {
    // The elements are array[first .. first + count], and nobody changes them. `array` is null in a concatenation that nobody has read.
    internal T[] array;
    internal readonly int first, count;

    internal Sequence(T[] array, int first, int count) {
      this.array = array;
      this.first = first;
      this.count = count;
    }

    // Makes the array of a concatenation.
    internal virtual T[] Fill() { return array; }

    private ReadOnlySpan<T> All {
      [MethodImpl(MethodImplOptions.AggressiveInlining)]
      get { return new ReadOnlySpan<T>(array ?? Fill(), first, count); }
    }

    // As above: `s` may have elements of a more special type.
    [MethodImpl(MethodImplOptions.AggressiveInlining)]
    private static Sequence<T> Of(ISequence<T> s) { return Unsafe.As<Sequence<T>>(s); }

    public static readonly ISequence<T> Empty = new ArraySequence<T>(new T[0], 0, 0);

    private static readonly TypeDescriptor<ISequence<T>> _TYPE = new Dafny.TypeDescriptor<ISequence<T>>(Empty);
    public static TypeDescriptor<ISequence<T>> _TypeDescriptor() {
      return _TYPE;
    }

    // For an array that is new, and that nobody changes any more.
    private static ISequence<T> Keep(T[] values) { return new ArraySequence<T>(values, 0, values.Length); }

    public static ISequence<T> Create(BigInteger length, System.Func<BigInteger, T> init) {
      var values = new T[(int)length];
      for (int i = 0; i < values.Length; i++) {
        values[i] = init(new BigInteger(i));
      }
      return Keep(values);
    }
    public static ISequence<T> FromArray(T[] values) { return Keep(new ReadOnlySpan<T>(values).ToArray()); }
    public static ISequence<T> FromElements() { return Empty; }
    public static ISequence<T> FromElements(T a) { return Keep(new T[] { a }); }
    public static ISequence<T> FromElements(T a, T b) { return Keep(new T[] { a, b }); }
    public static ISequence<T> FromElements(T a, T b, T c) { return Keep(new T[] { a, b, c }); }
    public static ISequence<T> FromElements(T a, T b, T c, T d) { return Keep(new T[] { a, b, c, d }); }
    public static ISequence<T> FromElements(params T[] values) { return FromArray(values); }
    public static ISequence<char> FromString(string s) { return Sequence<char>.Keep(s.ToCharArray()); }
    public static ISequence<Rune> UnicodeFromString(string s) {
      var runes = new Rune[s.Length];
      int n = 0;
      foreach (var rune in Rune.Enumerate(s)) {
        runes[n++] = rune;
      }
      if (n < runes.Length) { Array.Resize(ref runes, n); }
      return Sequence<Rune>.Keep(runes);
    }

    public static ISequence<ISequence<char>> FromMainArguments(string[] args) {
      Dafny.ISequence<char>[] dafnyArgs = new Dafny.ISequence<char>[args.Length + 1];
      dafnyArgs[0] = Dafny.Sequence<char>.FromString("dotnet");
      for (var i = 0; i < args.Length; i++) {
        dafnyArgs[i + 1] = Dafny.Sequence<char>.FromString(args[i]);
      }

      return Sequence<ISequence<char>>.FromArray(dafnyArgs);
    }
    public static ISequence<ISequence<Rune>> UnicodeFromMainArguments(string[] args) {
      Dafny.ISequence<Rune>[] dafnyArgs = new Dafny.ISequence<Rune>[args.Length + 1];
      dafnyArgs[0] = Dafny.Sequence<Rune>.UnicodeFromString("dotnet");
      for (var i = 0; i < args.Length; i++) {
        dafnyArgs[i + 1] = Dafny.Sequence<Rune>.UnicodeFromString(args[i]);
      }

      return Sequence<ISequence<Rune>>.FromArray(dafnyArgs);
    }

    public ISequence<U> DowncastClone<U>(Func<T, U> converter) {
      if (this is ISequence<U> th) {
        return th;
      }
      var all = All;
      var values = new U[all.Length];
      for (int i = 0; i < all.Length; i++) {
        values[i] = converter(all[i]);
      }
      return Sequence<U>.Keep(values);
    }
    public static ISequence<T> Update(ISequence<T> sequence, long index, T t) {
      var values = Of(sequence).All.ToArray();
      values[index] = t;
      return Keep(values);
    }
    public static ISequence<T> Update(ISequence<T> sequence, ulong index, T t) {
      return Update(sequence, (long)index, t);
    }
    public static ISequence<T> Update(ISequence<T> sequence, BigInteger index, T t) {
      return Update(sequence, (long)index, t);
    }

    // The same as Equals for each pair, but characters are compared as the numbers that they are, many at a time.
    private static bool AreEqual(ReadOnlySpan<T> left, ReadOnlySpan<T> right) {
      if (typeof(T) == typeof(Rune)) { return Numbers(left).SequenceEqual(Numbers(right)); }
      return left.SequenceEqual(right, null);
    }
    private static ReadOnlySpan<int> Numbers(ReadOnlySpan<T> runes) {
      return MemoryMarshal.CreateReadOnlySpan(ref Unsafe.As<T, int>(ref MemoryMarshal.GetReference(runes)), runes.Length);
    }
    public static bool EqualUntil(ISequence<T> left, ISequence<T> right, int n) {
      return AreEqual(Of(left).All.Slice(0, n), Of(right).All.Slice(0, n));
    }
    public static bool IsPrefixOf(ISequence<T> left, ISequence<T> right) {
      int n = left.Count;
      return n <= right.Count && EqualUntil(left, right, n);
    }
    public static bool IsProperPrefixOf(ISequence<T> left, ISequence<T> right) {
      int n = left.Count;
      return n < right.Count && EqualUntil(left, right, n);
    }

    private const int Short = 24;   // up to this length a concatenation is made at once
    public static ISequence<T> Concat(ISequence<T> left, ISequence<T> right) {
      Sequence<T> l = Of(left), r = Of(right);
      if (l.count == 0) {
        return right;
      }
      if (r.count == 0) {
        return left;
      }
      int n = checked(l.count + r.count);
      if (n > Short) { return new ConcatSequence<T>(l, r, n); }
      var values = new T[n];
      l.All.CopyTo(values);
      r.All.CopyTo(new Span<T>(values, l.count, r.count));
      return Keep(values);
    }

    public int Count { get { return count; } }
    public long LongCount { get { return count; } }

    // For externs that only read, as with the runtime of Dafny.
    internal ImmutableArray<T> ImmutableElements {
      get {
        var all = array ?? Fill();
        return ImmutableCollectionsMarshal.AsImmutableArray(count == all.Length ? all : All.ToArray());
      }
    }

    public T[] Elements { get { return CloneAsArray(); } }
    public T[] CloneAsArray() { return All.ToArray(); }

    public IEnumerable<T> UniqueElements {
      get {
        return Set<T>.FromCollection(ImmutableElements).Elements;
      }
    }

    public IEnumerator<T> GetEnumerator() {
      var all = array ?? Fill();
      for (int i = first; i < first + count; i++) {
        yield return all[i];
      }
    }

    IEnumerator IEnumerable.GetEnumerator() {
      return GetEnumerator();
    }

    public bool Equals(ISequence<T> other) {
      return ReferenceEquals(this, other) || (count == other.Count && AreEqual(All, Of(other).All));
    }
    public override bool Equals(object other) {
      if (other is ISequence<T>) {
        return Equals((ISequence<T>)other);
      }
      var th = this as ISequence<object>;
      var oth = other as ISequence<object>;
      if (th != null && oth != null) {
        // see explanation in Set.Equals
        return oth.EqualsAux(th);
      } else {
        return false;
      }
    }
    public bool EqualsAux(ISequence<object> other) {
      var s = other as ISequence<T>;
      if (s != null) {
        return Equals(s);
      } else {
        return false;
      }
    }
    public override int GetHashCode() {
#if DAFNY_PLUS_SERVER
      // Nobody may know which texts have the same hash, or a client could send thousands of these. So texts and bytes have the hash that .NET has
      // for its own texts, with a secret of this run. Other programs go through a set in the same order each time that they run.
      if (typeof(T) == typeof(Rune)) { return string.GetHashCode(MemoryMarshal.Cast<int, char>(Numbers(All))); }
      if (typeof(T) == typeof(byte)) {
        var bytes = MemoryMarshal.CreateReadOnlySpan(ref Unsafe.As<T, byte>(ref MemoryMarshal.GetReference(All)), count);
        return HashCode.Combine(string.GetHashCode(MemoryMarshal.Cast<byte, char>(bytes)), count % 2 == 0 ? -1 : bytes[count - 1]);
      }
#endif
      uint all = (uint)count;
      foreach (var one in All) {
        all = (BitOperations.RotateLeft(all, 5) ^ (uint)Dafny.Helpers.GetHashCode(one)) * 0x9E3779B1;
      }
      return (int)(all ^ (all >> 15));
    }
    public override string ToString() {
      if (typeof(T) == typeof(char)) {
        return string.Concat(this);
      } else {
        return "[" + string.Join(", ", ImmutableElements.Select(Dafny.Helpers.ToString)) + "]";
      }
    }

    public string ToVerbatimString(bool asLiteral) {
      var builder = new System.Text.StringBuilder();
      if (asLiteral) {
        builder.Append('"');
      }
      foreach (var c in this) {
        var rune = (Rune)(object)c;
        if (asLiteral) {
          builder.Append(Helpers.EscapeCharacter(rune));
        } else {
          builder.Append(char.ConvertFromUtf32(rune.Value));
        }
      }
      if (asLiteral) {
        builder.Append('"');
      }
      return builder.ToString();
    }

    public bool Contains<G>(G g) {
      if (g == null || g is T) {
        var t = (T)(object)g;
        return ImmutableElements.Contains(t);
      }
      return false;
    }
    public ISequence<T> Take(long m) {
      return Subsequence(0, m);
    }
    public ISequence<T> Take(ulong n) {
      return Take((long)n);
    }
    public ISequence<T> Take(BigInteger n) {
      return Take((long)n);
    }
    public ISequence<T> Drop(long m) {
      return Subsequence(m, count);
    }
    public ISequence<T> Drop(ulong n) {
      return Drop((long)n);
    }
    public ISequence<T> Drop(BigInteger n) {
      return Drop((long)n);
    }

    // A part uses the array of the whole, unless it is less than an eighth of that: then it is copied, so that a few elements do not keep a
    // large array in memory. So a function that goes through a sequence with s[1..] takes a time that grows as the sequence, not as its square.
    private const int Share = 8;
    public ISequence<T> Subsequence(long lo, long hi) {
      if (lo == 0 && hi == count) {
        return this;
      }
      if (lo < 0 || hi < lo || hi > count) { throw new ArgumentOutOfRangeException(); }
      if (lo == hi) { return Empty; }
      var all = array ?? Fill();
      int start = first + (int)lo, length = (int)(hi - lo);
      return (long)length * Share >= all.Length
        ? new ArraySequence<T>(all, start, length)
        : Keep(new ReadOnlySpan<T>(all, start, length).ToArray());
    }
    public ISequence<T> Subsequence(long lo, ulong hi) {
      return Subsequence(lo, (long)hi);
    }
    public ISequence<T> Subsequence(long lo, BigInteger hi) {
      return Subsequence(lo, (long)hi);
    }
    public ISequence<T> Subsequence(ulong lo, long hi) {
      return Subsequence((long)lo, hi);
    }
    public ISequence<T> Subsequence(ulong lo, ulong hi) {
      return Subsequence((long)lo, (long)hi);
    }
    public ISequence<T> Subsequence(ulong lo, BigInteger hi) {
      return Subsequence((long)lo, (long)hi);
    }
    public ISequence<T> Subsequence(BigInteger lo, long hi) {
      return Subsequence((long)lo, hi);
    }
    public ISequence<T> Subsequence(BigInteger lo, ulong hi) {
      return Subsequence((long)lo, (long)hi);
    }
    public ISequence<T> Subsequence(BigInteger lo, BigInteger hi) {
      return Subsequence((long)lo, (long)hi);
    }
  }

  internal sealed class ArraySequence<T> : Sequence<T> {
    internal ArraySequence(T[] array, int first, int count) : base(array, first, count) { }
    // As in the runtime of Dafny: the first one copies, the second one does not. Externs use both.
    internal ArraySequence(T[] values) : base(new ReadOnlySpan<T>(values).ToArray(), 0, values.Length) { }
    internal ArraySequence(ImmutableArray<T> values) : base(ImmutableCollectionsMarshal.AsArray(values), 0, values.Length) { }
  }

  // Two parts, until somebody reads it. Then it gets an array, and forgets them.
  internal sealed class ConcatSequence<T> : Sequence<T> {
    private volatile Sequence<T> left, right;

    internal ConcatSequence(Sequence<T> left, Sequence<T> right, int count) : base(null, 0, count) {
      this.left = left;
      this.right = right;
    }

    internal override T[] Fill() {
      var values = new T[count];
      int end = count;   // values[end..] is done
      // What comes before that, the last one on top. Of `object`, as an array of Sequence<T> would refuse those of a more special type.
      var before = new Stack<object>();
      before.Push(this);
      while (before.Count > 0) {
        var part = Unsafe.As<Sequence<T>>(before.Pop());
        var made = part.array;
        if (made == null && part is ConcatSequence<T> two) {
          Sequence<T> l = two.left, r = two.right;
          if (l != null && r != null) {
            before.Push(l);
            before.Push(r);
            continue;
          }
          made = System.Threading.Volatile.Read(ref part.array);   // another thread has made it by now: it does that first
        }
        made ??= part.Fill();   // the parts of a concatenation with elements of a more special type
        end -= part.count;
        new ReadOnlySpan<T>(made, part.first, part.count).CopyTo(new Span<T>(values, end, part.count));
      }
      System.Threading.Volatile.Write(ref array, values);
      left = null;
      right = null;
      return values;
    }
  }
}
