// The externs of SequencesCheck.dfy.
public static class SequencesCheckThreads {
  public static System.Numerics.BigInteger Hash(Dafny.ISequence<Dafny.Rune> text) { return text.GetHashCode(); }

  // Several threads read the same sequence for the first time, at the same moment. The sum of its elements, or -1 when they do not agree.
  public static System.Numerics.BigInteger SumTogether(Dafny.ISequence<System.Numerics.BigInteger> all, Dafny.ISequence<System.Numerics.BigInteger> part) {
    const int Count = 8;
    var sums = new System.Numerics.BigInteger[Count];
    var hashes = new int[Count];
    using var start = new System.Threading.Barrier(Count);
    var threads = new System.Threading.Thread[Count];
    for (int t = 0; t < Count; t++) {
      int me = t;
      threads[t] = new System.Threading.Thread(() => {
        start.SignalAndWait();
        var mine = me % 2 == 0 ? all : part;   // which is in the middle of the other one
        hashes[me] = mine.GetHashCode();
        System.Numerics.BigInteger sum = 0;
        for (int i = 0; i < all.Count; i++) { sum += all.Select(i); }
        for (int i = part.Count - 1; i >= 0; i--) { sum += part.Select(i); }
        sums[me] = sum;
      });
      threads[t].Start();
    }
    foreach (var thread in threads) { thread.Join(); }
    for (int t = 1; t < Count; t++) {
      if (sums[t] != sums[0] || hashes[t] != hashes[t % 2]) { return -1; }
    }
    return sums[0];
  }
}
