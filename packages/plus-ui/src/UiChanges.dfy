// Plus.UiChanges: what to do to a page so that it shows another one. Proved: afterwards it shows exactly that.
module Plus.UiChanges {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Html
  import opened Buffers

  // ---------------------------------------------------------------- what a browser has

  datatype Dom = DomText(text: string) | DomTag(name: string, attributes: map<string, Attribute>, children: seq<Dom>)

  ghost function Shown<D(!new)>(node: Node<D>): Dom {
    match node
    case Text(text) => DomText(text)
    case Tag(name, _, attributes, _, children) =>
      DomTag(name, Meaning(attributes), seq(|children|, i requires 0 <= i < |children| => Shown(children[i])))
  }

  ghost function ShownAll<D(!new)>(nodes: seq<Node<D>>): seq<Dom> { seq(|nodes|, i requires 0 <= i < |nodes| => Shown(nodes[i])) }

  // When one is there twice, the last one counts.
  ghost function Meaning(attributes: seq<Attribute>): map<string, Attribute> {
    if attributes == [] then map[] else Meaning(attributes[..|attributes| - 1])[attributes[|attributes| - 1].name := attributes[|attributes| - 1]]
  }

  // ---------------------------------------------------------------- what can be done to it

  datatype Patch<!D> =
    | Same
    | Replace(node: Node<D>)
    | Say(text: string)
    // `events` are the names of new ones to listen to.
    | Update(attributes: seq<Change>, events: seq<string>, children: Children<D>)

  datatype Change = Put(attribute: Attribute) | Remove(name: string)

  datatype Children<!D> =
    // As many as before, and these are different.
    | InPlace(changes: seq<At<D>>)
    // The first `front` and the last `back` stay where they are; these are between them.
    | Rebuilt(changes: seq<At<D>>, front: nat, items: seq<Item<D>>, back: nat)

  datatype At<!D> = At(index: nat, patch: Patch<D>)

  // One that was there already, at `index` between the front and the back, or a new one. What `stays` need not be moved: those are in the same order as before.
  datatype Item<!D> = Old(index: nat, patch: Patch<D>, stays: bool) | New(node: Node<D>)

  ghost function Apply<D(!new)>(patch: Patch<D>, dom: Dom): Dom
    decreases patch
  {
    match patch
    case Same => dom
    case Replace(node) => Shown(node)
    case Say(text) => DomText(text)
    case Update(attributes, _, children) =>
      if dom.DomText? then dom
      else DomTag(dom.name, ApplyChanges(attributes, dom.attributes), ApplyChildren(children, dom.children))
  }

  ghost function ApplyChanges(changes: seq<Change>, to: map<string, Attribute>): map<string, Attribute> {
    if changes == [] then to else ApplyChange(changes[|changes| - 1], ApplyChanges(changes[..|changes| - 1], to))
  }

  ghost function ApplyChange(change: Change, to: map<string, Attribute>): map<string, Attribute> {
    match change
    case Put(attribute) => to[attribute.name := attribute]
    case Remove(name) => to - {name}
  }

  ghost function ApplyChildren<D(!new)>(children: Children<D>, to: seq<Dom>): seq<Dom>
    decreases children
  {
    match children
    case InPlace(changes) => ApplyAll(children, |changes|, to)
    case Rebuilt(changes, front, items, back) =>
      if front + back > |to| then to
      else
        var there := ApplyAll(children, |changes|, to);
        there[..front] + ApplyItems(items, to[front..|to| - back]) + there[|to| - back..]
  }

  // The first n of them.
  ghost function ApplyAll<D(!new)>(children: Children<D>, n: nat, to: seq<Dom>): (r: seq<Dom>)
    requires n <= |children.changes|
    ensures |r| == |to|
    decreases children, n
  {
    if n == 0 then to
    else
      var last := children.changes[n - 1];
      var before := ApplyAll(children, n - 1, to);
      if last.index < |to| then before[last.index := Apply(last.patch, to[last.index])] else before
  }

  ghost function ApplyItems<D(!new)>(items: seq<Item<D>>, to: seq<Dom>): seq<Dom> {
    seq(|items|, i requires 0 <= i < |items| => ApplyItem(items[i], to))
  }

