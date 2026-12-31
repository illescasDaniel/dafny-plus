// Plus.Jwt: signed tokens (JSON Web Tokens, RFC 7519): who somebody is, signed by whoever checked it.
//
//   var token := Jwt.SignWith(Jwt.Claims(subject := Some("17"), expires := Some(now + Jwt.Hour)), secret);
//   Jwt.Check(token, now, Jwt.Rules([Jwt.Known(Jwt.Shared(secret))]))        // Success(claims), or why not
//
// Times are milliseconds since 1970, as everywhere here; in a token they are whole seconds.
module Plus.Jwt {
  import opened Std.Wrappers
  import opened Std.BoundedInts
  import opened Json
  import Base64
  import Hash
  import Signatures
  import Crypto
  import Text
  import Numbers = Parse
  import Utf8

  const Minute := 60_000
  const Hour := 60 * Minute
  const Day := 24 * Hour

  // What the token says. `others` is all that has no place of its own; read it with a schema: Schema.Read(mine, Object(claims.others)).
  datatype Claims = Claims(
    subject: Option<string> := None,      // who it is about
    expires: Option<int> := None,
    issuer: Option<string> := None,       // who says so
    audience: seq<string> := [],          // for whom
    notBefore: Option<int> := None,
    issued: Option<int> := None,
    id: Option<string> := None,
    others: seq<(string, Json)> := [])

  // A secret that both sides have. Nobody guesses 32 bytes, but the words of a person are tried in minutes, without asking you.
  type Secret = s: seq<uint8> | |s| >= 32 witness seq(32, _ => 0)

  // Do not print a key or write it to a log: it has the secret in it.
  // Which signature is right. The key says how it is made (HS256, ES256, RS256), never the token.
  datatype Key = Shared(secret: Secret) | Theirs(key: Signatures.PublicKey) {
    function Algorithm(): string { match this case Shared(_) => "HS256" case Theirs(key) => if key.kind.Es256? then "ES256" else "RS256" }

    predicate Signs(bytes: seq<uint8>, signature: seq<uint8>) {
      match this
      case Shared(secret) => Hash.SameSecret(Hash.HmacSha256(secret, bytes), signature)
      case Theirs(key) => Signatures.IsSigned(key, bytes, signature)
    }
  }

  // With an id, a token that names another key is not tried with this one. So keys can be changed: the new one next to the old one for a while.
  datatype Known = Known(key: Key, id: string := "")

  datatype Rules = Rules(
    keys: seq<Known>,
    // When there is one, the token has to name it. A token for an audience is refused when there is none here: it was made for somebody else.
    audience: Option<string> := None,
    issuer: Option<string> := None,
    // How far clocks may be apart.
    leeway: nat := Minute,
    // Whether a token without an end is refused: it would be good for ever, also when it is stolen.
    mustExpire: bool := true)

  // For tokens of a service that others log in with, with its keys: KeysOf. Say whose they are, since some services sign for many with the same keys.
  function RulesFor(keys: seq<Known>, issuer: string, audience: string): Rules { Rules(keys, Some(audience), Some(issuer)) }

  datatype Refusal =
    // This is no token, or its parts say nothing that can be read.
    | Malformed
    // It names a key that is not among those of the rules. The service that signs may have a new one: fetch its keys again, but at most once in some minutes, since
    // strangers can send any name. `id` is the beginning of it, for the log.
    | UnknownKey(id: string)
    | WrongSignature
    // It asks for something that whoever reads it must know, and that is not known here.
    | Unsupported
    | Expired(at: int)
    | NeverExpires
    | TooEarly(from: int)
    | WrongIssuer
    | WrongAudience

  function Describe(refusal: Refusal): string {
    match refusal
    case Malformed => "this is no token"
    case UnknownKey(_) => "the token was signed with a key that is not known"
    case WrongSignature => "the signature of the token is wrong"
    case Unsupported => "the token wants something that is not known here"
    case Expired(_) => "the token has expired"
    case NeverExpires => "the token has no end"
    case TooEarly(_) => "the token is not good yet"
    case WrongIssuer => "the token is of somebody else"
    case WrongAudience => "the token is for somebody else"
  }

