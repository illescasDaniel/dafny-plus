// Externs of Plus.Random (Random.dfy). A failure is answered with a value that the caller refuses.
namespace Plus {
  public static class RandomExterns {
    public static Dafny.ISequence<byte> Draw(System.Numerics.BigInteger count) {
      try {
        var bytes = new byte[(int)count];
        System.Security.Cryptography.RandomNumberGenerator.Fill(bytes);
        return Interop.ToDafny(bytes);
      } catch (System.Exception) {
        return Interop.ToDafny(new byte[0]);
      }
    }

    // Draws as many bits as bound - 1 has until the number is below the bound: two tries on average at worst.
    public static System.Numerics.BigInteger DrawBelow(System.Numerics.BigInteger bound) {
      try {
        if (bound <= int.MaxValue) {
          return System.Security.Cryptography.RandomNumberGenerator.GetInt32((int)bound);
        }
        long bits = (long)(bound - 1).GetBitLength();
        var bytes = new byte[(bits + 7) / 8];
        var mask = (byte)(0xFF >> (int)(bytes.Length * 8L - bits));
        while (true) {
          System.Security.Cryptography.RandomNumberGenerator.Fill(bytes);
          bytes[bytes.Length - 1] &= mask;
          var n = new System.Numerics.BigInteger(bytes, isUnsigned: true, isBigEndian: false);
          if (n < bound) { return n; }
        }
      } catch (System.Exception) {
        return bound;
      }
    }
  }
}