  ghost function ApplyItem<D(!new)>(item: Item<D>, to: seq<Dom>): Dom {
    match item
    case New(node) => Shown(node)
    case Old(index, patch, _) => if index < |to| then Apply(patch, to[index]) else DomText("")
  }

  // Can a browser do it? No element is wanted twice, and those that stay are in the order that they have.
  ghost predicate IsPossible<D(!new)>(items: seq<Item<D>>, count: nat) {
    (forall i | 0 <= i < |items| && items[i].Old? :: items[i].index < count)
    && (forall i, j | 0 <= i < j < |items| && items[i].Old? && items[j].Old? :: items[i].index != items[j].index)
    && (forall i, j | 0 <= i < j < |items| && items[i].Old? && items[j].Old? && items[i].stays && items[j].stays :: items[i].index < items[j].index)
  }

  // ---------------------------------------------------------------- attributes

  function NamesOf(attributes: seq<Attribute>): seq<string> { seq(|attributes|, i requires 0 <= i < |attributes| => attributes[i].name) }

  function Has(attributes: seq<Attribute>, name: string): bool { exists a <- attributes :: a.name == name }

  function Changes_(changes: seq<Change>, name: string): bool { exists c <- changes :: NameOf(c) == name }

  function NameOf(change: Change): string { match change case Put(attribute) => attribute.name case Remove(name) => name }

  lemma MeaningHas(attributes: seq<Attribute>, name: string)
    ensures name in Meaning(attributes) <==> Has(attributes, name)
    ensures name in Meaning(attributes) ==> Meaning(attributes)[name].name == name
  {
    if attributes != [] {
      MeaningHas(attributes[..|attributes| - 1], name);
      assert attributes == attributes[..|attributes| - 1] + [attributes[|attributes| - 1]];
    }
  }

  lemma MeaningOfOneMore(attributes: seq<Attribute>, i: nat)
    requires i < |attributes|
    ensures Meaning(attributes[..i + 1]) == Meaning(attributes[..i])[attributes[i].name := attributes[i]]
  {
    assert attributes[..i + 1][..i] == attributes[..i];
  }

  lemma OneMoreChange(changes: seq<Change>, change: Change, to: map<string, Attribute>)
    ensures ApplyChanges(changes + [change], to) == ApplyChange(change, ApplyChanges(changes, to))
  {
    assert (changes + [change])[..|changes|] == changes;
  }

  lemma OthersStay(changes: seq<Change>, to: map<string, Attribute>, name: string)
    requires !Changes_(changes, name)
    ensures (name in ApplyChanges(changes, to)) == (name in to)
    ensures name in to ==> ApplyChanges(changes, to)[name] == to[name]
  {
    if changes != [] {
      assert changes[|changes| - 1] in changes;
      OthersStay(changes[..|changes| - 1], to, name);
    }
  }

  method AttributeChanges(old_: seq<Attribute>, new_: seq<Attribute>) returns (changes: seq<Change>)
    ensures ApplyChanges(changes, Meaning(old_)) == Meaning(new_)
  {
    changes := [];
    // Nearly always the names are the same, in the same order.
    var n := |new_|;
    var i := 0;
    var isSame := |old_| == n;
    while isSame && i < n
      invariant 0 <= i <= n && (isSame ==> |old_| == n)
      invariant isSame ==> forall j | 0 <= j < i :: old_[j].name == new_[j].name
    {
      if old_[i].name == new_[i].name { i := i + 1; } else { isSame := false; }
    }
    if isSame { changes := SameNames(old_, new_); return; }
    ghost var to := Meaning(old_);
    forall name | name in to ensures Has(old_[0..], name) { MeaningHas(old_, name); assert old_[0..] == old_; }
    for i := 0 to |old_|
      invariant forall name :: name in ApplyChanges(changes, to) ==> name in to && (Has(new_, name) || Has(old_[i..], name))
    {
      var name := old_[i].name;
      if !Has(new_, name) {
        OneMoreChange(changes, Remove(name), to);
        changes := changes + [Remove(name)];
      }
      assert old_[i..] == [old_[i]] + old_[i + 1..];
    }
    ghost var before := changes;
    ghost var left := ApplyChanges(before, to);
    forall name | name in left ensures Has(new_, name) { MeaningHas(old_, name); }
    for i := 0 to n
      invariant forall name :: name in ApplyChanges(changes, to) <==> name in left || name in Meaning(new_[..i])
      invariant forall name :: name in Meaning(new_[..i]) ==> ApplyChanges(changes, to)[name] == Meaning(new_[..i])[name]
    {
      OneMoreChange(changes, Put(new_[i]), to);
      MeaningOfOneMore(new_, i);
      changes := changes + [Put(new_[i])];
    }
    assert new_[..n] == new_;
    forall name | name in left ensures name in Meaning(new_) { MeaningHas(new_, name); }
  }

