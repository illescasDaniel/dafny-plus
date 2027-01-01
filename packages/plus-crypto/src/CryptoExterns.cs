// Externs of Plus.Crypto (Crypto.dfy).
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using DBytes = Dafny.ISequence<byte>;
  using System.Security.Cryptography;

  public static class CryptoExterns {
    private const int NoKey = 0, EcKey = 1, RsaKey = 2;

    // For what has to work on every system: without it there is no honest answer, so the process ends.
    private static T Must<T>(System.Func<T> what) {
      try {
        return what();
      } catch (System.Exception e) {
        System.Environment.FailFast("Plus.Crypto: not available: " + e.Message);
        throw;   // not reached
      }
    }

    // Contract: `length` bytes. Dafny has checked rounds and length.
    public static DBytes Derived(bool isLong, DBytes password, DBytes salt, System.Numerics.BigInteger rounds, System.Numerics.BigInteger length) {
      return Must(() => Interop.Own(Rfc2898DeriveBytes.Pbkdf2(Interop.Read(password), Interop.Read(salt), (int)rounds, isLong ? HashAlgorithmName.SHA512 : HashAlgorithmName.SHA256, (int)length)));
    }

    // Contract: 16 bytes more than the text, and GcmOpened gives the text back.
    public static DBytes GcmSeal(DBytes key, DBytes nonce, DBytes text, DBytes context) {
      return Must(() => {
        var plain = Interop.Read(text);
        var all = new byte[checked(plain.Length + 16)];
        using (var aes = new AesGcm(Interop.Read(key), 16)) {
          aes.Encrypt(Interop.Read(nonce), plain, System.MemoryExtensions.AsSpan(all, 0, plain.Length), System.MemoryExtensions.AsSpan(all, plain.Length), Interop.Read(context));
        }
        return Interop.Own(all);
      });
    }

    public static DBytes GcmOpened(DBytes key, DBytes nonce, DBytes sealed_, DBytes context) {
      byte[] all = Interop.Read(sealed_), k = Interop.Read(key), n = Interop.Read(nonce);
      if (all.Length < 16 || k.Length != 32 || n.Length != 12) { return Dafny.Sequence<byte>.Empty; }
      var plain = new byte[all.Length - 15];
      plain[0] = 1;
      using (var aes = Must(() => new AesGcm(k, 16))) {
        try {
          aes.Decrypt(n, System.MemoryExtensions.AsSpan(all, 0, all.Length - 16), System.MemoryExtensions.AsSpan(all, all.Length - 16), System.MemoryExtensions.AsSpan(plain, 1), Interop.Read(context));
        } catch (CryptographicException) {
          return Dafny.Sequence<byte>.Empty;
        }
      }
      return Interop.Own(plain);
    }

    // Reading a key takes longer than using it. So the keys that were read stay with the bytes they were read from, for as long as these are in use: some for each, since one
    // is for one thread at a time.
    private static readonly System.Runtime.CompilerServices.ConditionalWeakTable<DBytes, System.Collections.Concurrent.ConcurrentBag<AsymmetricAlgorithm>>
      privateKeys = new System.Runtime.CompilerServices.ConditionalWeakTable<DBytes, System.Collections.Concurrent.ConcurrentBag<AsymmetricAlgorithm>>(),
      publicKeys = new System.Runtime.CompilerServices.ConditionalWeakTable<DBytes, System.Collections.Concurrent.ConcurrentBag<AsymmetricAlgorithm>>();

    // As WithRsa and WithEc, for keys in DER.
    private static T WithKey<A, T>(DBytes key, bool isPrivate, System.Func<A> create, System.Func<A, bool> isGood, T none, System.Func<A, T> use) where A : AsymmetricAlgorithm {
      var kept = (isPrivate ? privateKeys : publicKeys).GetOrCreateValue(key);
      A algorithm = null;
      try {
        if (kept.TryTake(out var found)) {
          algorithm = found as A;
          if (algorithm == null) { kept.Add(found); return none; }     // a key of the other kind
        } else {
          algorithm = create();
          Der(key, isPrivate)(algorithm);
          if (!isGood(algorithm)) { algorithm.Dispose(); return none; }
        }
        var result = use(algorithm);
        kept.Add(algorithm);
        return result;
      } catch (System.Exception e) when (IsAboutTheKey(e)) {
        algorithm?.Dispose();
        return none;
      }
    }

    private static T WithRsaKey<T>(DBytes key, bool isPrivate, T none, System.Func<RSA, T> use) { return WithKey(key, isPrivate, RSA.Create, IsGoodRsa, none, use); }
    private static T WithEcKey<T>(DBytes key, bool isPrivate, T none, System.Func<ECDsa, T> use) { return WithKey(key, isPrivate, ECDsa.Create, IsP256, none, use); }
    private static bool IsGoodRsa(RSA rsa) { return rsa.KeySize >= 2048 && rsa.KeySize <= 16384; }

    // What `use` makes of the key, or `none` when it is not one of the kind. Whatever somebody puts into the text, it ends here.
    private static T WithRsa<T>(System.Action<RSA> import, T none, System.Func<RSA, T> use) {
      try {
        using (var rsa = RSA.Create()) {
          import(rsa);
          return IsGoodRsa(rsa) ? use(rsa) : none;
        }
      } catch (System.Exception e) when (IsAboutTheKey(e)) { return none; }
    }

    private static T WithEc<T>(System.Action<ECDsa> import, T none, System.Func<ECDsa, T> use) {
      try {
        using (var ec = ECDsa.Create()) {
          import(ec);
          return IsP256(ec) ? use(ec) : none;
        }
      } catch (System.Exception e) when (IsAboutTheKey(e)) { return none; }
    }

    private static bool IsAboutTheKey(System.Exception e) {
      return e is CryptographicException || e is System.ArgumentException || e is System.FormatException || e is System.PlatformNotSupportedException || e is System.NotSupportedException;
    }

    // Empty when it is none of the two.
    private static DBytes OfEither(System.Action<AsymmetricAlgorithm> import, System.Func<AsymmetricAlgorithm, byte[]> use) {
      var none = Dafny.Sequence<byte>.Empty;
      var asEc = WithEc<DBytes>(import, none, a => Interop.Own(use(a)));
      return asEc.Count > 0 ? asEc : WithRsa<DBytes>(import, none, a => Interop.Own(use(a)));
    }

    private static bool IsP256(ECDsa ec) {
      var curve = ec.ExportParameters(false).Curve;
      return curve.IsNamed && (curve.Oid.Value == "1.2.840.10045.3.1.7" || curve.Oid.FriendlyName == "nistP256" || curve.Oid.FriendlyName == "ECDSA_P256");
    }

    private static System.Action<AsymmetricAlgorithm> Der(DBytes key, bool isPrivate) {
      var bytes = Interop.Read(key);
      return algorithm => {
        int read;
        if (isPrivate) { algorithm.ImportPkcs8PrivateKey(bytes, out read); } else { algorithm.ImportSubjectPublicKeyInfo(bytes, out read); }
        if (read != bytes.Length) { throw new CryptographicException("more than a key"); }
      };
    }

    public static DBytes PublicHalf(DString pem) {
      var text = Interop.ToNet(pem);
      return OfEither(a => a.ImportFromPem(text), a => a.ExportSubjectPublicKeyInfo());
    }

    // With only the public half the export throws, so there is nothing.
    public static DBytes PrivateHalf(DString pem) {
      var text = Interop.ToNet(pem);
      return OfEither(a => a.ImportFromPem(text), a => a.ExportPkcs8PrivateKey());
    }

    public static System.Numerics.BigInteger KindOf(DBytes key, bool isPrivate) {
      return WithEc(Der(key, isPrivate), false, _ => true) ? EcKey : WithRsa(Der(key, isPrivate), false, _ => true) ? RsaKey : NoKey;
    }

    public static DBytes RsaPublic(DBytes modulus, DBytes exponent) {
      var numbers = new RSAParameters { Modulus = Trimmed(Interop.Read(modulus)), Exponent = Trimmed(Interop.Read(exponent)) };
      if (numbers.Modulus.Length == 0 || numbers.Exponent.Length is 0 or > 8) { return Dafny.Sequence<byte>.Empty; }
      return WithRsa<DBytes>(a => a.ImportParameters(numbers), Dafny.Sequence<byte>.Empty, a => Interop.Own(a.ExportSubjectPublicKeyInfo()));
    }

    private static byte[] Trimmed(byte[] number) {
      int zeros = 0;
      while (zeros < number.Length && number[zeros] == 0) { zeros++; }
      return number[zeros..];
    }

    public static DBytes EcPublic(DBytes x, DBytes y) {
      var numbers = new ECParameters { Curve = ECCurve.NamedCurves.nistP256, Q = new ECPoint { X = Interop.Read(x), Y = Interop.Read(y) } };
      return WithEc<DBytes>(a => { numbers.Validate(); a.ImportParameters(numbers); }, Dafny.Sequence<byte>.Empty, a => Interop.Own(a.ExportSubjectPublicKeyInfo()));
    }

    public static DString Generate(bool isRsa) {
      return Must(() => {
        using (AsymmetricAlgorithm key = isRsa ? RSA.Create(3072) : ECDsa.Create(ECCurve.NamedCurves.nistP256)) {
          return Interop.ToDafny(key.ExportPkcs8PrivateKeyPem());
        }
      });
    }

    private const DSASignatureFormat Pair = DSASignatureFormat.IeeeP1363FixedFieldConcatenation;

    public static DBytes Sign(DBytes key, bool isRsa, DBytes message) {
      var bytes = Interop.Read(message);
      return isRsa ? WithRsaKey<DBytes>(key, true, Dafny.Sequence<byte>.Empty, a => Interop.Own(a.SignData(bytes, HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1)))
                   : WithEcKey<DBytes>(key, true, Dafny.Sequence<byte>.Empty, a => Interop.Own(a.SignData(bytes, HashAlgorithmName.SHA256, Pair)));
    }

    public static bool IsSigned(DBytes key, bool isRsa, DBytes message, DBytes signature) {
      byte[] bytes = Interop.Read(message), signed = Interop.Read(signature);
      return isRsa ? WithRsaKey(key, false, false, a => a.VerifyData(bytes, signed, HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1))
                   : signed.Length == 64 && WithEcKey(key, false, false, a => a.VerifyData(bytes, signed, HashAlgorithmName.SHA256, Pair));
    }

    public static DBytes HmacSha1(DBytes key, DBytes message) {
      return Must(() => Interop.Own(HMACSHA1.HashData(Interop.Read(key), Interop.Read(message))));
    }
  }
}
