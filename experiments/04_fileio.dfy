import Std.FileIO
import opened Std.Wrappers
method Main() {
  var r := FileIO.ReadBytesFromFile("04_fileio.dfy");
  match r { case Success(b) => print |b|, "\n"; case Failure(e) => print e, "\n"; }
}