  method SameNames(old_: seq<Attribute>, new_: seq<Attribute>) returns (changes: seq<Change>)
    requires |old_| == |new_| && forall i | 0 <= i < |old_| :: old_[i].name == new_[i].name
    ensures ApplyChanges(changes, Meaning(old_)) == Meaning(new_)
  {
    changes := [];
    ghost var to := Meaning(old_);
    for i := 0 to |new_|
      invariant forall name :: Changes_(changes, name) ==> name in ApplyChanges(changes, to) && name in Meaning(new_[..i]) && ApplyChanges(changes, to)[name] == Meaning(new_[..i])[name]
      invariant forall name :: !Changes_(changes, name) ==> (name in Meaning(new_[..i]) <==> name in Meaning(old_[..i]))
      invariant forall name :: !Changes_(changes, name) && name in Meaning(new_[..i]) ==> Meaning(new_[..i])[name] == Meaning(old_[..i])[name]
    {
      MeaningOfOneMore(new_, i);
      MeaningOfOneMore(old_, i);
      // One that is there twice, and changed the first time, has to be put again.
      if old_[i] != new_[i] || (changes != [] && Changes_(changes, new_[i].name)) {
        OneMoreChange(changes, Put(new_[i]), to);
        ghost var before := changes;
        changes := changes + [Put(new_[i])];
        forall name ensures Changes_(changes, name) <==> Changes_(before, name) || name == new_[i].name {
          assert Put(new_[i]) in changes;
          if Changes_(before, name) { var c :| c in before && NameOf(c) == name; assert c in changes; }
          if Changes_(changes, name) { var c :| c in changes && NameOf(c) == name; assert c in before || c == Put(new_[i]); }
        }
      }
    }
    assert new_[..|new_|] == new_ && old_[..|old_|] == old_;
    forall name | !Changes_(changes, name)
      ensures (name in ApplyChanges(changes, to)) == (name in to) && (name in to ==> ApplyChanges(changes, to)[name] == to[name])
    { OthersStay(changes, to, name); }
    assert ApplyChanges(changes, to).Keys == Meaning(new_).Keys;
  }

  // ---------------------------------------------------------------- elements

  // The same object. Two that are not can still be equal.
  function {:extern "Plus.UiExterns", "IsSame"} {:axiom} IsSame<D(!new)>(a: Node<D>, b: Node<D>): (r: bool)
    ensures r ==> a == b

  // The same for lists.
  function {:extern "Plus.UiExterns", "IsSameList"} {:axiom} IsSameList<T>(a: seq<T>, b: seq<T>): (r: bool)
    ensures r ==> a == b

  function KeyOf<D>(node: Node<D>): string { if node.Tag? then node.key else "" }

  // What turns a page that shows `last` into one that shows `next`.
  // By itself, as the solver needs luck among all that Difference knows.
  lemma UpdateIsRight<D(!new)>(last: Node<D>, next: Node<D>, attributes: seq<Change>, events: seq<string>, children: Children<D>)
    requires last.Tag? && next.Tag? && last.name == next.name
    requires ApplyChanges(attributes, Meaning(last.attributes)) == Meaning(next.attributes)
    requires ApplyChildren(children, ShownAll(last.children)) == ShownAll(next.children)
    ensures Apply(Update(attributes, events, children), Shown(last)) == Shown(next)
  { assert Shown(last).children == ShownAll(last.children) && Shown(next).children == ShownAll(next.children); }