  // ---------------------------------------------------------------- checking

  // No token of a real service is longer.
  const MaxSize := 65_536

  // What a token says, when all of the rules hold at `now`.
  function Check(token: string, now: int, rules: Rules): (r: Result<Claims, Refusal>)
    ensures r.Success? ==> IsSignedBy(token, rules.keys) && AreHisClaims(token, r.value) && AreGood(r.value, now, rules)
  {
    match PartsOf(token)
    case None => Failure(Malformed)
    case Some(parts) =>
      match HeaderOf(parts.header)
      case None => Failure(Malformed)
      case Some(header) =>
        if header.isCritical then Failure(Unsupported)
        else if !(exists known <- rules.keys :: IsMeant(known, header)) then Failure(UnknownKey(Text.Printable(if |header.key.GetOr("")| > 100 then header.key.GetOr("")[..100] else header.key.GetOr(""))))
        else if !(exists known <- rules.keys :: IsMeant(known, header) && known.key.Algorithm() == header.algorithm && known.key.Signs(parts.signed_, parts.signature)) then Failure(WrongSignature)
        else
          match ClaimsOf(parts.payload)
          case None => Failure(Malformed)
          case Some(claims) =>
            match WhyNot(claims, now, rules)
            case Some(refusal) => Failure(refusal)
            case None => Success(claims)
  }

  // Whether one of the keys made this signature, in the way of that key.
  ghost predicate IsSignedBy(token: string, keys: seq<Known>) {
    && PartsOf(token).Some?
    && var parts := PartsOf(token).value;
    exists known <- keys :: known.key.Signs(parts.signed_, parts.signature)
  }

  ghost predicate AreHisClaims(token: string, claims: Claims) { PartsOf(token).Some? && ClaimsOf(PartsOf(token).value.payload) == Some(claims) }

  // What the rules ask of the claims.
  predicate AreGood(claims: Claims, now: int, rules: Rules) {
    && (rules.mustExpire ==> claims.expires.Some?)
    && (claims.expires.Some? ==> now < claims.expires.value + rules.leeway)
    && (claims.notBefore.Some? ==> claims.notBefore.value - rules.leeway <= now)
    && (rules.issuer.Some? ==> claims.issuer == rules.issuer)
    && (match rules.audience case Some(me) => me in claims.audience case None => claims.audience == [])
  }

  function WhyNot(claims: Claims, now: int, rules: Rules): (r: Option<Refusal>)
    ensures r.None? <==> AreGood(claims, now, rules)
  {
    if claims.expires.None? && rules.mustExpire then Some(NeverExpires)
    else if claims.expires.Some? && now >= claims.expires.value + rules.leeway then Some(Expired(claims.expires.value))
    else if claims.notBefore.Some? && now < claims.notBefore.value - rules.leeway then Some(TooEarly(claims.notBefore.value))
    else if rules.issuer.Some? && claims.issuer != rules.issuer then Some(WrongIssuer)
    else if (match rules.audience case Some(me) => me !in claims.audience case None => claims.audience != []) then Some(WrongAudience)
    else None
  }

  datatype Parts = Parts(header: seq<uint8>, payload: seq<uint8>, signature: seq<uint8>, signed_: seq<uint8>)

  function PartsOf(token: string): Option<Parts> {
    if |token| > MaxSize then None
    else
      var parts := Text.Split(token, '.');
      if |parts| != 3 then None
      else
        match (Base64.FromUrl(parts[0]), Base64.FromUrl(parts[1]), Base64.FromUrl(parts[2]))
        case (Success(header), Success(payload), Success(signature)) => Some(Parts(header, payload, signature, Utf8.Encode(parts[0] + "." + parts[1])))
        case _ => None
  }

  datatype Header = Header(algorithm: string, key: Option<string>, isCritical: bool)

