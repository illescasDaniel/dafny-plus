module ToolInstallersTests {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened ToolArchives
  import opened ToolInstallers
  import opened ToolProject
  import Plus.Text
  import Plus.Utf8

  const Notes := Manifest("notes", version := "1.2.3", description := "It's \"notes\" & <more>", app := App("Ada's notes", "org.example.notes", "Ada <ada@example.org>"))

  method {:test} SaysWhatIsMissing() {
    expect Problem(Notes) == "", Problem(Notes);
    var wrong := [Manifest("a"), Notes.(version := "1.0"), Notes.(version := "1.0.0-beta"), Notes.(description := "a\nPre-Depends: b"),
                  Notes.(app := Notes.app.(title := "a/b")), Notes.(app := Notes.app.(title := "a. ")), Notes.(app := Notes.app.(id := "notes")),
                  Notes.(app := Notes.app.(id := "a.b'c")), Notes.(app := Notes.app.(maker := "")), Notes.(app := Notes.app.(depends := "a\nb"))];
    for i := 0 to |wrong| { expect Problem(wrong[i]) != ""; }
    expect MakerOf(Notes) == "Ada" && TitleOf(Manifest("a")) == "a";
    expect IsPackageName("a-b.2+") && !IsPackageName("A") && !IsPackageName("a_b") && !IsPackageName("-a");
  }

  // Nothing of lemmata.toml becomes a part of the scripts.
  method {:test} QuotesTexts() {
    expect InShell("a'b $(c)") == "'a'\\''b $(c)'";
    expect InPowerShell("a'b \U{2019} $c") == "'a''b \U{2019}\U{2019} $c'";
    expect Text.Contains(MacScript(Notes), " title='Ada'\\''s notes' ");
    expect Text.Contains(WindowsScript(Notes), "$title = 'Ada''s notes'; ");
    expect Text.Contains(InfoPlist(Notes), "<string>Ada's notes</string>") && InXml("a<b>&") == "a&lt;b&gt;&amp;";
    expect Text.Contains(DesktopEntry(Notes.(app := Notes.app.(title := "a\\nb"))), "Name=a\\\\nb\n");
  }

  method {:test} MakesPackages() {
    var control := Control(Notes, "amd64", 34, true, 5000);
    expect Text.StartsWith(control, "Package: notes\nVersion: 1.2.3\nArchitecture: amd64\nMaintainer: Ada <ada@example.org>\nInstalled-Size: 5\nDepends: libc6 (>= 2.34), libgtk"), control;
    var all := Contents(Notes, [("notes", [1]), ("lib.so", [2])], true, []);
    var paths := seq(|all|, i requires 0 <= i < |all| => all[i].path);
    expect paths == ["./", "./usr/", "./usr/lib/", "./usr/lib/notes/", "./usr/lib/notes/notes", "./usr/lib/notes/lib.so", "./usr/bin/", "./usr/bin/notes",
                     "./usr/share/", "./usr/share/applications/", "./usr/share/applications/notes.desktop"], Text.Join(paths, "\n");
    expect all[4].kind == Program && all[5].kind == File && all[7].kind == Link("../lib/notes/notes");
  }

  method {:test} WritesArchives() {
    var entry := Entry("./a", File, [1, 2, 3]);
    expect Fits(entry);
    var tar := Tar([entry], 0);
    expect |tar| == 4 * Block && tar[512..515] == [1, 2, 3] && tar[257..262] == Utf8.Encode("ustar") && tar[124..136] == Utf8.Encode("00000000003\0");
    var ar := Ar([("a", [7]), ("b", [])], 5);
    expect |ar| == 8 + 60 + 2 + 60 && ar[8 + 60] == 7 && ar[8 + 58..8 + 60] == Utf8.Encode("`\n");
    var png := [137, 80, 78, 71, 13, 10, 26, 10] + Zeros(8) + [0, 0, 1, 0, 0, 0, 0, 16];
    expect SizeOfPng(png) == Some((256, 16)) && SizeOfPng([1]) == None;
    expect Ico(png)[..22] == [0, 0, 1, 0, 1, 0, 0, 16, 0, 0, 1, 0, 32, 0, 24, 0, 0, 0, 22, 0, 0, 0];
  }

  method {:test} ReadsPrograms() {
    expect Architecture([127, 69, 76, 70] + Zeros(14) + [62, 0]) == Some("amd64") && Architecture([127, 69, 76, 70] + Zeros(14) + [183, 0]) == Some("arm64");
    expect Architecture([1, 2]) == None;
    var newest := NewestLibc(Utf8.Encode("GLIBC_2.4 GLIBC_2.34\0GLIBC_2.17 GLIBC_PRIVATE GLIBC_2."));
    expect newest == 34;
  }
}
