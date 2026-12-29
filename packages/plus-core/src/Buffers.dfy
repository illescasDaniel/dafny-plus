// Plus.Buffers: a sequence that grows at its end. For the loop inside a `function ... by method`, where appending to a sequence for
// each element would be slow: a program that writes text character by character writes it into a buffer.
//
//   var b := new Buffer<char>();
//   b.Put('a'); b.PutAll("bc");
//   var s := b.Contents();      s == "abc", and that is what the verifier knows
module Plus.Buffers {
  import opened Std.BoundedInts

  const Most := 0x7FFF_FFFF

  // The length of a sequence as a machine integer. In .NET no sequence has more elements than this. Were there one, the program would stop here,
  // and not go on with a wrong number.
  method Size<T>(s: seq<T>) returns (n: uint32)
    ensures n as int == |s| <= Most
  {
    expect |s| <= Most, "a sequence with 2^31 elements or more";
    return |s| as uint32;
  }

  const Largest: uint32 := 8192    // elements in one array: larger ones cost the garbage collector more
  const LongText: uint32 := 128    // from this length on, a sequence is taken as it is, and not copied one by one

  // For the step of a loop over a sequence. As an `assert` in the loop, with much else to look at, this fails now and then.
  lemma OneMore<T>(s: seq<T>, from: nat, to: nat)
    requires from <= to < |s|
    ensures s[from..to + 1] == s[from..to] + [s[to]]
  {}

  // s[from..from + n] into a[start..].
  method Copy<T>(s: seq<T>, from: uint32, a: array<T>, start: uint32, n: uint32)
    requires from as int + n as int <= |s| <= Most && start as int + n as int <= a.Length <= Largest as int
    modifies a
    ensures a[..start + n] == old(a[..start]) + s[from..from + n]
  {
    ghost var before := a[..start];
    for i: uint32 := 0 to n
      invariant a[..start + i] == before + s[from..from + i]
    {
      a[start + i] := s[from + i];
      assert a[..start + i + 1] == a[..start + i] + [s[from + i]];
      OneMore(s, from as nat, from as nat + i as nat);
    }
  }

  class Buffer<T(0)> {
    ghost var all: seq<T>           // everything that was put here
    var front: seq<T>               // the first part of it
    var last: array<T>              // and the rest, in last[..used]
    var used: uint32
    var room: uint32                // last.Length

    ghost predicate Valid()
      reads this, last
    {
      && last.Length == room as int <= Largest as int
      && used <= room
      && all == front + last[..used]
    }

    // What a method changes that puts something here.
    ghost function Own(): set<object>
      reads this
    {
      {this, last}
    }

    // room: for so many elements at first. Worth a thought where many small sequences are made.
    constructor (room: uint32 := 16)
      requires 0 < room <= Largest
      ensures Valid() && fresh(Own()) && all == []
    {
      last := new T[room];
      this.room, used, front, all := room, 0, [], [];
    }

    method Put(x: T)
      requires Valid()
      modifies Own()
      ensures Valid() && fresh(Own() - old(Own())) && all == old(all) + [x]
    {
      if used == room { Move(); }
      ghost var before := last[..used];
      last[used] := x;
      used := used + 1;
      all := all + [x];
      assert last[..used] == before + [x];
    }

    method PutAll(s: seq<T>)
      requires Valid()
      modifies Own()
      ensures Valid() && fresh(Own() - old(Own())) && all == old(all) + s
    {
      var n := Size(s);
      if n >= LongText {
        if used > 0 {
          var filled := Filled();
          front := front + filled;
        }
        used := 0;
        front := front + s;
        all := all + s;
        return;
      }
      for i: uint32 := 0 to n
        invariant Valid() && fresh(Own() - old(Own())) && all == old(all) + s[..i]
      {
        Put(s[i]);
        OneMore(s, 0, i as nat);
      }
      assert s[..n] == s;
    }

    // s[from..to], after what is there.
    method PutPart(s: seq<T>, from: uint32, to: uint32)
      requires Valid() && from as int <= to as int <= |s| <= Most
      modifies Own()
      ensures Valid() && fresh(Own() - old(Own())) && all == old(all) + s[from..to]
    {
      if to - from >= LongText {
        PutAll(s[from..to]);
        return;
      }
      var done := from;
      while done < to
        invariant from <= done <= to && Valid() && fresh(Own() - old(Own())) && all == old(all) + s[from..done]
      {
        if used == room { Move(); }
        var part := if to - done <= room - used then to - done else room - used;
        ghost var before := last[..used];
        Copy(s, done, last, used, part);
        ghost var more := s[done..done + part];
        assert front + (before + more) == front + before + more;
        used := used + part;
        all := all + more;
        assert s[from..done + part] == s[from..done] + s[done..done + part];
        done := done + part;
      }
    }

    // Makes room, once the array is full: a larger one, or, when it is as large as they get, a part of `front`.
    method Move()
      requires Valid()
      modifies this
      ensures Valid() && fresh(Own() - old(Own())) && all == old(all) && used < room
      ensures old(used) == old(room) == Largest ==> used == 0
    {
      if room == Largest {
        front := front + last[..used];
        used := 0;
        return;
      }
      var larger := if room >= Largest / 4 then Largest else room * 4;
      if room < 4 { larger := 16; }
      var next := new T[larger];
      for i: uint32 := 0 to used
        invariant fresh(next) && Valid() && all == old(all) && used == old(used) && last == old(last) && room == old(room)
        invariant used <= room < larger && forall k | 0 <= k < i as int :: next[k] == last[k]
      {
        next[i] := last[i];
      }
      assert next[..used] == last[..used];
      last, room := next, larger;
    }

    method Contents() returns (s: seq<T>)
      requires Valid()
      ensures s == all
    {
      s := Filled();
      if front != [] { s := front + s; }
    }

    method Filled() returns (s: seq<T>)
      requires Valid()
      ensures s == last[..used]
    {
      return last[..used];
    }
  }
}
