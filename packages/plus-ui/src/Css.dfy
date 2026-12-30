// Plus.Css: how an element looks, as a value.
//
//   const Card := Look([Padding("1rem"), Radius("8px"), Background("#fff"), Hover([Background("#eef")]), Narrow(600, [Padding("0.5rem")])])
//   ... Div([...]).Style(Card)
//
// Whatever the values are, the text is whole: each brace that opens is closed, and nothing gets out of its rule. A value that could is left out.
module Plus.Css {
  import Format
  import Text

  datatype Rule =
    | Set(name: string, value: string)
    // For this element when it is, or for what is inside of it: "&:hover", "& > p"; or for a kind of screen: "@media (...)".
    | When(selector: string, rules: seq<Rule>)

  // The text has the character `Self` where the selector of the element belongs.
  datatype Looks = Looks(text: string)

  const Self := '\U{1}'

  function Look(rules: seq<Rule>): Looks { Looks(Write([Self], rules)) }

  // Both; where they say the same thing, `more` counts.
  function Both(look: Looks, more: Looks): Looks { Looks(look.text + more.text) }

  // ---------------------------------------------------------------- what is safe

  predicate IsNameChar(c: char) { 'a' <= c <= 'z' || '0' <= c <= '9' || c == '-' }
  predicate IsName(name: string) { name != "" && forall c <- name :: IsNameChar(c) }

  // Whatever could end a value, a rule or the element <style>, or begin a comment that never ends.
  predicate IsQuiet(c: char) { ' ' <= c && c !in "{};<\\" }

  // A value: quotes and brackets are closed, and there is nothing of the above, nor "/*".
  predicate IsValue(value: string) { value != "" && (forall c <- value :: IsQuiet(c)) && IsClosed(value, 0, "", None_) }

  // `Url`: inside of url(...) without quotes.
  datatype Quote = None_ | Single | Double | Url

  // Is the bracket at `i` that of an address without quotes? There a quote is a mistake, and CSS then reads on to the next ")" whatever comes.
  predicate BeginsUrl(text: string, i: nat)
    requires i < |text|
  {
    i >= 3 && text[i - 3] in "uU" && text[i - 2] in "rR" && text[i - 1] in "lL"
    && var next := Text.SkipWhile(text, i + 1, (c: char) => c == ' '); next == |text| || text[next] !in "'\""
  }

  // `open`: the brackets that close those that are open, the innermost last.

  predicate IsClosed(text: string, i: nat, open: string, quote: Quote)
    requires i <= |text|
    decreases |text| - i
  {
    if i == |text| then open == "" && quote == None_
    else
      var c := text[i];
      if quote == Single then IsClosed(text, i + 1, open, if c == '\'' then None_ else quote)
      else if quote == Double then IsClosed(text, i + 1, open, if c == '"' then None_ else quote)
      else if quote == Url then c !in "'\"([" && IsClosed(text, i + 1, if c == ')' && open != "" then open[..|open| - 1] else open, if c == ')' then None_ else quote)
      else if c == '\'' then IsClosed(text, i + 1, open, Single)
      else if c == '"' then IsClosed(text, i + 1, open, Double)
      else if c == '(' then IsClosed(text, i + 1, open + ")", if BeginsUrl(text, i) then Url else quote)
      else if c == '[' then IsClosed(text, i + 1, open + "]", quote)
      else if c in ")]" then open != "" && open[|open| - 1] == c && IsClosed(text, i + 1, open[..|open| - 1], quote)
      else if c == '/' && i + 1 < |text| && text[i + 1] == '*' then false
      else IsClosed(text, i + 1, open, quote)
  }

  // "&" is the element. An "@" begins a condition, which holds for the element.
  predicate IsSelector(selector: string) { IsValue(selector) && (selector[0] == '@' || (selector[0] == '&' && ',' !in selector)) }

  // ---------------------------------------------------------------- the text

  function Write(self: string, rules: seq<Rule>): string
    decreases rules, 1
  {
    var own := Own(rules);
    (if own == "" then "" else self + "{" + own + "}") + Others(self, rules)
  }

  function Own(rules: seq<Rule>): string {
    if rules == [] then ""
    else (match rules[0]
          case Set(name, value) => if IsName(name) && IsValue(value) then name + ":" + value + ";" else ""
          case When(_, _) => "") + Own(rules[1..])
  }

