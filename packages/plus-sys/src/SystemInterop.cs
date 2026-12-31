// What the system does and .NET hides: output that nobody reads any more, appending by several programs, paths with "..". Not an extern itself.
// Everything here has another way on Windows, which has no such functions.
namespace Plus {
  using Marshal = System.Runtime.InteropServices.Marshal;

  internal static class SystemInterop {
    internal const int BrokenPipe = 32, BadDescriptor = 9;   // errno, on Linux and macOS
    private const int Interrupted = 4, NotFound = 2, NoDirectory = 20, Denied = 13;

    [System.Runtime.InteropServices.DllImport("libc", SetLastError = true)]
    private static extern nint write(int file, ref byte bytes, nint count);
    [System.Runtime.InteropServices.DllImport("libc", SetLastError = true)]
    private static extern int poll(ref long files, nint count, int milliseconds);
    [System.Runtime.InteropServices.DllImport("libc", SetLastError = true)]
    private static extern int fcntl(int file, int command, int argument);
    [System.Runtime.InteropServices.DllImport("libc", SetLastError = true)]
    private static extern int access(byte[] path, int how);
    [System.Runtime.InteropServices.DllImport("libc", SetLastError = true)]
    private static extern System.IntPtr realpath(byte[] path, System.IntPtr buffer);
    [System.Runtime.InteropServices.DllImport("libc")]
    private static extern System.IntPtr signal(int number, System.IntPtr handler);
    [System.Runtime.InteropServices.DllImport("libc")]
    private static extern void free(System.IntPtr memory);

    // lstat as .NET calls it itself, with the same result on each system: flags, and then what kind of file it is.
    [System.Runtime.InteropServices.DllImport("libSystem.Native", EntryPoint = "SystemNative_LStat")]
    private static extern int lstat(byte[] path, ref long about);

    // A pipe, a socket or a device: .NET shows them as files.
    internal static bool IsOther(string path) {
      if (System.OperatingSystem.IsWindows()) { return false; }
      const int Kinds = 0xF000, File = 0x8000, Folder = 0x4000, Link = 0xA000;
      var about = new long[64];   // more than it needs
      if (lstat(ForC(path), ref about[0]) != 0) { return false; }
      int kind = System.Runtime.InteropServices.MemoryMarshal.Cast<long, int>(about)[1] & Kinds;
      return kind != File && kind != Folder && kind != Link;
    }

    private static byte[] ForC(string path) { return System.Text.Encoding.UTF8.GetBytes(path + "\0"); }

    // .NET ignores SIGPIPE, and so would every program that is started from here: `yes | head -1` in a shell would not end. A signal that has a
    // handler is as usual again in a new program, so it gets one that does nothing: a function of the system, since no code of ours may run there.
    // The registration comes first because .NET sets all its signals the first time that it needs one of them.
    private static readonly object pipes = new object();
    private static System.IDisposable registration;
    internal static void HandleBrokenPipes() {
      if (System.OperatingSystem.IsWindows()) { return; }
      lock (pipes) {
        if (registration != null) { return; }
        registration = System.Runtime.InteropServices.PosixSignalRegistration.Create(
          System.Runtime.InteropServices.PosixSignal.SIGCONT, context => { });
        try {
          var libc = System.Runtime.InteropServices.NativeLibrary.Load("libc", typeof(SystemInterop).Assembly, null);
          signal(13, System.Runtime.InteropServices.NativeLibrary.GetExport(libc, "abs"));
        } catch (System.Exception e) when (e is System.DllNotFoundException || e is System.EntryPointNotFoundException) { }
      }
    }

    // Standard output or standard error. The streams of .NET do not say it when nobody reads any more.
    internal sealed class Output : System.IO.Stream {
      private readonly int file;
      private Output(int file) { this.file = file; }

      public static System.IO.Stream Open(int file) {
        if (!System.OperatingSystem.IsWindows()) { return new Output(file); }
        return file == 1 ? System.Console.OpenStandardOutput() : System.Console.OpenStandardError();
      }

