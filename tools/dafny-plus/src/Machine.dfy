// What the commands need from the machine beyond Plus.*. Externs in ToolExterns.cs.
module ToolMachine {
  import opened Std.Wrappers

  // The text of a file in a zip archive.
  method {:extern "Plus.ToolExterns", "Entry"} Entry(archive: string, name: string) returns (text: Option<string>)

  // The file behind a link.
  method {:extern "Plus.ToolExterns", "Resolved"} Resolved(path: string) returns (file: string)

  // Another text when one of these files was written again, made or removed.
  method {:extern "Plus.ToolExterns", "Stamp"} Stamp(files: seq<string>) returns (stamp: string)

  // Shows a folder at http://localhost:PORT, or at one of the next ports, only on this machine. None: none of them is free.
  method {:extern "Plus.ToolExterns", "Serve"} Serve(folder: string, port: nat) returns (site: Option<Site>)

  class {:extern "Site"} Site {
    method {:extern "Address"} Address() returns (address: string)

    // The folder is new, or this went wrong and the last page stays: the browsers show it.
    method {:extern "Tell"} Tell(problem: string)

    method {:extern "Close"} Close()
  }
}
