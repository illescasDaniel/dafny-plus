// Text of Dafny to and from streams of UTF-8, for the console and for files. Not an extern itself.
namespace Plus {
  using DString = Dafny.ISequence<Dafny.Rune>;

  // Lines and bytes of a stream, through one buffer.
  internal sealed class Utf8Reader : System.IDisposable {
    private readonly System.IO.Stream stream;
    private readonly bool isStrict;            // text that is not UTF-8: DecoderFallbackException, or else U+FFFD
    private readonly System.Action beforeRead;
    private readonly byte[] buffer = new byte[1 << 16];
    private int position, length;
    private bool isStart, isClosed;

    public Utf8Reader(System.IO.Stream stream, bool isStrict, System.Action beforeRead = null) {
      this.stream = stream;
      this.isStrict = isStrict;
      this.beforeRead = beforeRead;
      isStart = isStrict;
    }

    // Reads on, once everything in the buffer is used; false at the end.
    private bool Fill() {
      beforeRead?.Invoke();
      position = 0;
      length = 0;   // when Read throws
      length = stream.Read(buffer, 0, buffer.Length);
      return length > 0;
    }

    // Without its "\n" or "\r\n"; null at the end. A strict reader leaves out a byte order mark at the start of the stream.
    public DString ReadLine() {
      System.ObjectDisposedException.ThrowIf(isClosed, this);
      System.IO.MemoryStream longLine = null;   // a line that goes on in the next buffer
      while (true) {
        if (position == length && !Fill()) {
          return longLine == null ? null : Line(new System.ReadOnlySpan<byte>(longLine.GetBuffer(), 0, (int)longLine.Length));
        }
        int start = position;
        int newline = System.Array.IndexOf(buffer, (byte)'\n', start, length - start);
        int end = newline >= 0 ? newline : length;
        position = newline >= 0 ? newline + 1 : length;
        if (newline >= 0 && longLine == null) { return Line(new System.ReadOnlySpan<byte>(buffer, start, end - start)); }
        longLine ??= new System.IO.MemoryStream();
        longLine.Write(buffer, start, end - start);
        if (newline >= 0) { return Line(new System.ReadOnlySpan<byte>(longLine.GetBuffer(), 0, (int)longLine.Length)); }
      }
    }

    private DString Line(System.ReadOnlySpan<byte> bytes) {
      if (isStart && System.MemoryExtensions.StartsWith(bytes, Interop.Mark)) { bytes = bytes.Slice(3); }
      isStart = false;
      if (bytes.Length > 0 && bytes[bytes.Length - 1] == (byte)'\r') { bytes = bytes.Slice(0, bytes.Length - 1); }
      return isStrict ? Interop.ToTextStrictly(bytes) : Interop.ToText(bytes);
    }

    // Everything that is left.
    public byte[] ReadRest() {
      var all = new System.IO.MemoryStream();
      do {
        all.Write(buffer, position, length - position);
        position = length;
      } while (Fill());
      return all.ToArray();
    }

    // Some bytes, at most so many. None: the end.
    public byte[] ReadSome(int most) {
      if (most == 0 || position == length && !Fill()) { return System.Array.Empty<byte>(); }
      int count = System.Math.Min(most, length - position);
      position += count;
      return new System.ReadOnlySpan<byte>(buffer, position - count, count).ToArray();
    }

    public void Dispose() {
      isClosed = true;
      stream.Dispose();
    }
  }

  // UTF-8 to a stream, through one buffer. A TextWriter, for the `print` of Dafny. Half a surrogate pair becomes U+FFFD.
  internal sealed class Utf8Writer : System.IO.TextWriter {
    private readonly System.IO.Stream stream;
    private readonly byte[] buffer = new byte[1 << 16];
    private int count;
    private char half;   // the first half of a pair, when the other one has not come yet; or '\0'
    private bool isClosed;
    public bool AutoFlush;
    public System.Action<System.Exception> whenLost;   // for `print`, which cannot say that it failed: told instead of an exception

    public Utf8Writer(System.IO.Stream stream) { this.stream = stream; }

