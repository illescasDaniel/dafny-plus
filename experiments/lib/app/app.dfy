import Plus.IO
import opened Std.Wrappers
import Std.JSON.API
import Std.JSON.Values
import Std.Unicode.UnicodeStringsWithUnicodeChar
method Main() decreases * {
  var n := 0;
  while true decreases * {
    var l := IO.ReadLine();
    if l.None? { break; }
    n := n + 1;
    var v := Values.Object([("n", Values.Number(Values.Int(n))), ("line", Values.String(l.value))]);
    var r := API.Serialize(v);
    if r.Success? { var s := UnicodeStringsWithUnicodeChar.FromUTF8Checked(r.value); if s.Success? { print s.value, "\n"; } }
  }
}
