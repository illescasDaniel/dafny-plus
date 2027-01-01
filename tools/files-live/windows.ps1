# Folders that only Windows has, and what Plus.Files finds in them: windows.ps1 PROGRAM
# Needs PowerShell 7 and the right to make links. What it makes stays in a new folder below the one for temporary files: the machines of CI are used once.
param([string] $program)
$ErrorActionPreference = 'Stop'
$program = (Resolve-Path $program).Path
$temporary = if ($env:RUNNER_TEMP) { $env:RUNNER_TEMP } else { $env:TEMP }
$top = Join-Path ([IO.Path]::GetFullPath($temporary)) "files-live-$([Guid]::NewGuid().ToString('N').Substring(0, 8))"
$script:failed = 0
"in $top"

function Make($name, $files) {   # with \\?\, so that names are as they are written, also those that end in a dot
  $folder = Join-Path $top $name
  [void][IO.Directory]::CreateDirectory("\\?\$folder")
  foreach ($file in $files) {
    $path = "\\?\$folder\$($file.Replace('/', '\'))"
    [void][IO.Directory]::CreateDirectory($path.Substring(0, $path.LastIndexOf('\')))
    [IO.File]::WriteAllText($path, 'x')
  }
  $folder
}
function Run($command) { cmd /c $command | Out-Host; if ($LASTEXITCODE) { throw $command } }
function Same($what, $folder, $right) {
  $is = @(& $program $folder) -join '; '
  if ($is -ceq $right) { "ok: $what" } else { "FAILED: $what ($folder)"; "  is:     $is"; "  right:  $right"; $script:failed++ }
}
function Check($what, $folder, $files, $closed = '') {   # both separated by |
  $below = if ($closed) { 'PermissionDenied' } else { $files }
  Same $what $folder "below: $below; reachable: $files; closed: $closed"
}

$links = Make 'links' @('real/f.txt')
Run "mklink /J `"$links\j`" `"$links\real`""
Run "mklink /D `"$links\d`" `"$links\real`""
Run "mklink `"$links\lf`" `"$links\real\f.txt`""
Run "mklink /J `"$links\real\up`" `"$links`""
Check 'links are files, also those in a circle' $links 'd|j|lf|real/f.txt|real/up'
Check 'a folder that is a link itself' "$links\j" 'f.txt|up'

$denied = Make 'denied' @('closed/b.txt', 'open/a.txt', 'open/closed/c.txt')
Run "icacls `"$denied\closed`" /deny *S-1-1-0:(RD)"
Run "icacls `"$denied\open\closed`" /deny *S-1-1-0:(RD)"
Check 'closed folders' $denied 'open/a.txt' 'closed|open/closed'
Same 'a closed folder itself' "$denied\closed" 'below: PermissionDenied; reachable: PermissionDenied'

$names = 'dot./in.txt', 'dot/other.txt', 'f.', 'only./deep./a.txt', 'sp /in.txt'
$folder = Make 'names' $names
Check 'names that end in a dot or a space' $folder ($names -join '|')
Check 'the same with \\?\' "\\?\$folder" ($names -join '|')

$forms = Make 'forms' @('a/b/c.txt')
$slashes = $forms.Replace('\', '/')
foreach ($folder in $forms, "$forms\", $slashes, "$slashes/", "\\?\$forms", "\\?\$forms\", "\\.\$forms", "//?/$slashes") {
  Check "a folder as $folder" $folder 'a/b/c.txt'
}
$disk = $forms.Substring(0, 2)   # "D:"
$share = "localhost\$($disk[0])`$$($forms.Substring(2))"
if (Test-Path -LiteralPath "\\$share") {
  foreach ($folder in "\\$share", "\\?\UNC\$share") { Check "a folder as $folder" $folder 'a/b/c.txt' }
} else { "not tried: there is no \\$share" }
Push-Location $forms
Check 'the folder that the program is in' '.' 'a/b/c.txt'
Check 'a folder in that one' 'a' 'b/c.txt'
Check 'the one that the disk stands for' $disk 'a/b/c.txt'
Check 'a folder in the one that the disk stands for' "${disk}a" 'b/c.txt'
Pop-Location

$long = (@('abcdefghij') * 30 + 'end.txt') -join '/'
$deep = Make 'deep' @($long)
foreach ($folder in $deep, "\\?\$deep", "\\.\$deep") { Check "a path of 337 characters below $folder" $folder $long }
Push-Location $deep
Check 'the same below .' '.' $long
Pop-Location

if ($script:failed) { "$($script:failed) failed"; exit 1 }
'all fine'
