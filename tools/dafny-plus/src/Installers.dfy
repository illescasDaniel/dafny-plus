// The texts of installers: what a Debian package says about itself, and the scripts that make a disk image on macOS and a package for
// the Windows Installer. Those two can only be made on their systems, with what is there already. Pure.
module ToolInstallers {
  import opened Std.BoundedInts
  import opened Std.Wrappers
  import opened ToolArchives
  import opened ToolProject
  import Plus.Format
  import Plus.Hex
  import Plus.Sort
  import Plus.Text
  import Plus.Utf8

  // ---------------------------------------------------------------- is it complete?

  // Texts become names of files and parts of scripts: no letters that those would read as something else, and one line.
  predicate IsLine(text: string) { forall c <- text :: c >= ' ' && c != '\U{7f}' }

  predicate IsTitle(text: string) {
    text != "" && IsLine(text) && text[0] !in " ." && text[|text| - 1] !in " ." && forall c <- text :: c !in "/\\:*?\"<>|"
  }

  // 1.2.3, as all three systems take it.
  predicate IsVersion(text: string) {
    var parts := Text.Split(text, '.');
    |parts| == 3 && forall part <- parts :: 1 <= |part| <= 4 && forall c <- part :: '0' <= c <= '9'
  }

  // org.example.notes
  predicate IsId(text: string) {
    Text.Contains(text, ".") && forall c <- text :: 'a' <= c <= 'z' || 'A' <= c <= 'Z' || '0' <= c <= '9' || c in ".-"
  }

  // The name of a package in Debian.
  predicate IsPackageName(name: string) {
    |name| >= 2 && ('a' <= name[0] <= 'z' || '0' <= name[0] <= '9') && forall c <- name :: 'a' <= c <= 'z' || '0' <= c <= '9' || c in "+-."
  }

  // What is wrong with lemmata.toml for this, or "".
  function Problem(m: Manifest): string {
    if m.app == App() then "there is no [app] table with the title, the id, the maker and the icon of the program. See tools/README.md"
    else if !IsVersion(m.version) then "[package] needs a version such as 1.2.3"
    else if !IsLine(m.description) then "the description has to be one line"
    else if !IsTitle(TitleOf(m)) then "[app] title cannot be the name of a file: " + TitleOf(m)
    else if !IsId(m.app.id) then "[app] needs an id such as \"org.example." + m.name + "\", which stays the same for all versions"
    else if m.app.maker == "" || !IsLine(m.app.maker) then "[app] needs a maker, such as \"Ada <ada@example.org>\""
    else if !IsLine(m.app.categories + m.app.depends + m.app.recommends) then "[app] categories, depends and recommends have to be one line each"
    else ""
  }

  function TitleOf(m: Manifest): string { if m.app.title == "" then m.name else m.app.title }
  function DescriptionOf(m: Manifest): string { if m.description == "" then TitleOf(m) else m.description }

  // "Ada" of "Ada <ada@example.org>".
  function MakerOf(m: Manifest): string {
    var name := Text.Trim(Text.Split(m.app.maker, '<')[0]);
    if name == "" then m.app.maker else name
  }

  // ---------------------------------------------------------------- Debian

  // `files` are those of the program with their names, `icon` a PNG or [].
  function Control(m: Manifest, architecture: string, libc: nat, window: bool, size: nat): string {
    "Package: " + m.name + "\n"
    + "Version: " + m.version + "\n"
    + "Architecture: " + architecture + "\n"
    + "Maintainer: " + m.app.maker + "\n"
    + "Installed-Size: " + Format.Nat(size / 1024 + 1) + "\n"
    + "Depends: libc6 (>= 2." + Format.Nat(libc) + ")"
    + (if window then ", libgtk-3-0t64 | libgtk-3-0, libwebkit2gtk-4.1-0" else "")
    + (if m.app.depends == "" then "" else ", " + m.app.depends) + "\n"
    + (var also := (if window then ["libayatana-appindicator3-1"] else []) + (if m.app.recommends == "" then [] else [m.app.recommends]);
       if also == [] then "" else "Recommends: " + Text.Join(also, ", ") + "\n")
    + "Section: misc\nPriority: optional\n"
    + "Description: " + DescriptionOf(m) + "\n"
  }

  // https://specifications.freedesktop.org/desktop-entry-spec/latest/
  function DesktopEntry(m: Manifest): string {
    var text := (s: string) => Text.Replace(s, "\\", "\\\\");
    "[Desktop Entry]\nType=Application\n"
    + "Name=" + text(TitleOf(m)) + "\n"
    + "Comment=" + text(DescriptionOf(m)) + "\n"
    + "Exec=" + m.name + "\nIcon=" + m.name + "\nTerminal=false\nStartupWMClass=" + m.name + "\n"
    + "Categories=" + text(if m.app.categories == "" then "Utility;" else m.app.categories) + "\n"
  }