  lemma NothingChanged<D(!new)>(last: Node<D>, next: Node<D>)
    requires last.Tag? && next.Tag? && last.name == next.name && Meaning(last.attributes) == Meaning(next.attributes)
    requires ShownAll(last.children) == ShownAll(next.children)
    ensures Shown(last) == Shown(next)
  { assert Shown(last).children == ShownAll(last.children) && Shown(next).children == ShownAll(next.children); }

  method {:isolate_assertions} Difference<D(!new)>(last: Node<D>, next: Node<D>) returns (patch: Patch<D>)
    ensures Apply(patch, Shown(last)) == Shown(next)
    decreases next, 2
  {
    if IsSame(last, next) { return Same; }
    if last.Text? && next.Text? { return if last.text == next.text then Same else Say(next.text); }
    if last.Text? || next.Text? || last.name != next.name || last.key != next.key { return Replace(next); }
    var attributes := [];
    // Nearly always there are none, or they are the list of the last time: see Alone in Ui.dfy.
    if (last.attributes != [] || next.attributes != []) && !IsSameList(last.attributes, next.attributes) {
      attributes := AttributeChanges(last.attributes, next.attributes);
    }
    var events := [];
    if next.listeners != [] { events := NewEvents(last.listeners, next.listeners); }
    assert ApplyChanges(attributes, Meaning(last.attributes)) == Meaning(next.attributes);
    if last.children == [] && next.children == [] {
      if attributes == [] && events == [] { NothingChanged(last, next); return Same; }
      UpdateIsRight(last, next, attributes, events, InPlace([]));
      return Update(attributes, events, InPlace([]));
    }
    var children := ChildrenDifference(last.children, next);
    if attributes == [] && events == [] && children.InPlace? && children.changes == [] {
      NothingChanged(last, next);
      return Same;
    }
    UpdateIsRight(last, next, attributes, events, children);
    return Update(attributes, events, children);
  }

  method NewEvents<D>(last: seq<Listener<D>>, next: seq<Listener<D>>) returns (events: seq<string>) {
    events := [];
    for i := 0 to |next| {
      if (i >= |last| || last[i].event != next[i].event) && !(exists j | 0 <= j < |last| :: last[j].event == next[i].event) { events := events + [next[i].event]; }
    }
  }

  lemma ShorterPrefix<T>(a: seq<T>, b: seq<T>, n: nat)
    requires 0 < n <= |a| && n <= |b| && a[..n] == b[..n]
    ensures a[..n - 1] == b[..n - 1] && a[n - 1] == b[n - 1]
  {
    assert a[..n - 1] == a[..n][..n - 1] && b[..n - 1] == b[..n][..n - 1];
    assert a[n - 1] == a[..n][n - 1] && b[n - 1] == b[..n][n - 1];
  }

  lemma OnlyChanges<D(!new)>(a: Children<D>, b: Children<D>, n: nat, doms: seq<Dom>)
    requires n <= |a.changes| && n <= |b.changes| && a.changes[..n] == b.changes[..n]
    ensures ApplyAll(a, n, doms) == ApplyAll(b, n, doms)
  {
    if n > 0 {
      ShorterPrefix(a.changes, b.changes, n);
      OnlyChanges(a, b, n - 1, doms);
    }
  }

  // After these changes, next[i] became result[i].
  ghost function After<D(!new)>(changes: seq<At<D>>, doms: seq<Dom>): (r: seq<Dom>)
    ensures |r| == |doms|
  {
    ApplyAll(InPlace(changes), |changes|, doms)
  }

  lemma OneMoreAt<D(!new)>(changes: seq<At<D>>, at: At<D>, doms: seq<Dom>)
    requires at.index < |doms|
    ensures After(changes + [at], doms) == After(changes, doms)[at.index := Apply(at.patch, doms[at.index])]
  {
    OnlyChanges(InPlace(changes), InPlace(changes + [at]), |changes|, doms);
  }

