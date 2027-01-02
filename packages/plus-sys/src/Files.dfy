// Plus.Files: whole-file and streaming reading and writing, directories.
// Thin externs (FilesExterns.cs). Paths are plain strings (see Plus.Path); relative paths are
// resolved against the working directory.
module Plus.Files {
  import opened Std.Wrappers
  import Glob
  import Path
  import Random
  import Text
  import opened Std.BoundedInts

  datatype Error =
    | NotFound(path: string)
    | PermissionDenied(path: string)
    | AlreadyExists(path: string)
    // A directory was found where a file is needed.
    | IsADirectory(path: string)
    // A file was found where a directory is needed.
    | NotADirectory(path: string)
    | DirectoryNotEmpty(path: string)
    // The file is not well-formed UTF-8 (ReadText only).
    | InvalidText(path: string)
    // The Reader or Writer was already closed.
    | Closed(path: string)
    // The path itself is malformed (empty, contains a NUL character, too long).
    | InvalidPath(path: string)
    // Any other failure reported by the operating system.
    | Other(path: string, message: string)

  // For people: "notes.txt: there is no such file".
  function Describe(error: Error): string {
    Text.Printable(error.path) + ": " +
    match error
    case NotFound(_) => "there is no such file"
    case PermissionDenied(_) => "no permission"
    case AlreadyExists(_) => "it exists already"
    case IsADirectory(_) => "this is a folder"
    case NotADirectory(_) => "this is no folder"
    case DirectoryNotEmpty(_) => "the folder is not empty"
    case InvalidText(_) => "this is no text in UTF-8"
    case Closed(_) => "it is closed already"
    case InvalidPath(_) => "this is no path"
    case Other(_, message) => message
  }

  // The message of an Other when there is no room left: on the disk, or of what this user may use of it. Ask with IsFull.
  const NoRoom: string := "there is no room left on the disk"

  predicate IsFull(error: Error) { error.Other? && error.message == NoRoom }

  // The whole file as text. The file must be well-formed UTF-8; a leading byte order mark is dropped.
  method {:extern "Plus.FilesExterns", "ReadText"} ReadText(path: string) returns (r: Result<string, Error>)

  // The whole file as bytes.
  method {:extern "Plus.FilesExterns", "ReadBytes"} ReadBytes(path: string) returns (r: Result<seq<uint8>, Error>)

  // Creates or replaces the file with `text` encoded as UTF-8 (no byte order mark).
  method {:extern "Plus.FilesExterns", "WriteText"} WriteText(path: string, text: string) returns (r: Result<(), Error>)

  // Creates or replaces the file with `bytes`.
  method {:extern "Plus.FilesExterns", "WriteBytes"} WriteBytes(path: string, bytes: seq<uint8>) returns (r: Result<(), Error>)

  // Adds `text` (UTF-8) at the end of the file, creating the file when it does not exist.
  method {:extern "Plus.FilesExterns", "Append"} Append(path: string, text: string) returns (r: Result<(), Error>)

  // Whether a file or directory with this path exists. False as well when that cannot be found out.
  method {:extern "Plus.FilesExterns", "Exists"} Exists(path: string) returns (exists_: bool)

  // Whether the path is an existing directory.
  method {:extern "Plus.FilesExterns", "IsDirectory"} IsDirectory(path: string) returns (isDirectory: bool)

  // Removes a file, a directory that is empty, or a link, but not what the link leads to. NotFound when there is nothing at `path`.
  method {:extern "Plus.FilesExterns", "Delete"} Delete(path: string) returns (r: Result<(), Error>)

  // Gives a file or a directory another path. A file that is at `to` is replaced: on the same disk at once, so that everybody finds either the
  // old one or the new one: see Replace.
  method {:extern "Plus.FilesExterns", "Move"} Move(path: string, to: string) returns (r: Result<(), Error>)

  // Gives a file, a directory or a link another path where nothing is: AlreadyExists when something is at `to`, and that stays as it is. On one disk it is one step,
  // also against others who move to the same name at that moment. To another disk a file is copied and then deleted, so others can see a part of it at `to`; a directory does not move there.
  method {:extern "Plus.FilesExterns", "MoveNew"} MoveNew(path: string, to: string) returns (r: Result<(), Error>)

  // A new file at `to` with the bytes of the file at `path`, which the same people can read and run (but for what the umask takes away). AlreadyExists when something is at `to`.
  // When it fails, what there is of the new file is deleted. To watch or to stop a long one: OpenBytes, OpenNew and Pump.
  method {:extern "Plus.FilesExterns", "Copy"} Copy(path: string, to: string) returns (r: Result<(), Error>)

