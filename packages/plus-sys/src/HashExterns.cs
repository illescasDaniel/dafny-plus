// Externs of Plus.Hash (Hash.dfy).
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using DBytes = Dafny.ISequence<byte>;
  using FileError = Plus.Files._IError;

  public static class HashExterns {
    // Contract: 32 bytes. Without a SHA-256 there is no honest answer, so the process ends.
    private static DBytes Digest(System.Func<byte[]> compute) {
      try {
        return Interop.Own(compute());
      } catch (System.Exception e) {
        System.Environment.FailFast("Plus.Hash: SHA-256 is not available: " + e.Message);
        throw;   // not reached
      }
    }

    public static DBytes Sha256(DBytes bytes) {
      return Digest(() => System.Security.Cryptography.SHA256.HashData(Interop.Read(bytes)));
    }

    public static DBytes HmacSha256(DBytes key, DBytes bytes) {
      return Digest(() => System.Security.Cryptography.HMACSHA256.HashData(Interop.Read(key), Interop.Read(bytes)));
    }

    public static Std.Wrappers._IResult<DBytes, FileError> Sha256OfFile(DString path) {
      try {
        using (var stream = new System.IO.FileStream(FilesExterns.PathOf(path), System.IO.FileMode.Open,
                                                     System.IO.FileAccess.Read)) {
          return Std.Wrappers.Result<DBytes, FileError>.create_Success(
            Interop.Own(System.Security.Cryptography.SHA256.HashData(stream)));
        }
      } catch (System.Exception e) {
        return Std.Wrappers.Result<DBytes, FileError>.create_Failure(FilesExterns.Fail(e, path, true));
      }
    }
  }
}