  // A file, and the folders that it is in.
  function Parents(path: string, names: seq<string>): seq<Entry>
    decreases |names|
  {
    if |names| <= 1 then [] else [Entry(path + names[0] + "/", Folder)] + Parents(path + names[0] + "/", names[1..])
  }

  function {:tailrecursion} WithFolders(files: seq<Entry>, done: seq<Entry> := []): seq<Entry>
    decreases |files|
  {
    if |files| == 0 then done
    else
      var folders := Parents("", Text.Split(files[0].path, '/'));
      WithFolders(files[1..], done + Sort.Where(folders, (e: Entry) => e !in done) + [files[0]])
  }

  function Contents(m: Manifest, files: seq<(string, seq<uint8>)>, window: bool, icon: seq<uint8>): seq<Entry> {
    var own := "./usr/lib/" + m.name + "/";
    WithFolders(
      seq(|files|, i requires 0 <= i < |files| => Entry(own + files[i].0, if files[i].0 == m.name then Program else File, files[i].1))
      + [Entry("./usr/bin/" + m.name, Link("../lib/" + m.name + "/" + m.name))]
      + (if window then [Entry("./usr/share/applications/" + m.name + ".desktop", File, Utf8.Encode(DesktopEntry(m)))] else [])
      + (match SizeOfPng(icon)
         case Some((width, _)) =>
           [Entry("./usr/share/icons/hicolor/" + Format.Nat(width) + "x" + Format.Nat(width) + "/apps/" + m.name + ".png", File, icon)]
         case None => []))
  }

  // ---------------------------------------------------------------- macOS

  // Inside '…' of a shell nothing means anything but the quote.
  function InShell(text: string): string { "'" + Text.Replace(text, "'", "'\\''") + "'" }

  function InXml(text: string): string {
    Text.Replace(Text.Replace(Text.Replace(text, "&", "&amp;"), "<", "&lt;"), ">", "&gt;")
  }

  function InfoPlist(m: Manifest): string {
    var line := (key: string, value: string) => "  <key>" + key + "</key><string>" + InXml(value) + "</string>\n";
    "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
    + "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n"
    + "<plist version=\"1.0\">\n<dict>\n"
    + line("CFBundleIdentifier", m.app.id) + line("CFBundleName", TitleOf(m)) + line("CFBundleDisplayName", TitleOf(m))
    + line("CFBundleExecutable", m.name) + line("CFBundleIconFile", "icon") + line("CFBundlePackageType", "APPL")
    + line("CFBundleVersion", m.version) + line("CFBundleShortVersionString", m.version)
    + line("LSMinimumSystemVersion", "12.0") + line("NSHumanReadableCopyright", MakerOf(m))
    + "  <key>NSHighResolutionCapable</key><true/>\n"
    + "</dict>\n</plist>\n"
  }

  function MacScript(m: Manifest): string {
    "#!/bin/sh\n"
    + "# Makes a disk image with the application from the program in `bin`. For macOS: sh package.sh [BIN [FOLDER FOR THE IMAGE]]\n"
    + "# SIGN_AS=\"Developer ID Application: ...\" signs it for other machines. Without it, it is for this one: elsewhere macOS asks before it opens it.\n"
    + "set -eu\n"
    + "here=$(cd \"$(dirname \"$0\")\" && pwd)\n"
    + "name=" + InShell(m.name) + " title=" + InShell(TitleOf(m)) + " version=" + InShell(m.version) + "\n"
    + "bin=${1:-$here/bin} out=${2:-$here/installer}\n"
    + "work=$(mktemp -d); trap 'rm -rf \"$work\"' EXIT\n"
    + "app=\"$work/image/$title.app\"\n"
    + "mkdir -p \"$app/Contents/MacOS\" \"$app/Contents/Resources\" \"$out\"\n"
    + "for file in \"$bin\"/*; do\n"
    + "  case \"$file\" in *.dSYM | *.pdb | *.dmg) ;; *) cp -R \"$file\" \"$app/Contents/MacOS/\" ;; esac\n"
    + "done\n"
    + "cp \"$here/Info.plist\" \"$app/Contents/\"\n"
    + "if [ -f \"$here/icon.png\" ]; then\n"
    + "  mkdir \"$work/icon.iconset\"\n"
    + "  for size in 16 32 128 256 512; do\n"
    + "    sips -z $size $size \"$here/icon.png\" --out \"$work/icon.iconset/icon_${size}x$size.png\" > /dev/null\n"
    + "    sips -z $((2 * size)) $((2 * size)) \"$here/icon.png\" --out \"$work/icon.iconset/icon_${size}x$size@2x.png\" > /dev/null\n"
    + "  done\n"
    + "  iconutil -c icns \"$work/icon.iconset\" -o \"$app/Contents/Resources/icon.icns\"\n"
    + "fi\n"
    + "if [ -n \"${SIGN_AS:-}\" ]; then\n"
    + "  codesign --force --deep --options runtime --timestamp --sign \"$SIGN_AS\" \"$app\"\n"
    + "else\n"
    + "  codesign --force --deep --sign - \"$app\"\n"
    + "fi\n"
    + "ln -s /Applications \"$work/image/Applications\"\n"
    + "image=\"$out/$name-$version-$(uname -m).dmg\"\n"
    + "hdiutil create -quiet -volname \"$title\" -srcfolder \"$work/image\" -ov -format UDZO \"$image\"\n"
    + "echo \"$image\"\n"
  }

