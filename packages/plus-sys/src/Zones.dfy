// Plus.Zones: time zones by their name, from the files that Linux and macOS have of them. What one can do with a zone is in Plus.Zone.
//
//   var madrid :- Zones.Load("Europe/Madrid");
//   var now := Clock.Now();
//   print madrid.Format(now.unixMilliseconds);      // 2026-07-01T14:00:00+02:00
//
// Windows has no such files. A program for it brings the folder `zoneinfo` along, and says where it is in TZDIR.
module Plus.Zones {
  import opened Std.Wrappers
  import Env
  import Files
  import Path
  import Tar
  import Text
  import Zone

  const Folders := ["/usr/share/zoneinfo", "/usr/lib/zoneinfo", "/usr/share/lib/zoneinfo", "/var/db/timezone/zoneinfo"]

  // "Europe/Madrid", "UTC"
  method Load(name: string) returns (r: Result<Zone.Zone, string>) {
    if name == "UTC" { return Success(Zone.Utc); }
    // The name can be from outside, and it becomes a path.
    if !Tar.IsSafe(name) { return Failure("there is no time zone " + Text.Printable(name)); }
    var own := Env.Get("TZDIR");
    var folders := (if own.Some? && own.value != "" then [own.value] else []) + Folders;
    var isAny := false;
    for i := 0 to |folders| {
      var bytes := Files.ReadBytes(Path.Join(folders[i], name));
      if bytes.Success? { return Zone.Parse(name, bytes.value); }
      if !isAny { isAny := Files.IsDirectory(folders[i]); }
    }
    return Failure(if isAny then "there is no time zone " + Text.Printable(name) else "this system has no files of time zones; TZDIR can say where they are");
  }

  // The zone of this system: what TZ says, or /etc/localtime. UTC when there is neither, as in most containers.
  method Here() returns (zone: Zone.Zone) {
    var tz := Env.Get("TZ");
    if tz.Some? && tz.value != "" {
      var name := if ":" <= tz.value then tz.value[1..] else tz.value;
      // The whole path of a file is right here as well.
      if "/" <= name {
        var bytes := Files.ReadBytes(name);
        if bytes.Failure? { return Zone.Utc; }
        return Zone.Parse(if NameIn(name) == "" then "local time" else NameIn(name), bytes.value).GetOr(Zone.Utc);
      }
      var named := Load(name);
      if named.Success? { return named.value; }
      return match Zone.OfRule(name) case Success(z) => z case Failure(_) => Zone.Utc;
    }
    var about := Files.About("/etc/localtime");
    var bytes := Files.ReadBytes("/etc/localtime");
    if bytes.Failure? { return Zone.Utc; }
    var name := match about case Success(info) => (match info.link case Some(target) => NameIn(target) case None => "") case Failure(_) => "";
    var parsed := Zone.Parse(if name == "" then "local time" else name, bytes.value);
    return parsed.GetOr(Zone.Utc);
  }

  // Europe/Madrid of /usr/share/zoneinfo/Europe/Madrid
  function NameIn(path: string): string {
    match Text.Find(path, "zoneinfo/") case Some(i) => if i + 9 <= |path| then path[i + 9..] else "" case None => ""
  }
}