  lemma ShownPart<D(!new)>(nodes: seq<Node<D>>, from: nat, to: nat)
    requires from <= to <= |nodes|
    ensures ShownAll(nodes[from..to]) == ShownAll(nodes)[from..to]
  {}

  // After these changes the first `front` and the last `back` are as they shall be, and the ones between them as they were.
  // Opaque, with a lemma for each step: with all of it in view, the proof of ChildrenDifference needed luck.
  opaque ghost predicate Reached<D(!new)>(changes: seq<At<D>>, was: seq<Dom>, becomes: seq<Dom>, front: nat, back: nat)
    requires front + back <= |was| && front + back <= |becomes|
  {
    var there := After(changes, was);
    && there[..front] == becomes[..front]
    && there[front..|was| - back] == was[front..|was| - back]
    && there[|was| - back..] == becomes[|becomes| - back..]
  }

  lemma ReachedAtFirst<D(!new)>(was: seq<Dom>, becomes: seq<Dom>)
    ensures Reached<D>([], was, becomes, 0, 0)
  { reveal Reached(); }

  // One more at the front, or at the back: `now` are the changes with those of this one.
  lemma ReachedFront<D(!new)>(changes: seq<At<D>>, now: seq<At<D>>, was: seq<Dom>, becomes: seq<Dom>, front: nat)
    requires front < |was| && front < |becomes| && Reached(changes, was, becomes, front, 0)
    requires After(now, was) == After(changes, was)[front := becomes[front]]
    ensures Reached(now, was, becomes, front + 1, 0)
  {
    reveal Reached();
    var before, there := After(changes, was), After(now, was);
    assert there[..front + 1] == before[..front] + [becomes[front]] == becomes[..front + 1];
    assert there[front + 1..|was|] == before[front..|was|][1..] == was[front..|was|][1..] == was[front + 1..|was|];
    assert there[|was|..] == [] == becomes[|becomes|..];
  }

  lemma ReachedBack<D(!new)>(changes: seq<At<D>>, now: seq<At<D>>, was: seq<Dom>, becomes: seq<Dom>, front: nat, back: nat)
    requires front + back < |was| && front + back < |becomes| && Reached(changes, was, becomes, front, back)
    requires After(now, was) == After(changes, was)[|was| - 1 - back := becomes[|becomes| - 1 - back]]
    ensures Reached(now, was, becomes, front, back + 1)
  {
    reveal Reached();
    var before, there, index := After(changes, was), After(now, was), |was| - 1 - back;
    assert before[index + 1..] == before[|was| - back..] == becomes[|becomes| - back..];
    assert there[index..] == [becomes[|becomes| - 1 - back]] + before[index + 1..] == becomes[|becomes| - 1 - back..];
    assert there[..front] == before[..front];
    BeforeTheChange(before, becomes[|becomes| - 1 - back], front, index);
    PartOfPart(before, front, index, |was| - back);
    PartOfPart(was, front, index, |was| - back);
  }

  // Said for each element: for the whole part at once, the solver needed luck.
  lemma BeforeTheChange<T>(s: seq<T>, x: T, from: nat, index: nat)
    requires from <= index < |s|
    ensures s[index := x][from..index] == s[from..index]
  {
    var part := s[index := x][from..index];
    forall i | 0 <= i < index - from ensures part[i] == s[from..index][i] { assert part[i] == s[index := x][from + i] == s[from + i]; }
  }

  lemma PartOfPart<T>(s: seq<T>, from: nat, to: nat, end: nat)
    requires from <= to <= end <= |s|
    ensures s[from..end][..to - from] == s[from..to]
  {
    forall i | 0 <= i < to - from ensures s[from..end][..to - from][i] == s[from..to][i] { assert s[from..end][i] == s[from + i]; }
  }

  // What is there at a place that was not reached yet.
  lemma NotReached<D(!new)>(changes: seq<At<D>>, was: seq<Dom>, becomes: seq<Dom>, front: nat, back: nat, index: nat)
    requires front + back <= |was| && front + back <= |becomes| && Reached(changes, was, becomes, front, back)
    requires front <= index < |was| - back
    ensures After(changes, was)[index] == was[index]
  {
    reveal Reached();
    assert After(changes, was)[index] == After(changes, was)[front..|was| - back][index - front];
  }

