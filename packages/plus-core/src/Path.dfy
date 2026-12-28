// Plus.Path: pure helpers for slash-separated paths ("/usr/lib", "notes/todo.txt").
// Only '/' is a separator; paths are plain `string`s and nothing here touches the file system.
module Plus.Path {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Buffers
  import Text

  const Separator: char := '/'

  predicate IsAbsolute(path: string) {
    |path| > 0 && path[0] == Separator
  }

  // A single path component: not empty and without separators.
  predicate IsName(name: string) {
    |name| > 0 && Separator !in name
  }

  // Removes trailing separators, but keeps a root: "a/b//" -> "a/b", "///" -> "/".
  function StripTrailingSeparators(path: string): (r: string)
    ensures r <= path
    ensures |r| > 1 ==> r[|r| - 1] != Separator
    ensures |path| > 0 ==> |r| > 0
  {
    if |path| > 1 && path[|path| - 1] == Separator then StripTrailingSeparators(path[..|path| - 1]) else path
  } by method {
    var end := Size(path);
    assert path[..end] == path;
    while end > 1 && path[end - 1] == Separator
      invariant end as nat <= |path| && StripTrailingSeparators(path[..end]) == StripTrailingSeparators(path)
    {
      assert path[..end][..end - 1] == path[..end - 1];
      end := end - 1;
    }
    return path[..end];
  }

  // `base` followed by `path`. An absolute `path` replaces `base`; an empty `base` adds nothing.
  //   Join("a", "b") == "a/b"    Join("a/", "b") == "a/b"    Join("a", "/b") == "/b"    Join("", "b") == "b"
  function Join(base: string, path: string): string {
    if IsAbsolute(path) || |base| == 0 then path
    else if base[|base| - 1] == Separator then base + path
    else base + [Separator] + path
  }

  // Joins all components from left to right: JoinAll(["a", "b", "c"]) == "a/b/c".
  function JoinAll(components: seq<string>): string {
    if |components| == 0 then ""
    else Join(JoinAll(components[..|components| - 1]), components[|components| - 1])
  } by method {
    var n := Size(components);
    var out := new Buffer<char>();
    var isEmpty, last := true, ' ';   // is there nothing in `out`; the last character in it
    for i: uint32 := 0 to n
      invariant out.Valid() && fresh(out.Own()) && out.all == JoinAll(components[..i])
      invariant isEmpty == (out.all == []) && (!isEmpty ==> last == out.all[|out.all| - 1])
    {
      var component := components[i];
      assert components[..i + 1][..i] == components[..i];
      if IsAbsolute(component) {
        out := new Buffer<char>();
      } else if !isEmpty && last != Separator {
        out.Put(Separator);
        last := Separator;
      }
      out.PutAll(component);
      if component != "" { isEmpty, last := false, component[|component| - 1]; }
    }
    assert components[..n] == components;
    var joined := out.Contents();
    return joined;
  }

  // The last component, ignoring trailing separators; "" for the root and for "".
  //   FileName("a/b.txt") == "b.txt"    FileName("a/b/") == "b"    FileName("/") == ""
  function FileName(path: string): (name: string)
    ensures Separator !in name
  {
    var p := StripTrailingSeparators(path);
    match Text.LastIndexOf(p, Separator)
    case None => p
    case Some(i) => p[i + 1..]
  }

  // Everything before the last component. None when there is none (root or empty path).
  //   Parent("a/b") == Some("a")    Parent("/a") == Some("/")    Parent("a") == Some("")    Parent("/") == None
  function Parent(path: string): Option<string> {
    var p := StripTrailingSeparators(path);
    if |p| == 0 || p == [Separator] then None
    else
      match Text.LastIndexOf(p, Separator)
      case None => Some("")
      case Some(i) => Some(StripTrailingSeparators(p[..i + 1]))
  }

  // Position of the dot that starts the extension of a file name, if it has one.
  // A leading dot does not start an extension (".profile" has none).
  function ExtensionDot(name: string): (r: Option<nat>)
    ensures r.Some? ==> 0 < r.value < |name| && name[r.value] == '.' && '.' !in name[r.value + 1..]
  {
    match Text.LastIndexOf(name, '.')
    case Some(i) => if i == 0 then None else Some(i)
    case None => None
  }