  // A new file with `bytes`, on the disk when this returns. On Linux and macOS only this user can read and change it. AlreadyExists when something is at `path`, also a link.
  // When it fails in the middle, what there is of the file stays.
  method {:extern "Plus.FilesExterns", "WriteNew"} WriteNew(path: string, bytes: seq<uint8>) returns (r: Result<(), Error>)

  // Creates or replaces the file with `bytes`, and nobody ever finds half of it, not even when this program stops in the middle or several write at the same time: then the file is that
  // of one of them, and the last one stays. It is a new file, as WriteNew makes it: only for this user, whatever the old one was; and a link at `path` is replaced, and not what it leads to.
  // The bytes are first written to a file next to it, whose name nobody can guess; when something fails, that one is deleted and `path` is as it was.
  method Replace(path: string, bytes: seq<uint8>) returns (r: Result<(), Error>) {
    var token := Random.Uuid();
    var unfinished := Beside(path, ".part" + token);   // as long as `path` may be, this fits
    r := WriteNew(unfinished, bytes);
    if r.Success? { r := Move(unfinished, path); }
    if r.Failure? {
      if !r.error.AlreadyExists? { var _ := Delete(unfinished); }
      return Failure(r.error.(path := path));
    }
  }

  // `name` in the folder that `path` is in, as this system reads paths: on Windows also behind a `\\` or a `C:`.
  method {:extern "Plus.FilesExterns", "Beside"} Beside(path: string, name: string) returns (other: string)

  // The names (not paths) of the entries of a directory, sorted by code point.
  method {:extern "Plus.FilesExterns", "List"} List(path: string) returns (r: Result<seq<string>, Error>)

  // The paths of all files below a folder, from there on and sorted: "src/a/Main.dfy". With a pattern of Plus.Glob, those that it stands for:
  //   Files.Below(".", "**/*.{dfy,md}")
  // A link counts as a file: it is not followed. On Windows so do junctions and disks that are mounted in a folder. Pipes, sockets and devices are passed over. When this program may not look into one of the folders, it is a PermissionDenied with its name,
  // whatever the pattern: see Reachable.
  method Below(folder: string, pattern: string := "**") returns (r: Result<seq<string>, Error>) {
    var found :- Reachable(folder, pattern);
    if found.closed != [] { return Failure(PermissionDenied(Path.Join(folder, found.closed[0]))); }
    return Success(found.files);
  }

  // What could be found, and the folders below that this program may not look into: nothing of what is in them is among the files.
  datatype Found = Found(files: seq<string>, closed: seq<string>)

  // As Below, and goes on when it may not look into a folder.
  method Reachable(folder: string, pattern: string := "**") returns (r: Result<Found, Error>) {
    var all :- Tree(folder);
    if pattern == "**" { return Success(Found(all.0, all.1)); }
    var patterns := Glob.Parse(pattern);
    var files: seq<string> := [];
    for i := 0 to |all.0| { if Glob.MatchesAny(patterns, all.0[i]) { files := files + [all.0[i]]; } }
    return Success(Found(files, all.1));
  }

  method {:extern "Plus.FilesExterns", "Tree"} Tree(folder: string) returns (r: Result<(seq<string>, seq<string>), Error>)

  // Removes a folder with all that is in it. What links in it lead to stays, and a path that is itself a link, or no folder, is NotADirectory. When it fails, some of it may be gone.
  // Not for a folder that others can write to: who puts a link in the place of a folder at the right moment has what it leads to removed.
  method {:extern "Plus.FilesExterns", "DeleteFolder"} DeleteFolder(path: string) returns (r: Result<(), Error>)

  // A new empty folder for this program, where the system keeps such things ($TMPDIR, or /tmp). Nobody can guess its name, and only this user can look into it. Remove it with DeleteFolder.
  method {:extern "Plus.FilesExterns", "MakeTemporary"} MakeTemporary() returns (r: Result<string, Error>)

  // The bytes of a regular file, or of the one that a link leads to; About says what a link itself is. NotFound when there is nothing, IsADirectory for a folder.
  method Size(path: string) returns (r: Result<nat, Error>) {
    var bytes := SizeRaw(path);
    match bytes
    case Success(n) => return Success(AtLeast0(n));
    case Failure(error) => return Failure(error);
  }

  method {:extern "Plus.FilesExterns", "Size"} SizeRaw(path: string) returns (r: Result<int, Error>)