  lemma ReachedAll<D(!new)>(changes: seq<At<D>>, was: seq<Dom>, becomes: seq<Dom>)
    requires |was| == |becomes| && Reached(changes, was, becomes, |was|, 0)
    ensures ApplyChildren(InPlace(changes), was) == becomes
  {
    reveal Reached();
    assert After(changes, was) == After(changes, was)[..|was|];
  }

  // And those between them are made of `items`.
  lemma ReachedBetween<D(!new)>(changes: seq<At<D>>, was: seq<Dom>, becomes: seq<Dom>, front: nat, items: seq<Item<D>>, back: nat)
    requires front + back <= |was| && front + back <= |becomes| && Reached(changes, was, becomes, front, back)
    requires ApplyItems(items, was[front..|was| - back]) == becomes[front..|becomes| - back]
    ensures ApplyChildren(Rebuilt(changes, front, items, back), was) == becomes
  {
    reveal Reached();
    OnlyChanges(Rebuilt(changes, front, items, back), InPlace(changes), |changes|, was);
    assert becomes == becomes[..front] + becomes[front..|becomes| - back] + becomes[|becomes| - back..];
  }

  // What turns the one at `index` from `last` into `next`, added to the changes.
  method OneDifference<D(!new)>(last: Node<D>, next: Node<D>, index: nat, changes: Buffer<At<D>>, ghost was: seq<Dom>)
    requires changes.Valid() && index < |was| && was[index] == Shown(last) == After(changes.all, was)[index]
    modifies changes.Own()
    ensures changes.Valid() && fresh(changes.Own() - old(changes.Own()))
    ensures After(changes.all, was) == old(After(changes.all, was))[index := Shown(next)]
    decreases next, 3
  {
    var patch := Difference(last, next);
    if patch.Same? { return; }
    OneMoreAt(changes.all, At(index, patch), was);
    changes.Put(At(index, patch));
  }

  method {:isolate_assertions} ChildrenDifference<D(!new)>(last: seq<Node<D>>, whole: Node<D>) returns (children: Children<D>)
    requires whole.Tag?
    ensures ApplyChildren(children, ShownAll(last)) == ShownAll(whole.children)
    ensures children.InPlace? ==> |last| == |whole.children|
    decreases whole, 1
  {
    var next := whole.children;
    ghost var was := ShownAll(last);
    ghost var becomes := ShownAll(next);
    var n := Size(last);
    var m := Size(next);
    var least := if n < m then n else m;
    // One in each, as in most elements: a text, or the link in a cell.
    if n == 1 && m == 1 && (IsSame(last[0], next[0]) || KeyOf(last[0]) == KeyOf(next[0])) {
      var patch: Patch<D> := Same;
      if !IsSame(last[0], next[0]) { patch := Difference(last[0], next[0]); }
      if patch.Same? { return InPlace([]); }
      OneMoreAt([], At(0, patch), was);
      return InPlace([At(0, patch)]);
    }
    var changes := new Buffer<At<D>>();
    ReachedAtFirst<D>(was, becomes);
    // From the front, as far as they are the same ones.
    var front: uint32 := 0;
    while front < least
      invariant changes.Valid() && fresh(changes.Own())
      invariant 0 <= front <= least && Reached(changes.all, was, becomes, front as nat, 0)
    {
      var a, b := last[front], next[front];
      ghost var before := changes.all;
      NotReached(before, was, becomes, front as nat, 0, front as nat);
      if !IsSame(a, b) {
        if KeyOf(a) != KeyOf(b) { break; }
        OneDifference(a, b, front as nat, changes, was);
      }
      ReachedFront(before, changes.all, was, becomes, front as nat);
      front := front + 1;
    }
    if front == n && front == m {
      var all := changes.Contents();
      ReachedAll(all, was, becomes);
      return InPlace(all);
    }
    // And last the back.
    var back: uint32 := 0;
    while back < least - front
      invariant changes.Valid() && fresh(changes.Own())
      invariant 0 <= back <= least - front && Reached(changes.all, was, becomes, front as nat, back as nat)
      decreases least - back
    {
      var index := n - 1 - back;
      var a, b := last[index], next[m - 1 - back];
      ghost var before := changes.all;
      NotReached(before, was, becomes, front as nat, back as nat, index as nat);
      if !IsSame(a, b) {
        if KeyOf(a) != KeyOf(b) { break; }
        OneDifference(a, b, index as nat, changes, was);
      }
      ReachedBack(before, changes.all, was, becomes, front as nat, back as nat);
      back := back + 1;
    }
    var items := Between(last[front..n - back], whole, front as nat, (m - back) as nat);
    var all := changes.Contents();
    ShownPart(last, front as nat, (n - back) as nat);
    ShownPart(next, front as nat, (m - back) as nat);
    ReachedBetween(all, was, becomes, front as nat, items, back as nat);
    children := Rebuilt(all, front as nat, items, back as nat);
  }