      public override void Write(System.ReadOnlySpan<byte> bytes) {
        const int TryAgain = 11, TryAgainOnMac = 35;
        while (bytes.Length > 0) {
          nint n = write(file, ref System.Runtime.InteropServices.MemoryMarshal.GetReference(bytes), bytes.Length);
          if (n >= 0) { bytes = bytes.Slice((int)n); continue; }
          int error = Marshal.GetLastPInvokeError();
          if (error == TryAgain || error == TryAgainOnMac) {   // somebody else has made it a file that does not wait
            const long Out = 4;                                // struct pollfd: the file, and POLLOUT
            long one = Out << 32 | (uint)file;
            poll(ref one, 1, 1000);
          } else if (error != Interrupted) {
            throw new System.IO.IOException(Marshal.GetPInvokeErrorMessage(error), error);
          }
        }
      }

      public override void Write(byte[] bytes, int start, int count) { Write(new System.ReadOnlySpan<byte>(bytes, start, count)); }
      public override void Flush() { }
      public override bool CanRead => false;
      public override bool CanSeek => false;
      public override bool CanWrite => true;
      public override long Length => throw new System.NotSupportedException();
      public override long Position { get => throw new System.NotSupportedException(); set => throw new System.NotSupportedException(); }
      public override int Read(byte[] bytes, int start, int count) { throw new System.NotSupportedException(); }
      public override long Seek(long offset, System.IO.SeekOrigin origin) { throw new System.NotSupportedException(); }
      public override void SetLength(long length) { throw new System.NotSupportedException(); }
    }

    // From now on, whatever is written goes to the end that the file has at that moment. FileMode.Append only goes there once, so several who
    // append write over each other.
    internal static System.IO.FileStream Appending(string path) {
      var stream = new System.IO.FileStream(path, System.IO.FileMode.Append, System.IO.FileAccess.Write, System.IO.FileShare.ReadWrite, 0);
      if (System.OperatingSystem.IsLinux()) {
        const int GetFlags = 3, SetFlags = 4, Append = 0x400;
        int file = (int)stream.SafeFileHandle.DangerousGetHandle();
        int flags = fcntl(file, GetFlags, 0);
        if (flags < 0 || fcntl(file, SetFlags, flags | Append) < 0) {
          int error = Marshal.GetLastPInvokeError();
          stream.Dispose();
          throw new System.IO.IOException(Marshal.GetPInvokeErrorMessage(error), error);
        }
      }
      return stream;
    }

    // What `test -e` says: false for a link that leads nowhere.
    internal static bool Exists(string path) {
      if (System.OperatingSystem.IsWindows()) { return System.IO.File.Exists(path) || System.IO.Directory.Exists(path); }
      return path != "" && !path.Contains('\0') && access(ForC(path), 0) == 0;
    }

    // The path with every ".." resolved as the system does it: from where a link leads. .NET would take "link/.." away as text, and work on
    // another file. `mayBeMissing`: when there is no such directory, the path as it is.
    internal static string Resolved(string path, bool mayBeMissing = false) {
      if (System.OperatingSystem.IsWindows() || path.Contains('\0')) { return path; }
      int end = path == ".." || path.EndsWith("/..") ? path.Length : path.LastIndexOf("/../") + 3;
      if (end == 2) { end = path.StartsWith("../") ? 2 : 0; }
      if (end == 0) { return path; }
      var found = realpath(ForC(path.Substring(0, end)), System.IntPtr.Zero);
      if (found == System.IntPtr.Zero) {
        if (mayBeMissing) { return path; }
        int error = Marshal.GetLastPInvokeError();
        var message = Marshal.GetPInvokeErrorMessage(error);
        throw error switch {
          NotFound or NoDirectory => new System.IO.DirectoryNotFoundException(message),
          Denied => new System.UnauthorizedAccessException(message),
          _ => new System.IO.IOException(message, error)
        };
      }
      try { return Marshal.PtrToStringUTF8(found) + path.Substring(end); } finally { free(found); }
    }
  }
}