  // The extension of the last component, without the dot.
  //   Extension("a/b.tar.gz") == Some("gz")    Extension("b.") == Some("")
  //   Extension("b") == Extension(".profile") == None
  function Extension(path: string): (r: Option<string>)
    ensures r.Some? ==> '.' !in r.value && Separator !in r.value
  {
    var name := FileName(path);
    match ExtensionDot(name)
    case Some(i) =>
      assert forall c <- name[i + 1..] :: c in name;
      Some(name[i + 1..])
    case None => None
  }

  // The last component without its extension: Stem("a/b.tar.gz") == "b.tar".
  function Stem(path: string): string {
    var name := FileName(path);
    match ExtensionDot(name)
    case Some(i) => name[..i]
    case None => name
  }

  // The non-empty components: Components("/usr//lib/") == ["usr", "lib"].
  function Components(path: string): (names: seq<string>)
    ensures forall name <- names :: IsName(name)
  {
    Text.PartsHaveNoSeparator(path, Text.IsChar(Separator));
    Text.NonEmpty(Text.Split(path, Separator))
  }

  // ---------------------------------------------------------------- lemmas

  // A file name is its stem, a dot and its extension.
  lemma FileNameIsStemAndExtension(path: string)
    ensures match Extension(path)
            case Some(extension) => FileName(path) == Stem(path) + "." + extension
            case None => FileName(path) == Stem(path)
  {
    var name := FileName(path);
    match ExtensionDot(name)
    case Some(i) => assert name == name[..i] + [name[i]] + name[i + 1..];
    case None =>
  }

  // Joining a directory and a name, then taking the file name, gives the name back.
  lemma FileNameOfJoin(base: string, name: string)
    requires IsName(name)
    ensures FileName(Join(base, name)) == name
  {
    var path := Join(base, name);
    assert StripTrailingSeparators(path) == path;
    if |base| == 0 {
      assert path == name;
    } else {
      var dir := if base[|base| - 1] == Separator then base else base + [Separator];
      assert path == dir + name;
      assert path[|dir|..] == name;
      Text.LastIndexOfUnique(path, Separator, |dir| - 1);
    }
  }

  // Joining a directory and a name, then taking the parent, gives the directory back.
  // The directory must be in the form Parent produces: no trailing separator, unless it is the root.
  lemma ParentOfJoin(base: string, name: string)
    requires IsName(name)
    requires StripTrailingSeparators(base) == base
    ensures Parent(Join(base, name)) == Some(base)
  {
    var path := Join(base, name);
    assert StripTrailingSeparators(path) == path;
    if |base| == 0 {
      assert path == name;
    } else if base[|base| - 1] == Separator {
      assert base == [Separator];
      assert path == base + name;
      assert path[1..] == name;
      Text.LastIndexOfUnique(path, Separator, 0);
      assert path[..1] == base;
    } else {
      assert path == base + [Separator] + name;
      assert path[|base| + 1..] == name;
      Text.LastIndexOfUnique(path, Separator, |base|);
      assert path[..|base| + 1] == base + [Separator];
      assert (base + [Separator])[..|base|] == base;
    }
  }

  // An extension can be read back after it is appended to a name.
  lemma ExtensionOfAppend(name: string, extension: string)
    requires IsName(name)
    requires '.' !in extension && Separator !in extension
    ensures Extension(name + "." + extension) == Some(extension)
    ensures Stem(name + "." + extension) == name
  {
    var full := name + "." + extension;
    assert forall c <- full :: c in name || c == '.' || c in extension;
    assert StripTrailingSeparators(full) == full by {
      if |extension| == 0 { assert full[|full| - 1] == '.'; } else { assert full[|full| - 1] == extension[|extension| - 1]; }
    }
    assert Text.LastIndexOf(full, Separator) == None;
    assert FileName(full) == full;
    assert full[|name| + 1..] == extension;
    Text.LastIndexOfUnique(full, '.', |name|);
    assert full[..|name|] == name;
  }
}
