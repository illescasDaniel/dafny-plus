// Run with `lem test`. Plus.Tcp.LanAddress: which address it is depends on the machine.
module LanTests {
  import Plus.Tcp
  import opened Std.Wrappers

  method {:test} TheAddressHere() {
    var address := Tcp.LanAddress();
    if address.Some? {
      var text := address.value;
      expect |text| >= 7 && '.' in text && !("127." <= text) && !("169.254." <= text), text;
      expect forall c <- text :: '0' <= c <= '9' || c == '.', text;
      // It is an address of this machine: one can listen there.
      var listener := Tcp.Listen(0, text);
      expect listener.Success?, listener;
      listener.value.Stop();
    }
    var again := Tcp.LanAddress();
    expect again == address;
  }
}