  // ---------------------------------------------------------------- Windows

  // Inside '…' of PowerShell nothing means anything but the quote, of which it takes four other kinds too.
  function InPowerShell(text: string): string { "'" + Doubled(text) + "'" }

  function Doubled(text: string): string {
    if |text| == 0 then "" else (if text[0] in "'\U{2018}\U{2019}\U{201a}\U{201b}" then [text[0], text[0]] else [text[0]]) + Doubled(text[1..])
  }

  // Tables of a package: https://learn.microsoft.com/windows/win32/msi/database-tables. They are read from texts, in which tabs separate the
  // columns. It is installed for one user, which needs no administrator, below AppData\Local\Programs.
  function WindowsScript(m: Manifest): string {
    "\U{feff}"   // or Windows PowerShell reads it in the letters of the country
    + "# Makes a package for the Windows Installer from the program in `bin`: powershell -ExecutionPolicy Bypass -File package.ps1\n"
    + "# Sign the program and then the package with signtool, or Windows warns those who install it.\n"
    + "param([string]$Bin = 'bin', [string]$Out = 'installer')\n"
    + "$name = " + InPowerShell(m.name) + "; $title = " + InPowerShell(TitleOf(m)) + "; $version = " + InPowerShell(m.version) + "\n"
    + "$maker = " + InPowerShell(MakerOf(m)) + "; $about = " + InPowerShell(DescriptionOf(m)) + "; $id = " + InPowerShell(m.app.id) + "\n"
    + WindowsTables
  }