    public static byte[] Bytes(DString text) {
      var numbers = System.Runtime.InteropServices.MemoryMarshal.Cast<Dafny.Rune, uint>(new System.ReadOnlySpan<Dafny.Rune>(Interop.Read(text)));
      if (numbers.Length <= 1 << 13) {   // such as each line of the log of a service: the writer below has 64 KB of its own
        var room = System.Buffers.ArrayPool<byte>.Shared.Rent(4 * numbers.Length + 64);
        int length = 0;
        while (numbers.Length > 0) {
          length += Interop.Encode(numbers, new System.Span<byte>(room, length, room.Length - length), out int read);
          numbers = numbers.Slice(read);
        }
        var bytes = new System.ReadOnlySpan<byte>(room, 0, length).ToArray();
        System.Buffers.ArrayPool<byte>.Shared.Return(room);
        return bytes;
      }
      var all = new System.IO.MemoryStream();
      var writer = new Utf8Writer(all);
      writer.WriteText(text);
      writer.Flush();
      return all.ToArray();
    }

    public override System.Text.Encoding Encoding => Interop.LenientUtf8;

    private void Start() {
      System.ObjectDisposedException.ThrowIf(isClosed, this);
    }

    // The buffer to the stream. What cannot be written is dropped: the next text must not fail for it once more.
    private void Empty() {
      int all = count;
      count = 0;
      if (all > 0) { stream.Write(buffer, 0, all); }
    }

    private void Encode(System.ReadOnlySpan<char> text) {
      while (text.Length > 0) {
        System.Text.Unicode.Utf8.FromUtf16(text, new System.Span<byte>(buffer, count, buffer.Length - count), out int read, out int written);
        text = text.Slice(read);
        count += written;
        if (text.Length > 0) { Empty(); }
      }
    }

    private void EndPair() {
      if (half == '\0') { return; }
      char first = half;
      half = '\0';
      Encode(new System.ReadOnlySpan<char>(in first));
    }

    // ---- text of Dafny, and "\n" after it when it is a line

    public void WriteText(DString text, bool isLine = false) {
      Start();
      EndPair();
      var numbers = System.Runtime.InteropServices.MemoryMarshal.Cast<Dafny.Rune, uint>(
        new System.ReadOnlySpan<Dafny.Rune>(Interop.Read(text)));
      while (numbers.Length > 0) {
        if (buffer.Length - count < 64) { Empty(); }
        count += Interop.Encode(numbers, new System.Span<byte>(buffer, count, buffer.Length - count), out int read);
        numbers = numbers.Slice(read);
      }
      if (isLine) {   // together with the text: a terminal gets everything at once
        if (count == buffer.Length) { Empty(); }
        buffer[count++] = (byte)'\n';
      }
      if (AutoFlush) { Flush(); }
    }

    public void WriteBytes(byte[] bytes) {
      Start();
      EndPair();
      if (bytes.Length > buffer.Length - count) { Empty(); }
      if (bytes.Length > buffer.Length) {
        stream.Write(bytes, 0, bytes.Length);
      } else {
        System.Buffer.BlockCopy(bytes, 0, buffer, count, bytes.Length);
        count += bytes.Length;
      }
      if (AutoFlush) { Flush(); }
    }

    // ---- text of .NET: the other methods of TextWriter call these

    public override void Write(char c) { Write(new System.ReadOnlySpan<char>(in c)); }

    public override void Write(string text) { Write(System.MemoryExtensions.AsSpan(text)); }

    public override void Write(char[] text, int index, int length) { Write(new System.ReadOnlySpan<char>(text, index, length)); }

    public override void Write(System.ReadOnlySpan<char> text) {
      try { Put(text); } catch (System.Exception e) when (whenLost != null) { whenLost(e); }
    }

    private void Put(System.ReadOnlySpan<char> text) {
      Start();
      if (text.Length == 0) { return; }
      if (half != '\0' && char.IsLowSurrogate(text[0])) {
        System.Span<char> pair = stackalloc char[] { half, text[0] };
        half = '\0';
        Encode(pair);
        text = text.Slice(1);
      }
      EndPair();
      if (text.Length > 0 && char.IsHighSurrogate(text[text.Length - 1])) {
        half = text[text.Length - 1];
        text = text.Slice(0, text.Length - 1);
      }
      Encode(text);
      if (AutoFlush) {
        Empty();
        stream.Flush();
      }
    }

    // ---- the end

    public override void Flush() {
      Start();
      EndPair();
      Empty();
      stream.Flush();
    }

    protected override void Dispose(bool isDisposing) {
      if (!isDisposing || isClosed) { return; }
      try { Flush(); } finally {
        isClosed = true;
        stream.Dispose();
      }
    }
  }
}
