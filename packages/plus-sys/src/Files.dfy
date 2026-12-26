// Plus.Files: whole-file and streaming reading and writing, directories.
// Thin externs (FilesExterns.cs). Paths are plain strings (see Plus.Path); relative paths are
// resolved against the working directory.
module Plus.Files {
  import opened Std.Wrappers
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

  // Removes a file, or a directory that is empty. NotFound when there is nothing at `path`.
  method {:extern "Plus.FilesExterns", "Delete"} Delete(path: string) returns (r: Result<(), Error>)

  // The names (not paths) of the entries of a directory, sorted by code point.
  method {:extern "Plus.FilesExterns", "List"} List(path: string) returns (r: Result<seq<string>, Error>)

  // Creates the directory and any missing parents. Succeeds when it already exists.
  method {:extern "Plus.FilesExterns", "CreateDirectory"} CreateDirectory(path: string) returns (r: Result<(), Error>)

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

  // A file open for writing. Obtained from OpenWrite or OpenAppend. Output is buffered.
  class {:extern "Writer"} Writer {
    // Writes text encoded as UTF-8.
    method {:extern "Write"} Write(text: string) returns (r: Result<(), Error>)

    // Pushes buffered output to the operating system.
    method {:extern "Flush"} Flush() returns (r: Result<(), Error>)

    // Flushes and closes the file. Closing twice is not an error.
    method {:extern "Close"} Close() returns (r: Result<(), Error>)
  }

  method {:extern "Plus.FilesExterns", "OpenRead"} OpenRead(path: string) returns (r: Result<Reader, Error>)

  // Creates or empties the file.
  method {:extern "Plus.FilesExterns", "OpenWrite"} OpenWrite(path: string) returns (r: Result<Writer, Error>)

  // Writes go to the end of the file, which is created when it does not exist.
  method {:extern "Plus.FilesExterns", "OpenAppend"} OpenAppend(path: string) returns (r: Result<Writer, Error>)
}
