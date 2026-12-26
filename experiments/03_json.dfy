import opened Std.Wrappers
import Std.JSON.API
import Std.JSON.Values
import Std.Unicode.UnicodeStringsWithUnicodeChar
method Main() {
  var v := Values.Object([("name", Values.String("dafny")), ("ok", Values.Bool(true))]);
  var r := API.Serialize(v);
  match r {
    case Success(bytes) => print |bytes|, " bytes\n";
    case Failure(e) => print "error\n";
  }
}