  function FieldsOf(bytes: seq<uint8>): Option<seq<(string, Json)>> {
    var text :- Utf8.Decode(bytes).ToOption();
    var json :- Parse(text).ToOption();
    if json.Object? then Some(json.fields) else None
  }

  // The value with this name. A name that is there twice has no value: two programs could take two different ones.
  function Named(fields: seq<(string, Json)>, name: string): Option<Option<Json>> { NamedFrom(fields, name, 0, None) }

  function {:tailrecursion} NamedFrom(fields: seq<(string, Json)>, name: string, i: nat, found: Option<Json>): Option<Option<Json>>
    requires i <= |fields|
    decreases |fields| - i
  {
    if i == |fields| then Some(found)
    else if fields[i].0 != name then NamedFrom(fields, name, i + 1, found)
    else if found.Some? then None
    else NamedFrom(fields, name, i + 1, Some(fields[i].1))
  }

  // None when it is there and no text.
  function TextNamed(fields: seq<(string, Json)>, name: string): Option<Option<string>> {
    var found :- Named(fields, name);
    match found case None => Some(None) case Some(String(text)) => Some(Some(text)) case _ => None
  }

  // Seconds, perhaps with a fraction, in milliseconds. What is less than one counts against the token.
  function TimeNamed(fields: seq<(string, Json)>, name: string, isUp: bool): Option<Option<int>> {
    var found :- Named(fields, name);
    match found
    case None => Some(None)
    case Some(Number(mantissa, exponent)) =>
      if exponent < -100 then None
      else if exponent < -3 then Some(Some(if isUp then -(-mantissa / Numbers.Power(10, -exponent - 3)) else mantissa / Numbers.Power(10, -exponent - 3)))
      else (match AsDecimal(3)(found.value) case Success(time) => Some(Some(time)) case Failure(_) => None)
    case Some(_) => None
  }

  function HeaderOf(bytes: seq<uint8>): Option<Header> {
    var fields :- FieldsOf(bytes);
    var algorithm :- TextNamed(fields, "alg");
    var key :- TextNamed(fields, "kid");
    var critical :- Named(fields, "crit");
    Some(Header(algorithm.GetOr(""), key, critical.Some?))
  }

  predicate IsMeant(known: Known, header: Header) { known.id == "" || header.key.None? || header.key.value == known.id }

  const Own := ["sub", "exp", "iss", "aud", "nbf", "iat", "jti"]

  function ClaimsOf(bytes: seq<uint8>): Option<Claims> {
    var fields :- FieldsOf(bytes);
    var subject :- TextNamed(fields, "sub");
    var expires :- TimeNamed(fields, "exp", false);
    var issuer :- TextNamed(fields, "iss");
    var audience :- AudienceOf(fields);
    var notBefore :- TimeNamed(fields, "nbf", true);
    var issued :- TimeNamed(fields, "iat", false);
    var id :- TextNamed(fields, "jti");
    Some(Claims(subject, expires, issuer, audience, notBefore, issued, id, Others(fields)))
  }

  // One text, or a list of them.
  function AudienceOf(fields: seq<(string, Json)>): Option<seq<string>> {
    var found :- Named(fields, "aud");
    match found
    case None => Some([])
    case Some(String(text)) => Some([text])
    case Some(Array(items)) => if forall item <- items :: item.String? then Some(seq(|items|, i requires 0 <= i < |items| => assert items[i] in items; items[i].text)) else None
    case _ => None
  }

  function Others(fields: seq<(string, Json)>): seq<(string, Json)> { OthersFrom(fields, 0, []) }

  function {:tailrecursion} OthersFrom(fields: seq<(string, Json)>, i: nat, done: seq<(string, Json)>): seq<(string, Json)>
    requires i <= |fields|
    decreases |fields| - i
  { if i == |fields| then done else OthersFrom(fields, i + 1, if fields[i].0 in Own then done else done + [fields[i]]) }

  // ---------------------------------------------------------------- signing