  const WindowsTables := @"$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$work = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid()); $tables = Join-Path $work 'tables'
[void](New-Item -ItemType Directory $tables, $Out -Force)
$utf8 = New-Object Text.UTF8Encoding $false

# The same for the same text: the next version has to find this one.
function New-Id($text) {
  $bytes = [Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($text))
  '{' + ([guid][byte[]]$bytes[0..15]).ToString().ToUpperInvariant() + '}'
}
function Write-Table($table, $columns, $types, $keys, $rows) {
  $lines = @(($columns -join ""`t""), ($types -join ""`t""), ((@($table) + $keys) -join ""`t"")) + @($rows | ForEach-Object { $_ -join ""`t"" })
  [IO.File]::WriteAllText((Join-Path $tables ""$table.idt""), ($lines -join ""`r`n"") + ""`r`n"", $utf8)
}

$files = @(Get-ChildItem $Bin -File | Where-Object { $_.Extension -notin '.pdb', '.msi' } | Sort-Object Name)
$main = [array]::IndexOf(@($files.Name), ""$name.exe"") + 1
if ($main -eq 0) { throw ""there is no $name.exe in $Bin"" }
if (@(Get-ChildItem $Bin -Directory).Count) { throw ""$Bin has folders, and only files can be packed"" }
$header = [IO.File]::ReadAllBytes($files[$main - 1].FullName)[0..1023]
$isArm = [BitConverter]::ToUInt16($header, [BitConverter]::ToInt32($header, 0x3c) + 4) -eq 0xaa64

# The files, in one cabinet.
$list = @('.OPTION EXPLICIT', '.Set CabinetNameTemplate=files.cab', "".Set DiskDirectoryTemplate=`""$work`"""", '.Set Cabinet=on', '.Set Compress=on',
  '.Set CompressionType=LZX', '.Set CompressionMemory=21', '.Set MaxDiskSize=0', '.Set MaxDiskFileCount=0', '.Set RptFileName=nul', '.Set InfFileName=nul')
$i = 0; foreach ($file in $files) { $i++; $list += ""`""$($file.FullName)`"" f$i"" }
[IO.File]::WriteAllLines(""$work\files.ddf"", $list, [Text.Encoding]::Default)
$said = & makecab.exe /F ""$work\files.ddf""
if ($LASTEXITCODE) { throw ($said -join ""`n"") }

$columns = 'File', 'Component_', 'FileName', 'FileSize', 'Version', 'Language', 'Attributes', 'Sequence'
$i = 0; Write-Table 'File' $columns 's72', 's72', 'l255', 'i4', 'S72', 'S20', 'I2', 'i4' 'File' @($files | ForEach-Object {
  $i++; , @(""f$i"", ""c$i"", ""F$i$(if ($_.Extension.Length -in 2..4) { $_.Extension } else { '.X' })|$($_.Name)"", $_.Length, '', '', '512', $i) })
$i = 0; Write-Table 'Component' 'Component', 'ComponentId', 'Directory_', 'Attributes', 'Condition', 'KeyPath' 's72', 'S38', 's72', 'i2', 'S255', 'S72' 'Component' @(
  $files | ForEach-Object { $i++; , @(""c$i"", (New-Id ""$id/$($_.Name)""), 'APP', 256, '', ""f$i"") })
$i = 0; Write-Table 'FeatureComponents' 'Feature_', 'Component_' 's38', 's72' @('Feature_', 'Component_') @($files | ForEach-Object { $i++; , @('Main', ""c$i"") })
Write-Table 'Feature' 'Feature', 'Feature_Parent', 'Title', 'Description', 'Display', 'Level', 'Directory_', 'Attributes' `
  's38', 'S38', 'L64', 'L255', 'I2', 'i2', 'S72', 'i2' 'Feature' @(, @('Main', '', $title, '', 1, 1, 'APP', 0))
Write-Table 'Media' 'DiskId', 'LastSequence', 'DiskPrompt', 'Cabinet', 'VolumeLabel', 'Source' 'i2', 'i4', 'L64', 'S255', 'S32', 'S72' 'DiskId' @(
  , @(1, $files.Count, '', '#files.cab', '', ''))
Write-Table 'Directory' 'Directory', 'Directory_Parent', 'DefaultDir' 's72', 'S72', 'l255' 'Directory' @(
  @('TARGETDIR', '', 'SourceDir'), @('ProgramFiles64Folder', 'TARGETDIR', '.'), @('APP', 'ProgramFiles64Folder', ""APP|$title""), @('ProgramMenuFolder', 'TARGETDIR', '.'))
$icon = if (Test-Path 'app.ico') { 'app.ico' } else { '' }
Write-Table 'Shortcut' 'Shortcut', 'Directory_', 'Name', 'Component_', 'Target', 'Arguments', 'Description', 'Hotkey', 'Icon_', 'IconIndex', 'ShowCmd', 'WkDir' `
  's72', 's72', 'l128', 's72', 's72', 'S255', 'L255', 'I2', 'S72', 'I2', 'I2', 'S72' 'Shortcut' @(
  , @('Menu', 'ProgramMenuFolder', ""APP|$title"", ""c$main"", ""[#f$main]"", '', $about, '', $icon, $(if ($icon) { 0 } else { '' }), 1, 'APP'))
$properties = @(@('ProductCode', ('{' + [guid]::NewGuid().ToString().ToUpperInvariant() + '}')), @('ProductName', $title), @('ProductVersion', $version),
  @('Manufacturer', $maker), @('ProductLanguage', '1033'), @('UpgradeCode', (New-Id $id)), @('ALLUSERS', '2'), @('MSIINSTALLPERUSER', '1'),
  @('ARPNOMODIFY', '1'), @('ARPCOMMENTS', $about), @('SecureCustomProperties', 'OTHERVERSION'))
if ($icon) {
  $properties += , @('ARPPRODUCTICON', $icon)
  [void](New-Item -ItemType Directory ""$tables\Icon""); Copy-Item $icon ""$tables\Icon\$icon""
  Write-Table 'Icon' 'Name', 'Data' 's72', 'v0' 'Name' @(, @($icon, $icon))
}
Write-Table 'Property' 'Property', 'Value' 's72', 'l0' 'Property' $properties
Write-Table 'Upgrade' 'UpgradeCode', 'VersionMin', 'VersionMax', 'Language', 'Attributes', 'Remove', 'ActionProperty' `
  's38', 'S20', 'S20', 'S255', 'i4', 'S255', 's72' @('UpgradeCode', 'VersionMin', 'VersionMax', 'Language', 'Attributes') @(
  , @((New-Id $id), '0.0.0', '', '', 256, '', 'OTHERVERSION'))
$steps = [ordered]@{ FindRelatedProducts = 25; LaunchConditions = 100; ValidateProductID = 700; CostInitialize = 800; FileCost = 900; CostFinalize = 1000
  InstallValidate = 1400; RemoveExistingProducts = 1450; InstallInitialize = 1500; ProcessComponents = 1600; UnpublishFeatures = 1800; RemoveShortcuts = 3200
  RemoveFiles = 3500; InstallFiles = 4000; CreateShortcuts = 4500; RegisterUser = 6000; RegisterProduct = 6100; PublishFeatures = 6300; PublishProduct = 6400
  InstallFinalize = 6600 }
Write-Table 'InstallExecuteSequence' 'Action', 'Condition', 'Sequence' 's72', 'S255', 'I2' 'Action' @($steps.Keys | ForEach-Object { , @($_, '', $steps[$_]) })
$steps = [ordered]@{ FindRelatedProducts = 25; CostInitialize = 800; FileCost = 900; CostFinalize = 1000; ExecuteAction = 1300 }
Write-Table 'InstallUISequence' 'Action', 'Condition', 'Sequence' 's72', 'S255', 'I2' 'Action' @($steps.Keys | ForEach-Object { , @($_, '', $steps[$_]) })

# The package. PowerShell cannot call these objects in the usual way.
function Invoke-It($it, $what, $kind, [object[]]$with) {
  # Without what PowerShell puts around a value that came from a function: the installer does not take that.
  $bare = New-Object object[] $with.Count
  for ($i = 0; $i -lt $bare.Length; $i++) { $bare[$i] = $with[$i].PSObject.BaseObject }
  try { , $it.GetType().InvokeMember($what, $kind, $null, $it, $bare) } catch { throw ""$what $bare`: $_"" }
}
$package = Join-Path (Resolve-Path $Out) ""$name-$version-$(if ($isArm) { 'arm64' } else { 'x64' }).msi""
if (Test-Path $package) { Remove-Item $package }
$installer = New-Object -ComObject WindowsInstaller.Installer
$database = Invoke-It $installer 'OpenDatabase' 'InvokeMethod' @(""$work\new.msi"", 3)
[IO.File]::WriteAllText(""$tables\_codes.idt"", ""`r`n`r`n65001`t_ForceCodepage`r`n"", $utf8)
[void](Invoke-It $database 'Import' 'InvokeMethod' @($tables, '_codes.idt'))
foreach ($table in Get-ChildItem $tables -Filter *.idt) {
  if ($table.Name -ne '_codes.idt') { [void](Invoke-It $database 'Import' 'InvokeMethod' @($tables, $table.Name)) }
}
$view = Invoke-It $database 'OpenView' 'InvokeMethod' @('INSERT INTO `_Streams` (`Name`, `Data`) VALUES (?, ?)')
$record = Invoke-It $installer 'CreateRecord' 'InvokeMethod' @(2)
[void](Invoke-It $record 'StringData' 'SetProperty' @(1, 'files.cab'))
[void](Invoke-It $record 'SetStream' 'InvokeMethod' @(2, ""$work\files.cab""))
[void](Invoke-It $view 'Execute' 'InvokeMethod' @($record))
[void](Invoke-It $view 'Close' 'InvokeMethod' @())
$information = Invoke-It $database 'SummaryInformation' 'GetProperty' @(12)
$values = [ordered]@{ 2 = 'Installation Database'; 3 = $name; 4 = $id; 7 = $(if ($isArm) { 'Arm64;1033' } else { 'x64;1033' })
  9 = '{' + [guid]::NewGuid().ToString().ToUpperInvariant() + '}'; 14 = 500; 15 = 10; 18 = 'dafny-plus'; 19 = 2 }   # 15: compressed, and without an administrator
foreach ($entry in $values.GetEnumerator()) { [void](Invoke-It $information 'Property' 'SetProperty' @([int]$entry.Key, $entry.Value)) }
[void](Invoke-It $information 'Persist' 'InvokeMethod' @())
[void](Invoke-It $database 'Commit' 'InvokeMethod' @())
foreach ($it in $information, $record, $view, $database, $installer) { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($it) }   # it holds the file
[GC]::Collect(); [GC]::WaitForPendingFinalizers()
Move-Item ""$work\new.msi"" $package
Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
Write-Output $package
"
}