  function Others(self: string, rules: seq<Rule>): string
    decreases rules, 0
  {
    if rules == [] then ""
    else (match rules[0]
          case Set(_, _) => ""
          case When(selector, inner) =>
            if !IsSelector(selector) then ""
            else if selector[0] == '@' then selector + "{" + Write(self, inner) + "}"
            else Write(self + selector[1..], inner)) + Others(self, rules[1..])
  }

  // The text for one element, with what selects it.
  function TextOf(text: string, selector: string): string {
    if text == "" then "" else TextOf(text[..|text| - 1], selector) + (if text[|text| - 1] == Self then selector else [text[|text| - 1]])
  } by method {
    var r := "";
    var from := 0;
    for i := 0 to |text|
      invariant from <= i
      invariant TextOf(text[..i], selector) == r + text[from..i]
    {
      assert text[..i + 1][..i] == text[..i];
      if text[i] == Self { r := r + text[from..i] + selector; from := i + 1; }
      else { assert text[from..i + 1] == text[from..i] + [text[i]]; }
    }
    assert text[..|text|] == text;
    return r + text[from..];
  }

  // ---------------------------------------------------------------- the proof

  // How many braces are open after the text; None when one closes that was not open.
  ghost function Depth(text: string, open: int): int {
    if text == "" then open
    else
      var before := Depth(text[..|text| - 1], open);
      if before < 0 then before else if text[|text| - 1] == '{' then before + 1 else if text[|text| - 1] == '}' then before - 1 else before
  }

  lemma DepthOf(a: string, b: string, open: int)
    ensures Depth(a + b, open) == if Depth(a, open) < 0 then Depth(a, open) else Depth(b, Depth(a, open))
  {
    if b == "" { assert a + b == a; }
    else {
      assert (a + b)[..|a + b| - 1] == a + b[..|b| - 1];
      DepthOf(a, b[..|b| - 1], open);
    }
  }

  lemma Quiet(text: string, open: nat)
    requires forall c <- text :: c !in "{}"
    ensures Depth(text, open) == open
  {
    if text != "" {
      assert text[|text| - 1] in text;
      Quiet(text[..|text| - 1], open);
    }
  }

  ghost predicate IsWhole(text: string) { forall open: nat :: Depth(text, open) == open }

  lemma WholeBoth(a: string, b: string)
    requires IsWhole(a) && IsWhole(b)
    ensures IsWhole(a + b)
  {
    forall open: nat ensures Depth(a + b, open) == open { DepthOf(a, b, open); }
  }

  lemma WholeInside(before: string, inner: string)
    requires (forall c <- before :: c !in "{}") && IsWhole(inner)
    ensures IsWhole(before + "{" + inner + "}")
  {
    forall open: nat ensures Depth(before + "{" + inner + "}", open) == open {
      Quiet(before, open);
      DepthOf(before, "{", open);
      assert "{"[..0] == "";
      assert Depth("{", open) == open + 1;
      DepthOf(before + "{", inner, open);
      DepthOf(before + "{" + inner, "}", open);
      assert "}"[..0] == "";
      assert Depth("}", open + 1) == open;
    }
  }

  lemma OwnQuiet(rules: seq<Rule>)
    ensures forall c <- Own(rules) :: c !in "{}"
  {
    if rules != [] { OwnQuiet(rules[1..]); }
  }

  // Every look is whole.
  lemma WriteWhole(self: string, rules: seq<Rule>)
    requires forall c <- self :: c !in "{}"
    ensures IsWhole(Write(self, rules))
    decreases rules, 1
  {
    OwnQuiet(rules);
    OthersWhole(self, rules);
    var own := Own(rules);
    forall open: nat ensures Depth(own, open) == open { Quiet(own, open); }
    if own != "" {
      WholeInside(self, own);
      WholeBoth(self + "{" + own + "}", Others(self, rules));
    } else {
      assert "" + Others(self, rules) == Others(self, rules);
    }
  }

  lemma OthersWhole(self: string, rules: seq<Rule>)
    requires forall c <- self :: c !in "{}"
    ensures IsWhole(Others(self, rules))
    decreases rules, 0
  {
    if rules != [] {
      OthersWhole(self, rules[1..]);
      match rules[0]
      case Set(_, _) =>
        assert Others(self, rules) == "" + Others(self, rules[1..]);
        assert Others(self, rules) == Others(self, rules[1..]);
      case When(selector, inner) =>
        if !IsSelector(selector) {
          assert "" + Others(self, rules[1..]) == Others(self, rules);
        } else if selector[0] == '@' {
          WriteWhole(self, inner);
          WholeInside(selector, Write(self, inner));
          WholeBoth(selector + "{" + Write(self, inner) + "}", Others(self, rules[1..]));
        } else {
          assert forall c <- selector :: IsQuiet(c);
          assert forall c <- selector[1..] :: c in selector;
          WriteWhole(self + selector[1..], inner);
          WholeBoth(Write(self + selector[1..], inner), Others(self, rules[1..]));
        }
    }
  }