  // The bytes that this user can still write to the disk that has `path`, which must exist.
  method FreeSpace(path: string) returns (r: Result<nat, Error>) {
    var bytes := FreeSpaceRaw(path);
    match bytes
    case Success(n) => return Success(AtLeast0(n));
    case Failure(error) => return Failure(error);
  }

  method {:extern "Plus.FilesExterns", "FreeSpace"} FreeSpaceRaw(path: string) returns (r: Result<int, Error>)

  // The whole path, from the root, without "." and "..", with every link followed. The last parts do not have to be there.
  method {:extern "Plus.FilesExterns", "RealPath"} RealPath(path: string) returns (r: Result<string, Error>)

  // Whether this is a folder in which this user can make files. Only what the system says now: to write can still fail.
  method {:extern "Plus.FilesExterns", "CanWriteTo"} CanWriteTo(folder: string) returns (can: bool)

  // The regular files below a folder: how many, how many bytes they have together, how many of them have one of the extensions that were asked for, and how many folders
  // could not be looked into.
  datatype Measured = Measured(files: nat, bytes: nat, matching: nat, closed: nat)

  // Counts without listing, so it is faster than Below and needs no memory for the names. Links, pipes, sockets and devices do not count, and links to folders are not
  // followed; `folder` itself may be one. Folders below it whose names are in `skipped` are left out. Extensions are written without the dot, "jpg" or "tar.gz", and case does not matter.
  method Measure(folder: string, extensions: seq<string> := [], skipped: seq<string> := []) returns (r: Result<Measured, Error>) {
    var counted := MeasureRaw(folder, extensions, skipped);
    match counted
    case Success((files, bytes, matching, closed)) =>
      return Success(Measured(AtLeast0(files), AtLeast0(bytes), AtLeast0(matching), AtLeast0(closed)));
    case Failure(error) => return Failure(error);
  }

  function AtLeast0(n: int): nat { if n < 0 then 0 else n }

  method {:extern "Plus.FilesExterns", "Measure"} MeasureRaw(folder: string, extensions: seq<string>, skipped: seq<string>) returns (r: Result<(int, int, int, int), Error>)

  // Creates the directory and any missing parents. Succeeds when it already exists.
  method {:extern "Plus.FilesExterns", "CreateDirectory"} CreateDirectory(path: string) returns (r: Result<(), Error>)

  // The same, but only this user can look into what is new: for what a program keeps about its user, where names of files already tell something. What is there stays as it is.
  // On Windows it is CreateDirectory: the folders of a user are closed to others there.
  method {:extern "Plus.FilesExterns", "CreatePrivate"} CreatePrivate(path: string) returns (r: Result<(), Error>)

  // modified: milliseconds since 1970. link: where it leads, when it is a link; the rest is about the link itself then.
  // isOther: a pipe, a socket or a device, where reading can wait forever.
  datatype Info = Info(size: int, modified: int, isDirectory: bool, isExecutable: bool, link: Option<string>, isOther: bool := false)

  method {:extern "Plus.FilesExterns", "About"} About(path: string) returns (r: Result<Info, Error>)

  // When it was changed, as About says it.
  method {:extern "Plus.FilesExterns", "SetModified"} SetModified(path: string, milliseconds: int) returns (r: Result<(), Error>)

  // Whether it can be run, by everybody who can read it. Windows goes by the name instead, and there this does nothing.
  method {:extern "Plus.FilesExterns", "SetExecutable"} SetExecutable(path: string, isExecutable: bool) returns (r: Result<(), Error>)

  // Holds this file, which is made when it is missing, so that no other Hold gets it, in this program or in another one. None:
  // somebody else has it. The system gives it back when the program ends, in whatever way. For programs that ask in the same way: others can
  // still delete the file, or replace it.
  method {:extern "Plus.FilesExterns", "Hold"} Hold(path: string) returns (r: Result<Option<Held>, Error>)

  // Keep it for as long as it is needed: one that the program forgets is given back at some time.
  class {:extern "Held"} Held {
    // Doing it twice is not an error. The file stays.
    method {:extern "Release"} Release()
  }

  // ---------------------------------------------------------------- streaming
  // For files that should not be held in memory as a whole. A Reader or Writer keeps the file open
  // until Close; nothing closes it automatically.

  // A file open for reading. Obtained from OpenRead.
  class {:extern "Reader"} Reader {
    // The next line, without its "\n" or "\r\n". Success(None) at end of file.
    // InvalidText when the line is not well-formed UTF-8.
    method {:extern "ReadLine"} {:axiom} ReadLine() returns (r: Result<Option<string>, Error>)
      ensures r.Success? && r.value.Some? ==> '\n' !in r.value.value