  // Where the elements with these keys are, for lists that changed their order. What it finds is looked at before it is used, so nothing is taken on trust.
  type {:extern "Plus.UiExterns", "Places"} Places
  // Of those that are not `taken` yet.
  method {:extern "Plus.UiExterns", "PlacesOf"} PlacesOf<D(!new)>(nodes: seq<Node<D>>, taken: array<bool>) returns (places: Places)
  // -1: nowhere.
  method {:extern "Plus.UiExterns", "PlaceIn"} PlaceIn(places: Places, key: string) returns (index: int)

  method Between<D(!new)>(last: seq<Node<D>>, whole: Node<D>, start: nat, end: nat) returns (items: seq<Item<D>>)
    requires whole.Tag? && start <= end <= |whole.children|
    ensures ApplyItems(items, ShownAll(last)) == ShownAll(whole.children[start..end])
    ensures IsPossible(items, |last|)
    decreases whole, 0
  {
    ghost var was := ShownAll(last);
    ghost var becomes := ShownAll(whole.children[start..end]);
    var count := end - start;
    var all := new Buffer<Item<D>>();
    if last == [] || count == 0 {
      for i := 0 to count
        invariant all.Valid() && fresh(all.Own())
        invariant |all.all| == i && forall j | 0 <= j < i :: all.all[j].New? && Shown(all.all[j].node) == becomes[j]
      {
        var node := whole.children[start + i];
        assert becomes[i] == Shown(node) by { assert whole.children[start..end][i] == node; }
        all.Put(New(node));
      }
      items := all.Contents();
      return;
    }
    var from := Origins(last, whole.children, start, end);
    var stays := Staying(from);
    ghost var froms, all_ := from[..], stays[..];
    var most := Size(whole.children);
    var n := (end - start) as uint32;
    for i: uint32 := 0 to n
      invariant all.Valid() && fresh(all.Own()) && from !in all.Own() && stays !in all.Own()
      invariant from[..] == froms && stays[..] == all_
      invariant |all.all| == i as nat
      invariant forall j | 0 <= j < i as nat :: ApplyItem(all.all[j], was) == becomes[j]
      invariant forall j | 0 <= j < i as nat && all.all[j].Old? :: all.all[j].index == from[j] as int && all.all[j].stays == stays[j]
    {
      var node := whole.children[start + i as nat];
      assert whole.children[start..end][i] == node;
      if from[i] >= 0 {
        var patch: Patch<D> := Same;
        if !IsSame(last[from[i]], node) { patch := Difference(last[from[i]], node); }
        all.Put(Old(from[i] as nat, patch, stays[i]));
      } else {
        all.Put(New(node));
      }
    }
    items := all.Contents();
  }

