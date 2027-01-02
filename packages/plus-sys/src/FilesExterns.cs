// Externs of Plus.Files (Files.dfy). Every method catches all exceptions and maps them to
// Plus.Files.Error.
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;
  using DBytes = Dafny.ISequence<byte>;
  using Error = Plus.Files._IError;

  public static class FilesExterns {
    // wantsFile: the operation needs a regular file at `path`, and otherwise a folder, unless it takes both.
    internal static Error Fail(System.Exception e, DString path, bool wantsFile, bool takesBoth = false) {
      string p = null;
      try { p = PathOf(path); } catch (System.Exception) { }
      bool isDirectory = false, isFile = false;
      try { isDirectory = p != null && System.IO.Directory.Exists(p); isFile = p != null && System.IO.File.Exists(p); }
      catch (System.Exception) { }

      if (e is System.Text.DecoderFallbackException) { return Plus.Files.Error.create_InvalidText(path); }
      if (e is System.ObjectDisposedException) { return Plus.Files.Error.create_Closed(path); }
      if (IsFull(e)) { return Plus.Files.Error.create_Other(path, Plus.Files.__default.NoRoom); }
      if (wantsFile && isDirectory) { return Plus.Files.Error.create_IsADirectory(path); }
      if (!wantsFile && isFile && !takesBoth) { return Plus.Files.Error.create_NotADirectory(path); }
      if (e is System.IO.FileNotFoundException || e is System.IO.DirectoryNotFoundException) {
        return Plus.Files.Error.create_NotFound(path);
      }
      if (e is System.UnauthorizedAccessException || e is System.Security.SecurityException) {
        return Plus.Files.Error.create_PermissionDenied(path);
      }
      if (e is System.IO.PathTooLongException || e is System.ArgumentException || e is System.NotSupportedException) {
        return Plus.Files.Error.create_InvalidPath(path);
      }
      return Plus.Files.Error.create_Other(path, Interop.ToDafny(e.Message));
    }

    // ENOSPC and EDQUOT, where .NET gives the number of the system; on Windows the disk is full, or the quota is reached.
    internal static bool IsFull(System.Exception e) {
      if (e is not System.IO.IOException) { return false; }
      if (System.OperatingSystem.IsWindows()) { return e.HResult is unchecked((int)0x80070070) or unchecked((int)0x80070027) or unchecked((int)0x8007050F); }
      return e.HResult == 28 || e.HResult == (System.OperatingSystem.IsLinux() ? 122 : 69);
    }

    internal static string PathOf(DString path) { return SystemInterop.Resolved(Interop.ToNet(path)); }

    private static byte[] ReadAll(string path) {
      try {
        return System.IO.File.ReadAllBytes(path);
      } catch (System.IO.EndOfStreamException) {   // shorter than the system says, as all files below /sys
        using (var stream = new System.IO.FileStream(path, System.IO.FileMode.Open, System.IO.FileAccess.Read, System.IO.FileShare.Read, 0)) {
          var all = new System.IO.MemoryStream();
          stream.CopyTo(all);
          return all.ToArray();
        }
      }
    }

    internal static Std.Wrappers._IResult<_System._ITuple0, Error> Pass() {
      return Std.Wrappers.Result<_System._ITuple0, Error>.create_Success(_System.Tuple0.create());
    }

    public static Std.Wrappers._IResult<DString, Error> ReadText(DString path) {
      try {
        var bytes = ReadAll(PathOf(path));
        var text = new System.ReadOnlySpan<byte>(bytes);
        if (System.MemoryExtensions.StartsWith(text, Interop.Mark)) { text = text.Slice(3); }
        return Std.Wrappers.Result<DString, Error>.create_Success(Interop.ToTextStrictly(text));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<DString, Error>.create_Failure(Fail(e, path, true));
      }
    }

    public static Std.Wrappers._IResult<DBytes, Error> ReadBytes(DString path) {
      try {
        return Std.Wrappers.Result<DBytes, Error>.create_Success(
          Interop.Own(ReadAll(PathOf(path))));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<DBytes, Error>.create_Failure(Fail(e, path, true));
      }
    }

    private static System.IO.FileStream ForWriting(DString path, bool append) {
      var p = PathOf(path);
      return append ? SystemInterop.Appending(p)
        : new System.IO.FileStream(p, System.IO.FileMode.Create, System.IO.FileAccess.Write, System.IO.FileShare.Read, 0);
    }

    private static Std.Wrappers._IResult<_System._ITuple0, Error> Put(DString path, DString text) {
      using (var writer = new Utf8Writer(ForWriting(path, false))) {
        writer.WriteText(text);
      }
      return Pass();
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> WriteText(DString path, DString text) {
      try {
        return Put(path, text);
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e, path, true));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> WriteBytes(DString path, DBytes bytes) {
      try {
        System.IO.File.WriteAllBytes(PathOf(path), Plus.Interop.Read(bytes));
        return Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e, path, true));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> WriteNew(DString path, DBytes bytes) {
      bool isNew = false;
      try {
        var options = new System.IO.FileStreamOptions { Mode = System.IO.FileMode.CreateNew, Access = System.IO.FileAccess.Write, Share = System.IO.FileShare.None, BufferSize = 0 };
        if (!System.OperatingSystem.IsWindows()) { options.UnixCreateMode = System.IO.UnixFileMode.UserRead | System.IO.UnixFileMode.UserWrite; }
        using (var stream = new System.IO.FileStream(PathOf(path), options)) {
          isNew = true;
          stream.Write(Plus.Interop.Read(bytes));
          stream.Flush(true);
        }
        return Pass();
      } catch (System.IO.IOException) when (!isNew && IsThere(path)) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Plus.Files.Error.create_AlreadyExists(path));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e, path, true));
      }
    }

    public static DString Beside(DString path, DString name) {
      try {
        var folder = System.IO.Path.GetDirectoryName(Interop.ToNet(path));
        // "C:a" is in the folder that C: stands for, which "C:\" is not.
        return string.IsNullOrEmpty(folder) ? name : Interop.ToDafny(folder.EndsWith(':') ? folder + Interop.ToNet(name) : System.IO.Path.Join(folder, Interop.ToNet(name)));
      } catch (System.Exception) { return Dafny.Sequence<Dafny.Rune>.Concat(path, name); }
    }

    // An exception in a filter counts as false.
    internal static bool IsThere(DString path) { var p = PathOf(path); return System.IO.Path.Exists(p) || new System.IO.FileInfo(p).LinkTarget != null; }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> Append(DString path, DString text) {
      try {
        // At once, so that others who append to the same file come before or after all of it.
        using (var stream = ForWriting(path, true)) { stream.Write(Utf8Writer.Bytes(text)); }
        return Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e, path, true));
      }
    }

    public static bool Exists(DString path) {
      try {
        return SystemInterop.Exists(Interop.ToNet(path));
      } catch (System.Exception) {
        return false;
      }
    }

    public static bool IsDirectory(DString path) {
      try {
        return System.IO.Directory.Exists(PathOf(path));
      } catch (System.Exception) {
        return false;
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> Delete(DString path) {
      bool isDirectory = false;
      try {
        var p = PathOf(path);
        isDirectory = System.IO.Directory.Exists(p);
        bool isLink = new System.IO.FileInfo(p).LinkTarget != null;
        if (isDirectory) {
          if (!isLink && System.IO.Directory.GetFileSystemEntries(p).Length > 0) {
            return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Plus.Files.Error.create_DirectoryNotEmpty(path));
          }
          System.IO.Directory.Delete(p, false);
        } else {
          System.IO.File.GetAttributes(p);   // says why, when there is nothing; Delete would not
          System.IO.File.Delete(p);
        }
        return Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e, path, !isDirectory));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> Move(DString path, DString to) {
      bool isDirectory = false, isThere = false;
      try {
        string from = PathOf(path), target = PathOf(to);
        isDirectory = System.IO.Directory.Exists(from) && new System.IO.FileInfo(from).LinkTarget == null;
        isThere = isDirectory || System.IO.File.Exists(from) || new System.IO.FileInfo(from).LinkTarget != null;
        if (isDirectory) { System.IO.Directory.Move(from, target); } else { System.IO.File.Move(from, target, true); }
        return Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e, isThere ? to : path, !isDirectory));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> MoveNew(DString path, DString to) {
      bool isDirectory = false, isThere = false;
      try {
        string from = PathOf(path), target = PathOf(to);
        bool isLink = new System.IO.FileInfo(from).LinkTarget != null;
        isDirectory = !isLink && System.IO.Directory.Exists(from);
        isThere = isDirectory || isLink || System.IO.File.Exists(from);
        if (!isThere) { System.IO.File.GetAttributes(from); }   // says why
        if (System.OperatingSystem.IsWindows()) {
          if (isDirectory) { System.IO.Directory.Move(from, target); } else { System.IO.File.Move(from, target, false); }
        } else {
          Unix.MoveNew(from, target, isDirectory, isLink);
        }
        return Pass();
      } catch (System.IO.IOException) when (isThere && IsThere(to)) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Plus.Files.Error.create_AlreadyExists(to));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e, isThere ? to : path, !isDirectory));
      }
    }

    // A move that refuses what is there, as one step of the system. .NET looks first and then renames, and two threads can both find nothing.
    private static class Unix {
      [System.Runtime.InteropServices.DllImport("libc", SetLastError = true)]
      private static extern int renameat2(int folder, byte[] from, int otherFolder, byte[] to, uint flags);   // Linux, glibc 2.28
      [System.Runtime.InteropServices.DllImport("libc", SetLastError = true)]
      private static extern int renamex_np(byte[] from, byte[] to, uint flags);                              // macOS
      [System.Runtime.InteropServices.DllImport("libc", SetLastError = true)]
      private static extern int link(byte[] path, byte[] to);

      private const int NotPermitted = 1, NotThere = 2, Denied = 13, Exists = 17, OtherDisk = 18, NoDirectory = 20, Invalid = 22;

      private static byte[] ForC(string path) => System.Text.Encoding.UTF8.GetBytes(path + "\0");

      private static int Rename(string from, string to) {
        try {
          int done = System.OperatingSystem.IsLinux() ? renameat2(-100, ForC(from), -100, ForC(to), 1)   // AT_FDCWD, RENAME_NOREPLACE
            : renamex_np(ForC(from), ForC(to), 4);                                                        // RENAME_EXCL
          return done == 0 ? 0 : System.Runtime.InteropServices.Marshal.GetLastPInvokeError();
        } catch (System.EntryPointNotFoundException) { return Invalid; }
      }

      private static System.Exception Failed(int error) {
        var message = System.Runtime.InteropServices.Marshal.GetPInvokeErrorMessage(error);
        return error switch {
          NotThere or NoDirectory => new System.IO.DirectoryNotFoundException(message),
          NotPermitted or Denied => new System.UnauthorizedAccessException(message),
          _ => new System.IO.IOException(message, error)
        };
      }

      public static void MoveNew(string from, string to, bool isDirectory, bool isLink) {
        int error = Rename(from, to);
        if (error == 0) { return; }
        // Another disk; or a file system or a system that cannot rename in this way.
        bool cannot = System.OperatingSystem.IsLinux() ? error is Invalid or 38 or 95 : error is Invalid or 45 or 78;
        if (isDirectory && cannot) { throw new System.IO.IOException("this file system cannot move a folder here without the risk of replacing what is there"); }
        if (isDirectory || !(cannot || error == OtherDisk)) { throw Failed(error); }
        if (isLink) {
          System.IO.File.CreateSymbolicLink(to, new System.IO.FileInfo(from).LinkTarget);   // refuses what is there
        } else if (error != OtherDisk && link(ForC(from), ForC(to)) == 0) {
        } else {
          CopyNew(from, to);   // refuses what is there, too
        }
        try { System.IO.File.Delete(from); } catch (System.Exception) {
          System.IO.File.Delete(to);
          throw;
        }
      }
    }

    // A new file at `to`, with who may read and run `from`. Nothing of it stays when this fails.
    private static void CopyNew(string from, string to) {
      using var source = new System.IO.FileStream(from, System.IO.FileMode.Open, System.IO.FileAccess.Read, System.IO.FileShare.Read, 0, System.IO.FileOptions.SequentialScan);
      var options = new System.IO.FileStreamOptions { Mode = System.IO.FileMode.CreateNew, Access = System.IO.FileAccess.Write, Share = System.IO.FileShare.None, BufferSize = 0 };
      if (!System.OperatingSystem.IsWindows()) {
        options.UnixCreateMode = System.IO.File.GetUnixFileMode(source.SafeFileHandle) & (System.IO.UnixFileMode)0x1FF;   // 0777
      }
      var target = new System.IO.FileStream(to, options);
      try {
        using (target) { source.CopyTo(target, 1 << 20); }
      } catch (System.Exception) {
        try { System.IO.File.Delete(to); } catch (System.Exception) { }
        throw;
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> Copy(DString path, DString to) {
      bool isRead = false;
      try {
        string from = PathOf(path), target = PathOf(to);
        using (System.IO.File.OpenHandle(from)) { isRead = true; }
        CopyNew(from, target);
        return Pass();
      } catch (System.IO.IOException e) when (isRead && !IsFull(e) && IsThere(to)) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Plus.Files.Error.create_AlreadyExists(to));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e, isRead ? to : path, true));
      }
    }

    public static Std.Wrappers._IResult<System.Numerics.BigInteger, Error> Size(DString path) {
      try {
        string p = PathOf(path);
        var file = new System.IO.FileInfo(p);
        if (file.LinkTarget != null) { file = (System.IO.FileInfo)file.ResolveLinkTarget(true); }
        long bytes = file.Length;   // fails when there is nothing, or a folder
        if (bytes == 0 && SystemInterop.IsOther(file.FullName)) { throw new System.IO.IOException("this is no regular file"); }
        return Std.Wrappers.Result<System.Numerics.BigInteger, Error>.create_Success(bytes);
      } catch (System.Exception e) {
        return Std.Wrappers.Result<System.Numerics.BigInteger, Error>.create_Failure(Fail(e, path, true));
      }
    }

    public static Std.Wrappers._IResult<System.Numerics.BigInteger, Error> FreeSpace(DString path) {
      try {
        string p = System.IO.Path.GetFullPath(PathOf(path));
        System.IO.File.GetAttributes(p);   // says why, when there is nothing
        long bytes;
        if (System.OperatingSystem.IsWindows()) {
          // DriveInfo only looks at the drive letter, and a folder can have another disk. This one wants a folder.
          string folder = System.IO.Directory.Exists(p) ? p : System.IO.Path.GetDirectoryName(p);
          if (!GetDiskFreeSpaceExW(folder, out ulong free, out _, out _)) {
            throw new System.IO.IOException(System.Runtime.InteropServices.Marshal.GetPInvokeErrorMessage(System.Runtime.InteropServices.Marshal.GetLastPInvokeError()));
          }
          bytes = (long)free;
        } else {
          bytes = new System.IO.DriveInfo(p).AvailableFreeSpace;
        }
        return Std.Wrappers.Result<System.Numerics.BigInteger, Error>.create_Success(bytes);
      } catch (System.Exception e) {
        return Std.Wrappers.Result<System.Numerics.BigInteger, Error>.create_Failure(Fail(e, path, false, true));
      }
    }

    [System.Runtime.InteropServices.DllImport("kernel32", SetLastError = true, CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
    private static extern bool GetDiskFreeSpaceExW(string folder, out ulong freeToUser, out ulong total, out ulong free);

    // Part by part, as the system does it: ".." is taken from where a link before it leads.
    public static Std.Wrappers._IResult<DString, Error> RealPath(DString path) {
      try {
        string text = Interop.ToNet(path);
        if (text == "" || text.Contains('\0')) {
          return Std.Wrappers.Result<DString, Error>.create_Failure(Plus.Files.Error.create_InvalidPath(path));
        }
        string full = System.OperatingSystem.IsWindows() ? System.IO.Path.GetFullPath(text)
          : System.IO.Path.IsPathRooted(text) ? text : System.IO.Path.Join(System.IO.Directory.GetCurrentDirectory(), text);
        var left = new System.Collections.Generic.Stack<string>();
        void Walk(string rest) {
          var parts = rest.Split(new[] { '/', System.IO.Path.DirectorySeparatorChar }, System.StringSplitOptions.RemoveEmptyEntries);
          for (int i = parts.Length - 1; i >= 0; i--) { left.Push(parts[i]); }
        }
        string done = System.IO.Path.GetPathRoot(full);
        Walk(full.Substring(done.Length));
        int links = 0;
        while (left.TryPop(out string name)) {
          if (name == ".") { continue; }
          if (name == "..") { done = System.IO.Path.GetDirectoryName(done) ?? done; continue; }
          string next = System.IO.Path.Join(done, name), target = null;
          try {
            if ((System.IO.File.GetAttributes(next) & System.IO.FileAttributes.ReparsePoint) != 0) { target = new System.IO.FileInfo(next).LinkTarget; }
          } catch (System.IO.FileNotFoundException) { } catch (System.IO.DirectoryNotFoundException) { }
          if (target == null) { done = next; continue; }
          if (++links > 40) {
            return Std.Wrappers.Result<DString, Error>.create_Failure(Plus.Files.Error.create_Other(path, Interop.ToDafny("too many links lead to one another")));
          }
          if (System.IO.Path.IsPathRooted(target)) {
            string root = System.IO.Path.GetPathRoot(target);
            done = System.OperatingSystem.IsWindows() ? System.IO.Path.GetFullPath(root, done) : root;
            target = target.Substring(root.Length);
          }
          Walk(target);
        }
        return Std.Wrappers.Result<DString, Error>.create_Success(Interop.ToDafny(done));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<DString, Error>.create_Failure(Fail(e, path, false, true));
      }
    }

    [System.Runtime.InteropServices.DllImport("libc", SetLastError = true)]
    private static extern int access(byte[] path, int how);

    public static bool CanWriteTo(DString folder) {
      try {
        string p = PathOf(folder);
        if (p.Contains('\0') || !System.IO.Directory.Exists(p)) { return false; }
        if (!System.OperatingSystem.IsWindows()) { return access(System.Text.Encoding.UTF8.GetBytes(p + "\0"), 2 | 1) == 0; }   // W_OK | X_OK
        // Only trying tells what the access lists of Windows allow.
        using (new System.IO.FileStream(System.IO.Path.Join(p, System.IO.Path.GetRandomFileName()), System.IO.FileMode.CreateNew,
          System.IO.FileAccess.Write, System.IO.FileShare.None, 0, System.IO.FileOptions.DeleteOnClose)) { }
        return true;
      } catch (System.Exception) { return false; }
    }

    public static Std.Wrappers._IResult<_System._ITuple4<System.Numerics.BigInteger, System.Numerics.BigInteger, System.Numerics.BigInteger, System.Numerics.BigInteger>, Error>
        Measure(DString folder, Dafny.ISequence<DString> extensions, Dafny.ISequence<DString> skipped) {
      try {
        var wanted = new System.Collections.Generic.List<string>();
        foreach (var e in extensions.CloneAsArray()) { wanted.Add("." + Interop.ToNet(e)); }
        var left_out = new System.Collections.Generic.HashSet<string>(System.StringComparer.Ordinal);
        foreach (var name in skipped.CloneAsArray()) { left_out.Add(Interop.ToNet(name)); }
        var options = new System.IO.EnumerationOptions { RecurseSubdirectories = false, AttributesToSkip = 0, IgnoreInaccessible = false };
        long files = 0, bytes = 0, matching = 0, closed = 0;
        string top = Exact(PathOf(folder));
        var left = new System.Collections.Generic.Stack<string>();
        left.Push(top);
        while (left.Count > 0) {
          string place = left.Pop();
          try {
            var entries = new System.IO.Enumeration.FileSystemEnumerable<(string Inner, long Size, bool Matches)>(place,
              (ref System.IO.Enumeration.FileSystemEntry entry) => {
                if (entry.IsDirectory) { return (left_out.Contains(entry.FileName.ToString()) ? null : entry.ToFullPath(), -1, false); }
                bool matches = false;
                foreach (var end in wanted) {
                  matches |= entry.FileName.Length > end.Length && System.MemoryExtensions.EndsWith(entry.FileName, end, System.StringComparison.OrdinalIgnoreCase);
                }
                return (null, entry.Length, matches);
              }, options) {
              ShouldIncludePredicate = (ref System.IO.Enumeration.FileSystemEntry entry) =>
                !IsLink(ref entry) && (System.OperatingSystem.IsWindows() || entry.IsDirectory || entry.Length != 0 || !SystemInterop.IsOther(entry.ToFullPath()))
            };
            foreach (var (inner, size, matches) in entries) {
              if (size < 0) { if (inner != null) { left.Push(inner); } continue; }
              files++;
              bytes += size;
              if (matches) { matching++; }
            }
          } catch (System.UnauthorizedAccessException) when (place != top) {
            closed++;
          } catch (System.IO.DirectoryNotFoundException) when (place != top) { }   // gone since it was listed
        }
        return Std.Wrappers.Result<_System._ITuple4<System.Numerics.BigInteger, System.Numerics.BigInteger, System.Numerics.BigInteger, System.Numerics.BigInteger>, Error>.create_Success(
          _System.Tuple4<System.Numerics.BigInteger, System.Numerics.BigInteger, System.Numerics.BigInteger, System.Numerics.BigInteger>.create(files, bytes, matching, closed));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple4<System.Numerics.BigInteger, System.Numerics.BigInteger, System.Numerics.BigInteger, System.Numerics.BigInteger>, Error>.create_Failure(Fail(e, folder, false));
      }
    }

    private const int MostPumped = 1 << 20;

    public static Std.Wrappers._IResult<System.Numerics.BigInteger, Error> Pump(Plus.Files.ByteReader from, Plus.Files.Writer to, System.Numerics.BigInteger most) {
      var buffer = System.Buffers.ArrayPool<byte>.Shared.Rent(MostPumped);
      var path = from.path;   // whose fault it is
      try {
        lock (from) {
          lock (to) {
            int count = from.stream.Read(buffer, 0, most > MostPumped ? MostPumped : System.Math.Max(1, (int)most));
            path = to.path;
            to.writer.Flush();   // what was written before comes first; a closed writer says so here
            to.stream.Write(buffer, 0, count);
            return Std.Wrappers.Result<System.Numerics.BigInteger, Error>.create_Success(count);
          }
        }
      } catch (System.Exception e) {
        return Std.Wrappers.Result<System.Numerics.BigInteger, Error>.create_Failure(Fail(e, path, true));
      } finally {
        System.Buffers.ArrayPool<byte>.Shared.Return(buffer);
      }
    }

    public static Std.Wrappers._IResult<Plus.Files.Writer, Error> OpenNew(DString path, bool onlyMine) {
      bool isNew = false;
      try {
        var options = new System.IO.FileStreamOptions { Mode = System.IO.FileMode.CreateNew, Access = System.IO.FileAccess.Write, Share = System.IO.FileShare.Read, BufferSize = 0 };
        if (onlyMine && !System.OperatingSystem.IsWindows()) { options.UnixCreateMode = System.IO.UnixFileMode.UserRead | System.IO.UnixFileMode.UserWrite; }
        var stream = new System.IO.FileStream(PathOf(path), options);
        isNew = true;
        return Std.Wrappers.Result<Plus.Files.Writer, Error>.create_Success(Writing(path, stream));
      } catch (System.IO.IOException e) when (!isNew && !IsFull(e) && IsThere(path)) {
        return Std.Wrappers.Result<Plus.Files.Writer, Error>.create_Failure(Plus.Files.Error.create_AlreadyExists(path));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Plus.Files.Writer, Error>.create_Failure(Fail(e, path, true));
      }
    }

    internal static Plus.Files.Writer Writing(DString path, System.IO.Stream stream) {
      return new Plus.Files.Writer { path = path, stream = stream, writer = new Plus.Utf8Writer(stream) };
    }

    public static Std.Wrappers._IResult<Std.Wrappers._IOption<Plus.Files.Held>, Error> Hold(DString path) {
      try {
        // flock on Linux and macOS.
        var stream = new System.IO.FileStream(PathOf(path), System.IO.FileMode.OpenOrCreate, System.IO.FileAccess.ReadWrite, System.IO.FileShare.None, 0);
        return Std.Wrappers.Result<Std.Wrappers._IOption<Plus.Files.Held>, Error>.create_Success(
          Std.Wrappers.Option<Plus.Files.Held>.create_Some(new Plus.Files.Held { stream = stream }));
      } catch (System.IO.IOException e) when (IsHeld(e.HResult)) {
        return Std.Wrappers.Result<Std.Wrappers._IOption<Plus.Files.Held>, Error>.create_Success(
          Std.Wrappers.Option<Plus.Files.Held>.create_None());
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Std.Wrappers._IOption<Plus.Files.Held>, Error>.create_Failure(Fail(e, path, true));
      }
    }

    // EWOULDBLOCK, or a sharing violation.
    private static bool IsHeld(int error) {
      return System.OperatingSystem.IsWindows() ? error == unchecked((int)0x80070020) : error == (System.OperatingSystem.IsLinux() ? 11 : 35);
    }

    public static Std.Wrappers._IResult<Dafny.ISequence<DString>, Error> List(DString path) {
      try {
        var entries = System.IO.Directory.GetFileSystemEntries(PathOf(path));
        var names = new DString[entries.Length];
        for (int i = 0; i < entries.Length; i++) {
          names[i] = Interop.ToDafny(System.IO.Path.GetFileName(entries[i]));
        }
        System.Array.Sort(names, CompareCodePoints);
        return Std.Wrappers.Result<Dafny.ISequence<DString>, Error>.create_Success(
          Plus.Interop.Own(names));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Dafny.ISequence<DString>, Error>.create_Failure(Fail(e, path, false));
      }
    }

    public static Std.Wrappers._IResult<Plus.Files._IInfo, Error> About(DString path) {
      try {
        string p = PathOf(path);
        var kind = System.IO.File.GetAttributes(p);   // of the link itself; fails when there is nothing
        bool isDirectory = (kind & System.IO.FileAttributes.Directory) != 0;
        System.IO.FileSystemInfo about = isDirectory ? new System.IO.DirectoryInfo(p) : new System.IO.FileInfo(p);
        string target = about.LinkTarget;
        bool isExecutable = !System.OperatingSystem.IsWindows() && !isDirectory && (about.UnixFileMode & System.IO.UnixFileMode.UserExecute) != 0;
        long size = isDirectory ? 0 : ((System.IO.FileInfo)about).Length;
        return Std.Wrappers.Result<Plus.Files._IInfo, Error>.create_Success(Plus.Files.Info.create(
          size, new System.DateTimeOffset(about.LastWriteTimeUtc).ToUnixTimeMilliseconds(), isDirectory, isExecutable,
          target == null ? Std.Wrappers.Option<DString>.create_None() : Std.Wrappers.Option<DString>.create_Some(Interop.ToDafny(target)),
          size == 0 && !isDirectory && target == null && SystemInterop.IsOther(p)));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Plus.Files._IInfo, Error>.create_Failure(Fail(e, path, false, true));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> SetModified(DString path, System.Numerics.BigInteger milliseconds) {
      try {
        System.IO.File.SetLastWriteTimeUtc(PathOf(path), System.DateTimeOffset.FromUnixTimeMilliseconds((long)milliseconds).UtcDateTime);
        return Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e, path, false, true));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> SetExecutable(DString path, bool isExecutable) {
      try {
        if (!System.OperatingSystem.IsWindows()) {
          string p = PathOf(path);
          int mode = (int)System.IO.File.GetUnixFileMode(p);
          int run = (mode & 0x124) >> 2;   // for whoever can read it
          System.IO.File.SetUnixFileMode(p, (System.IO.UnixFileMode)(isExecutable ? mode | run : mode & ~0x49));
        }
        return Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e, path, false, true));
      }
    }

    // The files, and the folders that are closed to this program. One folder after the other: the walk of .NET through all of them does not say which one it left out.
    public static Std.Wrappers._IResult<_System._ITuple2<Dafny.ISequence<DString>, Dafny.ISequence<DString>>, Error> Tree(DString folder) {
      try {
        string root = PathOf(folder), below = Exact(root);
        var options = new System.IO.EnumerationOptions { RecurseSubdirectories = false, AttributesToSkip = 0, IgnoreInaccessible = false };
        var files = new System.Collections.Generic.List<DString>();
        var closed = new System.Collections.Generic.List<DString>();
        var left = new System.Collections.Generic.Stack<string>();
        left.Push("");
        while (left.Count > 0) {
          string inside = left.Pop();   // "" or "src/a/"
          string place = inside == "" ? root : System.IO.Path.Join(below, inside.Replace('/', System.IO.Path.DirectorySeparatorChar));
          try {
            var entries = new System.IO.Enumeration.FileSystemEnumerable<(string Name, bool IsFolder)>(place,
              (ref System.IO.Enumeration.FileSystemEntry entry) => (entry.FileName.ToString(), entry.IsDirectory && !IsLink(ref entry)), options) {
              ShouldIncludePredicate = (ref System.IO.Enumeration.FileSystemEntry entry) => System.OperatingSystem.IsWindows() || IsLink(ref entry) || entry.IsDirectory || entry.Length != 0 || !SystemInterop.IsOther(entry.ToFullPath())
            };
            foreach (var (name, isFolder) in entries) {
              if (isFolder) { left.Push(inside + name + "/"); } else { files.Add(Interop.ToDafny(inside + name)); }
            }
          } catch (System.UnauthorizedAccessException) when (inside != "") {
            closed.Add(Interop.ToDafny(inside[..^1]));
          } catch (System.IO.DirectoryNotFoundException) when (inside != "") { }   // gone since it was listed
        }
        files.Sort(CompareCodePoints);
        closed.Sort(CompareCodePoints);
        return Std.Wrappers.Result<_System._ITuple2<Dafny.ISequence<DString>, Dafny.ISequence<DString>>, Error>.create_Success(
          _System.Tuple2<Dafny.ISequence<DString>, Dafny.ISequence<DString>>.create(Interop.Own(files.ToArray()), Interop.Own(closed.ToArray())));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple2<Dafny.ISequence<DString>, Dafny.ISequence<DString>>, Error>.create_Failure(Fail(e, folder, false));
      }
    }

    // On Windows, the folder as a path that the system takes as it is, with \\?\ in front. Without that, the names below it would be changed on the way: "a." is
    // then "a", so another folder is read or none, and what is below "C:" is looked for at the top of the disk.
    private static string Exact(string root) {
      if (!System.OperatingSystem.IsWindows()) { return root; }
      string full = System.IO.Path.GetFullPath(root);
      bool Begins(string with) { return full.StartsWith(with, System.StringComparison.Ordinal); }
      if (Begins(@"\\?\") || Begins(@"\??\")) { return full; }
      if (Begins(@"\\.\")) { return @"\\?\" + full.Substring(4); }
      return Begins(@"\\") ? @"\\?\UNC\" + full.Substring(2) : @"\\?\" + full;
    }

    private static bool IsLink(ref System.IO.Enumeration.FileSystemEntry entry) {
      // Windows has more things of this kind, such as folders that are still in a cloud: those are no links, and LinkTarget is null. It is null, too, when it cannot be found out.
      if ((entry.Attributes & System.IO.FileAttributes.ReparsePoint) == 0) { return false; }
      if (!System.OperatingSystem.IsWindows()) { return true; }
      return entry.ToFileSystemInfo().LinkTarget != null;
    }

    private static int CompareCodePoints(DString a, DString b) {
      long n = System.Math.Min(a.LongCount, b.LongCount);
      for (long i = 0; i < n; i++) {
        int c = a.Select(i).Value.CompareTo(b.Select(i).Value);
        if (c != 0) { return c; }
      }
      return a.LongCount.CompareTo(b.LongCount);
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> CreateDirectory(DString path) {
      try {
        System.IO.Directory.CreateDirectory(SystemInterop.Resolved(Interop.ToNet(path), true));
        return Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e, path, false));
      }
    }
  
    private const System.IO.UnixFileMode Mine = System.IO.UnixFileMode.UserRead | System.IO.UnixFileMode.UserWrite | System.IO.UnixFileMode.UserExecute;

    public static Std.Wrappers._IResult<_System._ITuple0, Error> CreatePrivate(DString path) {
      if (System.OperatingSystem.IsWindows()) { return CreateDirectory(path); }
      try {
        // .NET gives the mode to the last folder only, and to others the usual one.
        var missing = new System.Collections.Generic.Stack<string>();
        for (string? p = System.IO.Path.GetFullPath(SystemInterop.Resolved(Interop.ToNet(path), true)); p != null && !System.IO.Directory.Exists(p); p = System.IO.Path.GetDirectoryName(p)) { missing.Push(p); }
        while (missing.TryPop(out string? p)) {
          System.IO.Directory.CreateDirectory(p, Mine);
          System.IO.File.SetUnixFileMode(p, Mine);   // somebody else can have made it just now: then this fails when it is not ours
        }
        return Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e, path, false));
      }
    }

    public static Std.Wrappers._IResult<_System._ITuple0, Error> DeleteFolder(DString path) {
      try {
        var p = System.IO.Path.TrimEndingDirectorySeparator(PathOf(path));   // with it, a link would be what it leads to
        System.IO.File.GetAttributes(p);   // says why, when there is nothing
        bool isRoot = System.IO.Path.GetDirectoryName(System.IO.Path.GetFullPath(p)) == null;
        if (isRoot || !System.IO.Directory.Exists(p) || new System.IO.FileInfo(p).LinkTarget != null) {
          return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(isRoot ? Plus.Files.Error.create_InvalidPath(path) : Plus.Files.Error.create_NotADirectory(path));
        }
        System.IO.Directory.Delete(p, true);
        return Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, Error>.create_Failure(Fail(e, path, false));
      }
    }

    public static Std.Wrappers._IResult<DString, Error> MakeTemporary() {
      try {
        return Std.Wrappers.Result<DString, Error>.create_Success(Interop.ToDafny(System.IO.Directory.CreateTempSubdirectory().FullName));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<DString, Error>.create_Failure(Fail(e, Interop.ToDafny(System.IO.Path.GetTempPath()), false));
      }
    }

    public static Std.Wrappers._IResult<Plus.Files.Reader, Error> OpenRead(DString path) {
      try {
        var stream = new System.IO.FileStream(PathOf(path), System.IO.FileMode.Open,
                                              System.IO.FileAccess.Read, System.IO.FileShare.Read, 0);
        var reader = new Plus.Files.Reader();
        reader.path = path;
        reader.reader = new Plus.Utf8Reader(stream, true);
        return Std.Wrappers.Result<Plus.Files.Reader, Error>.create_Success(reader);
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Plus.Files.Reader, Error>.create_Failure(Fail(e, path, true));
      }
    }

    public static Std.Wrappers._IResult<Plus.Files.ByteReader, Error> OpenBytes(DString path) { return OpenThrough(path, file => file); }

    // For what unpacks a file as it is read: `through` gets the file, and what it returns closes it.
    internal static Std.Wrappers._IResult<Plus.Files.ByteReader, Error> OpenThrough(DString path, System.Func<System.IO.Stream, System.IO.Stream> through) {
      System.IO.Stream file = null;
      try {
        file = new System.IO.FileStream(PathOf(path), System.IO.FileMode.Open, System.IO.FileAccess.Read, System.IO.FileShare.Read);
        return Std.Wrappers.Result<Plus.Files.ByteReader, Error>.create_Success(new Plus.Files.ByteReader { path = path, stream = through(file) });
      } catch (System.Exception e) {
        file?.Dispose();
        return Std.Wrappers.Result<Plus.Files.ByteReader, Error>.create_Failure(Fail(e, path, true));
      }
    }

    public static Std.Wrappers._IResult<Plus.Files.PartReader, Error> OpenParts(DString path) {
      Microsoft.Win32.SafeHandles.SafeFileHandle file = null;
      try {
        file = System.IO.File.OpenHandle(PathOf(path), System.IO.FileMode.Open, System.IO.FileAccess.Read, System.IO.FileShare.Read, System.IO.FileOptions.RandomAccess);
        System.IO.RandomAccess.GetLength(file);   // fails for a pipe, which has only one place to read at
        return Std.Wrappers.Result<Plus.Files.PartReader, Error>.create_Success(new Plus.Files.PartReader { path = path, file = file });
      } catch (System.Exception e) {
        file?.Dispose();
        return Std.Wrappers.Result<Plus.Files.PartReader, Error>.create_Failure(
          e is System.NotSupportedException ? Plus.Files.Error.create_Other(path, Interop.ToDafny(e.Message)) : Fail(e, path, true));
      }
    }

    private static Std.Wrappers._IResult<Plus.Files.Writer, Error> Open(DString path, bool append) {
      try {
        return Std.Wrappers.Result<Plus.Files.Writer, Error>.create_Success(Writing(path, ForWriting(path, append)));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Plus.Files.Writer, Error>.create_Failure(Fail(e, path, true));
      }
    }

    public static Std.Wrappers._IResult<Plus.Files.Writer, Error> OpenWrite(DString path) {
      return Open(path, false);
    }

    public static Std.Wrappers._IResult<Plus.Files.Writer, Error> OpenAppend(DString path) {
      return Open(path, true);
    }
  }
}

// The other half of the classes Dafny generates for `Reader` and `Writer` in module Plus.Files.
namespace Plus.Files {
  using DString = Dafny.ISequence<Dafny.Rune>;

  public partial class Reader {
    internal DString path;
    internal Plus.Utf8Reader reader;

    // Synchronized: handlers that run in parallel can share a file.
    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<Std.Wrappers._IOption<DString>, _IError> ReadLine() {
      try {
        var line = reader.ReadLine();
        return Std.Wrappers.Result<Std.Wrappers._IOption<DString>, _IError>.create_Success(
          line == null ? Std.Wrappers.Option<DString>.create_None() : Std.Wrappers.Option<DString>.create_Some(line));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Std.Wrappers._IOption<DString>, _IError>.create_Failure(
          Plus.FilesExterns.Fail(e, path, true));
      }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<_System._ITuple0, _IError> Close() {
      try {
        reader.Dispose();
        return Plus.FilesExterns.Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Plus.FilesExterns.Fail(e, path, true));
      }
    }
  }

  public partial class ByteReader {
    private const int Most = 1 << 20;   // in one call, whatever is asked for
    internal DString path;
    internal System.IO.Stream stream;

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public System.Numerics.BigInteger Length() {
      try { return stream.CanSeek ? stream.Length : 0; } catch (System.Exception) { return 0; }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<Dafny.ISequence<byte>, _IError> Read(System.Numerics.BigInteger most) {
      try {
        var bytes = new byte[most > Most ? Most : System.Math.Max(1, (int)most)];
        int count = stream.Read(bytes, 0, bytes.Length);
        return Std.Wrappers.Result<Dafny.ISequence<byte>, _IError>.create_Success(
          count == bytes.Length ? Plus.Interop.Own(bytes) : Plus.Interop.ToDafny(bytes, 0, count));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Dafny.ISequence<byte>, _IError>.create_Failure(Plus.FilesExterns.Fail(e, path, true));
      }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<_System._ITuple0, _IError> Close() {
      try {
        stream.Dispose();
        return Plus.FilesExterns.Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Plus.FilesExterns.Fail(e, path, true));
      }
    }
  }

  // Without a lock: there is no position that threads could share, and the handle stays open until the last read has ended.
  public partial class PartReader {
    internal DString path;
    internal Microsoft.Win32.SafeHandles.SafeFileHandle file;

    public System.Numerics.BigInteger Length() {
      try { return System.IO.RandomAccess.GetLength(file); } catch (System.Exception) { return 0; }
    }

    public Std.Wrappers._IResult<Dafny.ISequence<byte>, _IError> ReadAt(System.Numerics.BigInteger offset, System.Numerics.BigInteger most) {
      try {
        long length = System.IO.RandomAccess.GetLength(file);
        if (offset >= length || most == 0) { return Std.Wrappers.Result<Dafny.ISequence<byte>, _IError>.create_Success(Dafny.Sequence<byte>.Empty); }
        long from = (long)offset;
        var size = System.Numerics.BigInteger.Min(most, length - from);
        if (size > System.Array.MaxLength) {
          return Std.Wrappers.Result<Dafny.ISequence<byte>, _IError>.create_Failure(Plus.Files.Error.create_Other(path, Plus.Interop.ToDafny("so many bytes do not fit into memory at once")));
        }
        var bytes = System.GC.AllocateUninitializedArray<byte>((int)size);
        int count = 0;
        for (int n; count < bytes.Length && (n = System.IO.RandomAccess.Read(file, new System.Span<byte>(bytes, count, bytes.Length - count), from + count)) > 0; ) { count += n; }
        return Std.Wrappers.Result<Dafny.ISequence<byte>, _IError>.create_Success(count == bytes.Length ? Plus.Interop.Own(bytes) : Plus.Interop.ToDafny(bytes, 0, count));
      } catch (System.Exception e) {
        return Std.Wrappers.Result<Dafny.ISequence<byte>, _IError>.create_Failure(Plus.FilesExterns.Fail(e, path, true));
      }
    }

    public Std.Wrappers._IResult<_System._ITuple0, _IError> Close() {
      try {
        file.Dispose();
        return Plus.FilesExterns.Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Plus.FilesExterns.Fail(e, path, true));
      }
    }
  }

  public partial class Held {
    internal System.IO.FileStream stream;

    public void Release() {
      try { stream?.Dispose(); } catch (System.Exception) { }
    }
  }

  public partial class Writer {
    internal DString path;
    internal Plus.Utf8Writer writer;
    internal System.IO.Stream stream;   // that of the writer, for Pump

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<_System._ITuple0, _IError> Write(DString text) {
      try {
        writer.WriteText(text);
        return Plus.FilesExterns.Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Plus.FilesExterns.Fail(e, path, true));
      }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<_System._ITuple0, _IError> WriteBytes(Dafny.ISequence<byte> bytes) {
      try {
        writer.WriteBytes(Plus.Interop.Read(bytes));
        return Plus.FilesExterns.Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Plus.FilesExterns.Fail(e, path, true));
      }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<_System._ITuple0, _IError> Flush() {
      try {
        writer.Flush();
        return Plus.FilesExterns.Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Plus.FilesExterns.Fail(e, path, true));
      }
    }

    [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.Synchronized)]
    public Std.Wrappers._IResult<_System._ITuple0, _IError> Close() {
      try {
        writer.Dispose();
        return Plus.FilesExterns.Pass();
      } catch (System.Exception e) {
        return Std.Wrappers.Result<_System._ITuple0, _IError>.create_Failure(Plus.FilesExterns.Fail(e, path, true));
      }
    }
  }
}