  // With a secret that both sides have. `id`: of the key, when there are several.
  function SignWith(claims: Claims, secret: Secret, id: string := ""): string {
    var text := ToSign(claims, "HS256", id);
    text + "." + Base64.ForUrl(Hash.HmacSha256(secret, Utf8.Encode(text)))
  }

  // With a private key: everybody who has the public half can check it, and nobody else can make one.
  method Sign(claims: Claims, key: Signatures.PrivateKey, id: string := "") returns (token: string) {
    var text := ToSign(claims, if key.publicKey.kind.Es256? then "ES256" else "RS256", id);
    var signature := Signatures.Sign(key, Utf8.Encode(text));
    token := text + "." + Base64.ForUrl(signature);
  }

  function ToSign(claims: Claims, algorithm: string, id: string): string {
    var header := Object([("alg", String(algorithm)), ("typ", String("JWT"))] + (if id == "" then [] else [("kid", String(id))]));
    Base64.ForUrl(Utf8.Encode(Write(header))) + "." + Base64.ForUrl(Utf8.Encode(Write(JsonOf(claims))))
  }

  function JsonOf(claims: Claims): Json {
    Object(IfText("iss", claims.issuer) + IfText("sub", claims.subject)
      + (match |claims.audience| case 0 => [] case 1 => [("aud", String(claims.audience[0]))] case _ => [("aud", Array(seq(|claims.audience|, i requires 0 <= i < |claims.audience| => String(claims.audience[i]))))])
      + IfTime("exp", claims.expires) + IfTime("nbf", claims.notBefore) + IfTime("iat", claims.issued) + IfText("jti", claims.id) + Others(claims.others))
  }

  function IfText(name: string, value: Option<string>): seq<(string, Json)> { match value case None => [] case Some(text) => [(name, String(text))] }

  function IfTime(name: string, value: Option<int>): seq<(string, Json)> { match value case None => [] case Some(time) => [(name, OfInt(time / 1000))] }

  // ---------------------------------------------------------------- the keys of others

  // The keys of a service that signs, as it publishes them ("jwks_uri" of OpenID Connect). Those for something else, or of another kind, are left out.
  function KeysOf(text: string): Result<seq<Known>, string> {
    match Parse(text)
    case Success(Object(fields)) =>
      (match Named(fields, "keys")
       case Some(Some(Array(items))) => Success(KeysIn(items, 0, []))
       case _ => Failure("this is no JSON Web Key Set: it has no list `keys`"))
    case _ => Failure("this is no JSON Web Key Set")
  }

  function {:tailrecursion} KeysIn(items: seq<Json>, i: nat, done: seq<Known>): seq<Known>
    requires i <= |items|
    decreases |items| - i
  { if i == |items| then done else KeysIn(items, i + 1, match KeyOf(items[i]) case Some(known) => done + [known] case None => done) }

  function KeyOf(json: Json): Option<Known> {
    if !json.Object? then None
    else
      var kind :- TextNamed(json.fields, "kty");
      var use :- TextNamed(json.fields, "use");
      var id :- TextNamed(json.fields, "kid");
      var algorithm :- TextNamed(json.fields, "alg");
      var curve :- TextNamed(json.fields, "crv");
      if use.GetOr("sig") != "sig" then None
      else
        var der :- if kind == Some("RSA") && algorithm.GetOr("RS256") == "RS256" then
                     var n :- BytesNamed(json.fields, "n");
                     var e :- BytesNamed(json.fields, "e");
                     Some(Crypto.RsaPublic(n, e))
                   else if kind == Some("EC") && curve == Some("P-256") && algorithm.GetOr("ES256") == "ES256" then
                     var x :- BytesNamed(json.fields, "x");
                     var y :- BytesNamed(json.fields, "y");
                     Some(Crypto.EcPublic(x, y))
                   else None;
        var key :- Signatures.OfDer(der).ToOption();
        Some(Known(Theirs(key), id.GetOr("")))
  }

  function BytesNamed(fields: seq<(string, Json)>, name: string): Option<seq<uint8>> {
    var text :- TextNamed(fields, name);
    var value :- text;
    Base64.FromUrl(value).ToOption()
  }
}