  // from[i]: where next[start + i] was, or -1.
  method Origins<D(!new)>(last: seq<Node<D>>, next: seq<Node<D>>, start: nat, end: nat) returns (from: array<int32>)
    requires start <= end <= |next|
    ensures fresh(from) && from.Length == end - start
    ensures forall i | 0 <= i < from.Length :: -1 <= from[i] as int < |last|
    ensures forall i, j | 0 <= i < j < from.Length && from[i] >= 0 :: from[i] != from[j]
  {
    var all := Size(next);
    var n := (end - start) as uint32;
    var before := Size(last);
    from := new int32[n](_ => -1);
    var isUsed := new bool[|last|](_ => false);
    // Most of the time most of them are where they were, and the same objects: after two rows were swapped, or one text changed. Those need no keys.
    var least := if n < before then n else before;
    var found: uint32 := 0;
    for i: uint32 := 0 to least
      invariant fresh(from) && fresh(isUsed) && found <= i
      invariant forall j | 0 <= j < from.Length :: from[j] == -1 || (from[j] as int == j < i as int && isUsed[j])
    {
      if IsSame(last[i], next[start + i as nat]) {
        from[i] := i as int32;
        isUsed[i] := true;
        found := found + 1;
      }
    }
    if found == n { return; }
    var places := PlacesOf(last, isUsed);
    for i: uint32 := 0 to n
      invariant fresh(from) && fresh(isUsed)
      invariant forall j | 0 <= j < from.Length :: -1 <= from[j] as int < |last|
      invariant forall j | 0 <= j < from.Length && from[j] >= 0 :: isUsed[from[j]]
      invariant forall j, k | 0 <= j < k < from.Length && from[j] >= 0 :: from[j] != from[k]
    {
      if from[i] < 0 {
        var key := KeyOf(next[start + i as nat]);
        if key != "" {
          var index := PlaceIn(places, key);
          if 0 <= index < before as int && !isUsed[index] {
            from[i] := index as int32;
            isUsed[index] := true;
          }
        }
      }
    }
  }

  // Those that need not move: as many as possible that are in the same order as before. That they are in that order is proved, and not that there are no more.
  method Staying(from: array<int32>) returns (stays: array<bool>)
    ensures fresh(stays) && stays.Length == from.Length
    ensures forall i | 0 <= i < from.Length && stays[i] :: from[i] >= 0
    ensures forall i, j | 0 <= i < j < from.Length && stays[i] && stays[j] :: from[i] < from[j]
  {
    if from.Length == 0 { return new bool[0]; }
    var all := from[..];
    var size := Size(all);
    var n := size as int32;
    // ends[k]: where the smallest end is of those with k + 1 elements; before[i]: the element in front of i.
    var ends := new int32[n](_ => -1);
    var before := new int32[n](_ => -1);
    var longest: int32 := 0;
    for i: int32 := 0 to n
      invariant 0 <= longest <= i
      invariant forall k | 0 <= k < longest :: 0 <= ends[k] < i && from[ends[k]] >= 0
      invariant forall j | 0 <= j < i && before[j] >= 0 :: before[j] < j && 0 <= from[before[j]] < from[j]
      invariant forall j | 0 <= j < n :: before[j] >= -1 && (j >= i ==> before[j] == -1)
    {
      if from[i] >= 0 {
        var low, high: int32 := 0, longest;
        if longest > 0 && from[ends[longest - 1]] < from[i] { low := longest; }   // nearly always
        while low < high
          invariant 0 <= low <= high <= longest
        {
          var middle := low + (high - low) / 2;
          if from[ends[middle]] < from[i] { low := middle + 1; } else { high := middle; }
        }
        if low > 0 && from[ends[low - 1]] < from[i] { before[i] := ends[low - 1]; }
        ends[low] := i;
        if low == longest { longest := longest + 1; }
      }
    }
    stays := new bool[n](_ => false);
    if longest == 0 { return; }
    var at := ends[longest - 1];
    ghost var befores := before[..];
    while at >= 0
      invariant before[..] == befores
      invariant -1 <= at < n
      invariant at >= 0 ==> from[at] >= 0
      invariant fresh(stays)
      invariant forall i | 0 <= i < n && stays[i] :: at < i && from[i] >= 0 && (at >= 0 ==> from[at] < from[i])
      invariant forall i, j | 0 <= i < j < n && stays[i] && stays[j] :: from[i] < from[j]
      decreases at
    {
      stays[at] := true;
      at := before[at];
    }
  }
}