  // ---------------------------------------------------------------- states and screens

  function Hover(rules: seq<Rule>): Rule { When("&:hover", rules) }
  function Active(rules: seq<Rule>): Rule { When("&:active", rules) }
  // Reached with the keyboard.
  function Focused(rules: seq<Rule>): Rule { When("&:focus-visible", rules) }
  function Off(rules: seq<Rule>): Rule { When("&:disabled", rules) }
  function First(rules: seq<Rule>): Rule { When("&:first-child", rules) }
  function Last(rules: seq<Rule>): Rule { When("&:last-child", rules) }
  // All elements with this name inside of it: Inside("p", [...]).
  function Inside(name: string, rules: seq<Rule>): Rule { When("& " + name, rules) }
  function Narrow(pixels: nat, rules: seq<Rule>): Rule { When("@media (max-width: " + Format.Nat(pixels) + "px)", rules) }
  function Wide(pixels: nat, rules: seq<Rule>): Rule { When("@media (min-width: " + Format.Nat(pixels) + "px)", rules) }
  function Dark(rules: seq<Rule>): Rule { When("@media (prefers-color-scheme: dark)", rules) }
  // For people who asked their system for less motion.
  function Still(rules: seq<Rule>): Rule { When("@media (prefers-reduced-motion: reduce)", rules) }

  // ---------------------------------------------------------------- properties; Set("name", "value") for all others

  function Color(value: string): Rule { Set("color", value) }
  function Background(value: string): Rule { Set("background", value) }
  function Padding(value: string): Rule { Set("padding", value) }
  function Margin(value: string): Rule { Set("margin", value) }
  function Border(value: string): Rule { Set("border", value) }
  function Radius(value: string): Rule { Set("border-radius", value) }
  function Shadow(value: string): Rule { Set("box-shadow", value) }
  function Outline(value: string): Rule { Set("outline", value) }
  function Opacity(value: string): Rule { Set("opacity", value) }
  function Cursor(value: string): Rule { Set("cursor", value) }

  function Width(value: string): Rule { Set("width", value) }
  function Height(value: string): Rule { Set("height", value) }
  function MaxWidth(value: string): Rule { Set("max-width", value) }
  function MinWidth(value: string): Rule { Set("min-width", value) }
  function MaxHeight(value: string): Rule { Set("max-height", value) }
  function MinHeight(value: string): Rule { Set("min-height", value) }
  function Overflow(value: string): Rule { Set("overflow", value) }

  function Font(value: string): Rule { Set("font-family", value) }
  function FontSize(value: string): Rule { Set("font-size", value) }
  function FontWeight(value: string): Rule { Set("font-weight", value) }
  function LineHeight(value: string): Rule { Set("line-height", value) }
  function LetterSpacing(value: string): Rule { Set("letter-spacing", value) }
  function TextAlign(value: string): Rule { Set("text-align", value) }
  function TextDecoration(value: string): Rule { Set("text-decoration", value) }
  function WhiteSpace(value: string): Rule { Set("white-space", value) }
  function ListStyle(value: string): Rule { Set("list-style", value) }

  function Display(value: string): Rule { Set("display", value) }
  function Position(value: string): Rule { Set("position", value) }
  function Inset(value: string): Rule { Set("inset", value) }
  function ZIndex(value: string): Rule { Set("z-index", value) }
  // The children next to each other, or below: Set("display", "flex") and its direction.
  function FlexDirection(value: string): Rule { Set("flex-direction", value) }
  function Flex(value: string): Rule { Set("flex", value) }
  function FlexWrap(value: string): Rule { Set("flex-wrap", value) }
  function Gap(value: string): Rule { Set("gap", value) }
  function AlignItems(value: string): Rule { Set("align-items", value) }
  function JustifyContent(value: string): Rule { Set("justify-content", value) }
  function GridColumns(value: string): Rule { Set("grid-template-columns", value) }

  function Transition(value: string): Rule { Set("transition", value) }
  function Transform(value: string): Rule { Set("transform", value) }
}