    // Closes the file. Closing twice is not an error.
    method {:extern "Close"} Close() returns (r: Result<(), Error>)
  }

  // A file open for reading its bytes, one after the other. Obtained from OpenBytes; or from Compress.Open and Zstd.Open, which unpack it.
  class {:extern "ByteReader"} ByteReader {
    // How many bytes the file has now, or 0 when it is something without a size, such as a pipe.
    method {:extern "Length"} LengthRaw() returns (bytes: int)

    // The next bytes: at least one and at most `most`, 0 counting as 1. None are left when the result is empty.
    method {:extern "Read"} Read(most: nat := 65536) returns (r: Result<seq<uint8>, Error>)
      requires most > 0

    // Closes the file. Closing twice is not an error.
    method {:extern "Close"} Close() returns (r: Result<(), Error>)
  }

  method Length(reader: ByteReader) returns (bytes: nat) {
    var n := reader.LengthRaw();
    return if n < 0 then 0 else n;
  }

  // A file open for reading any part of it, in any order, also by several threads at once: for files with an index. Obtained from OpenParts.
  class {:extern "PartReader"} PartReader {
    // How many bytes the file has now; 0 when it is closed.
    method {:extern "Length"} LengthRaw() returns (bytes: int)

    // The bytes from `offset` on: `most` of them, or as many as there are when the file ends before that. So none, behind its end. More than 2 GB at once are an Other.
    method {:extern "ReadAt"} ReadAt(offset: nat, most: nat) returns (r: Result<seq<uint8>, Error>)

    // Closes the file. Closing twice is not an error.
    method {:extern "Close"} Close() returns (r: Result<(), Error>)
  }

  method LengthOf(parts: PartReader) returns (bytes: nat) {
    var n := parts.LengthRaw();
    return if n < 0 then 0 else n;
  }

  // A file open for writing. Obtained from OpenWrite or OpenAppend. Output is buffered.
  class {:extern "Writer"} Writer {
    // Writes text encoded as UTF-8.
    method {:extern "Write"} Write(text: string) returns (r: Result<(), Error>)

    // Writes bytes as they are, after everything written before.
    method {:extern "WriteBytes"} WriteBytes(bytes: seq<uint8>) returns (r: Result<(), Error>)

    // Pushes buffered output to the operating system.
    method {:extern "Flush"} Flush() returns (r: Result<(), Error>)

    // Flushes and closes the file. Closing twice is not an error.
    method {:extern "Close"} Close() returns (r: Result<(), Error>)
  }

  // Takes up to `most` bytes from the reader and writes them to the writer, without making a value of them: for copies of any size, with something between the pieces.
  // The result is how many; 0 only at the end of what is read. It can be less than `most` before that, and is never more than 1 MiB.
  method Pump(from: ByteReader, to: Writer, most: nat := 1_048_576) returns (r: Result<nat, Error>)
    requires most > 0
    ensures r.Success? ==> r.value <= most
  {
    var moved := PumpRaw(from, to, most);
    match moved
    case Success(n) => return Success(if n < 0 then 0 else if n > most then most else n);
    case Failure(error) => return Failure(error);
  }

  method {:extern "Plus.FilesExterns", "Pump"} PumpRaw(from: ByteReader, to: Writer, most: nat) returns (r: Result<int, Error>)

  method {:extern "Plus.FilesExterns", "OpenRead"} OpenRead(path: string) returns (r: Result<Reader, Error>)

  method {:extern "Plus.FilesExterns", "OpenBytes"} OpenBytes(path: string) returns (r: Result<ByteReader, Error>)

  method {:extern "Plus.FilesExterns", "OpenParts"} OpenParts(path: string) returns (r: Result<PartReader, Error>)

  // Creates or empties the file.
  method {:extern "Plus.FilesExterns", "OpenWrite"} OpenWrite(path: string) returns (r: Result<Writer, Error>)

  // A new file, to write it piece by piece: AlreadyExists when something is at `path`, also a link. With `onlyMine`, on Linux and macOS only this user can read
  // and change it, as with WriteNew; without, it is as the system makes files.
  method {:extern "Plus.FilesExterns", "OpenNew"} OpenNew(path: string, onlyMine: bool := true) returns (r: Result<Writer, Error>)

  // Writes go to the end of the file, which is created when it does not exist.
  method {:extern "Plus.FilesExterns", "OpenAppend"} OpenAppend(path: string) returns (r: Result<Writer, Error>)
}
