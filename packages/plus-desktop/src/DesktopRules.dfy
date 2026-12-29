// Plus.DesktopRules: what Plus.Desktop decides, apart from the window: which pages may be shown in it, which requests reach the program, and
// the scripts that it sends to the page. Pure.
module Plus.DesktopRules {
  import opened Std.Wrappers
  import opened Http.Message
  import Json
  import Handling = Http.Handling
  import Text
  import Utf8

  // ---------------------------------------------------------------- which pages

  // What happens when something in the window wants to show another address.
  datatype Decision =
    | Stay        // it is shown in the window
    | Browser     // it is opened in the browser of the user
    | Refuse      // nothing happens

  // "https://example.com:8443/a?b" is from "https://example.com:8443". "": an address without a host.
  function OriginOf(url: string): string {
    match Text.Find(url, "://")
    case None => ""
    case Some(i) =>
      if i + 3 > |url| then "" else url[..i + 3] + Text.SplitBy(url[i + 3..], c => c in "/?#\\")[0]
  }

  // Begins with the origin, and the origin ends there: "http://a.com.evil.org" and "http://a.com@evil.org" are not from "http://a.com".
  predicate IsFrom(url: string, origin: string) {
    origin != "" && origin <= url && (|url| == |origin| || url[|origin|] in "/?#")
  }

  predicate IsFromOneOf(url: string, origins: seq<string>) { exists origin <- origins :: IsFrom(url, origin) }

  // One of the options `origins`, as browsers write it, from the address that the system made of it. None: it says more than an origin, or
  // it is no address of a site.
  function TrustedOrigin(address: string): Option<string> {
    var origin := OriginOf(address);
    if origin != "" && address == origin + "/" then Some(origin) else None
  }

  // Pages without an address of their own, which only a page that is here already can make.
  predicate IsMadeHere(url: string, origins: seq<string>) {
    url == "about:blank" || url == "about:srcdoc" || ("blob:" <= url && IsFromOneOf(url[5..], origins))
  }

  // What the browser of the user, or the mail program, is for. Nothing else is given to the system: file: or an address that starts
  // some program would do more than show a page.
  predicate IsForBrowser(url: string) {
    ("https://" <= url || "http://" <= url || "mailto:" <= url) && forall c <- url :: ' ' < c < '\U{7f}' || c > '\U{9f}'
  }

  // `origins` are those of the program itself, and others that it trusts. `byUser`: somebody clicked on it.
  function Decide(origins: seq<string>, url: string, byUser: bool): (r: Decision)
    // Only trusted pages are in the window, whatever a page or a link says...
    ensures r.Stay? <==> IsFromOneOf(url, origins) || IsMadeHere(url, origins)
    // ...and a page alone cannot start the browser, nor anybody another program than that.
    ensures r.Browser? ==> byUser && IsForBrowser(url)
  {
    if IsFromOneOf(url, origins) || IsMadeHere(url, origins) then Stay
    else if byUser && IsForBrowser(url) then Browser
    else Refuse
  }

  // Another site has another origin, so none of its pages is shown, not even those of "https://a.com.evil.org" for "https://a.com".
  lemma StrangersStayOut(origin: string, url: string, byUser: bool)
    requires !(origin <= url) || (|url| > |origin| && url[|origin|] !in "/?#")
    requires !("about:" <= url) && !("blob:" <= url)
    ensures !Decide([origin], url, byUser).Stay?
  {
    if IsFromOneOf(url, [origin]) {
      var one :| one in [origin] && IsFrom(url, one);
    }
  }

  // ---------------------------------------------------------------- which requests

  // A page of another site, shown because of `origins`, can send requests here too. These headers say so, and no page can change them. Not
  // every web view sends them all with every request, so each of them also keeps such pages away in its own way: see Desktop.md.
  predicate IsOwn(request: Request, origin: string) {
    && (match request.Header("Origin") case None => true case Some(from) => from == origin)
    && (match request.Header("Referer") case None => true case Some(page) => IsFrom(page, origin) || page == "about:srcdoc")
    && (match request.Header("Sec-Fetch-Site") case None => true case Some(site) => site in ["same-origin", "none"])
  }

  // Whoever says to be somebody else is not answered.
  lemma StrangersGetNothing(request: Request, origin: string, from: string)
    requires request.Header("Origin") == Some(from) && from != origin
    ensures !IsOwn(request, origin)
  {}

  // The request as the page of a server on this machine would send it: programs know the addresses of servers, and not that of a window.
  function AsLocal(request: Request): (r: Request)
    ensures r.verb == request.verb && r.path == request.path && r.query == request.query && r.body == request.body
  {
    var rest := RemoveHeader(RemoveHeader(RemoveHeader(request.headers, "Origin"), "Sec-Fetch-Site"), "Host");
    request.(headers := [("Host", "localhost"), ("Sec-Fetch-Site", "same-origin")] + rest)
  }

  // Web views do not follow redirects of such pages, so it is done here. Where a Location leads:
  datatype Target = Own(path: string, query: string) | Elsewhere

  function PathAndQuery(target: string): Target {
    var local := Text.SplitBy(target, c => c == '#')[0];
    match Text.IndexOf(local, '?')
    case None => Own(if local == "" then "/" else local, "")
    case Some(i) => if i >= |local| then Elsewhere else Own(if i == 0 then "/" else local[..i], local[i + 1..])
  }

  function TargetOf(origin: string, path: string, location: string): Target {
    if IsFrom(location, origin) then PathAndQuery(location[|origin|..])
    else if IsFrom(location, "http://localhost") then PathAndQuery(location[|"http://localhost"|..])
    else if "//" <= location || Text.Contains(Text.SplitBy(location, c => c in "/?#")[0], ":") then Elsewhere
    else if "/" <= location then PathAndQuery(location)
    else if "?" <= location then PathAndQuery(path + location)
    else
      var parts := Text.Split(path, '/');
      PathAndQuery(Text.Join(parts[..|parts| - 1] + [location], "/"))
  }

  predicate IsRedirect(status: nat) { status in {301, 302, 303, 307, 308} }

  // For a page, and not for a fetch of its scripts.
  predicate IsForPage(request: Request) { "text/html" <= request.Header("Accept").GetOr("") }

  // The request that a browser sends after such an answer: 303, and by habit 301 and 302 after a POST, ask for the page to see.
  function Follow(request: Request, status: nat, path: string, query: string): Request {
    var moved := request.(path := path, query := query);
    if status in {307, 308} || request.verb in {GET, HEAD} then moved
    else moved.(verb := GET, body := [], headers := RemoveHeader(RemoveHeader(request.headers, "Content-Type"), "Content-Length"))
  }

  function EscapeUrl(url: string): string {
    Text.Join(seq(|url|, i requires 0 <= i < |url| =>
      match url[i] case '"' => "%22" case '\'' => "%27" case '<' => "%3C" case '>' => "%3E" case '&' => "&amp;" case ' ' => "%20" case c => [c]), "")
  }

  // The window goes there itself, so that it knows where it is.
  function JumpPage(url: string): Response {
    BytesResponse(200, "text/html; charset=utf-8",
                  Utf8.Encode("<!doctype html><meta http-equiv=\"refresh\" content=\"0;url='" + EscapeUrl(url) + "'\">"))
  }

  // In front of the handler of the program: nothing that comes from a page of another site gets to it.
  class Guarded extends Handling.Handler {
    const origin: string
    const next: Handling.Handler
    constructor (origin: string, next: Handling.Handler) { this.origin, this.next := origin, next; }

    method Handle(request: Request) returns (response: Response)
      decreases *
    {
      if !IsOwn(request, origin) { return TextResponse(403, "This page may not ask here\n"); }
      var asked := request;
      response := next.Handle(AsLocal(asked));
      for left := 20 downto 0 {
        if !IsRedirect(response.status) { return; }
        var location := response.Header("Location");
        if location.None? { return; }
        var target := TargetOf(origin, asked.path, location.value);
        if IsForPage(asked) && (response.status !in {307, 308} || asked.verb == GET) {
          return JumpPage(if target.Own? then origin + target.path + (if target.query == "" then "" else "?" + target.query) else location.value);
        }
        if target.Elsewhere? { return; }
        asked := Follow(asked, response.status, target.path, target.query);
        response := next.Handle(AsLocal(asked));
      }
    }
  }

  // ---------------------------------------------------------------- scripts

  // Runs in each page before its own scripts: the way back to the program, which is not the same for all web views, and whether the page is
  // one that events and questions are for. That is so for the pages of `origin`, and for all when it is "". No page can change these two.
  function StartScript(origin: string): string {
    "Object.defineProperty(window,'__plusSay',{value:(p=>text=>p.postMessage(text))(window.chrome?.webview??window.webkit.messageHandlers.plus)});"
    + "Object.defineProperty(window,'__plusHere',{value:" + (if origin == "" then "true" else "location.origin===" + Json.WriteString(origin)) + "});"
  }

  // For the pages of a handler: <a download> needs help, as web views download only from servers. The file is fetched like all
  // others, and saved from memory.
  const DownloadScript :=
    "addEventListener('click',event=>{const link=event.target instanceof Element?event.target.closest('a[download]'):null;"
    + "if(!link||event.defaultPrevented)return;const url=new URL(link.href,document.baseURI);if(url.origin!==location.origin||url.protocol==='blob:')return;"
    + "event.preventDefault();fetch(url).then(async answer=>{if(!answer.ok)throw new Error(url+' answers '+answer.status);"
    + "const file=document.createElement('a');file.href=URL.createObjectURL(await answer.blob());"
    + "file.download=link.download||url.pathname.split('/').pop()||'download';file.click();setTimeout(()=>URL.revokeObjectURL(file.href),60000)"
    + "}).catch(error=>console.error(error))});"

  // A text in JSON is one in JavaScript too, so nothing in a name or a value can end it and be run. The value is parsed as JSON, as an
  // object in JavaScript is not the same: {"__proto__": 1}.
  function TellScript(name: string, value: Json.Json): string {
    "if(window.__plusHere)window.dispatchEvent(new CustomEvent(" + Json.WriteString(name) + ",{detail:JSON.parse(" + Json.WriteString(Json.Write(value)) + ")}))"
  }

  // The answer of a page that is not asked.
  function ElsewhereScript(id: string): string {
    "if(!window.__plusHere)window.__plusSay('" + id + " {\"error\":\"the window shows a page of another site\"}');else"
  }

  // Runs an expression, waits for it when it is a promise, and sends the answer: `id`, a space and JSON. The page can be one that
  // allows no eval, so the expression is part of the script. `id` has only letters and digits.
  function AskScript(id: string, expression: string): string {
    ElsewhereScript(id) + "{(window.__plusAsked??={})['" + id + "']=1;(async()=>{let answer;try{const value=await (" + expression + "\n);"
    + "answer=JSON.stringify({value:value===undefined?null:value})}catch(error){answer=JSON.stringify({error:String(error)})}"
    + "window.__plusSay('" + id + " '+answer)})()}"
  }

  // To be run after AskScript: when that one did not even start, because it is no JavaScript, somebody has to say so.
  function CheckScript(id: string): string {
    ElsewhereScript(id) + "{const asked=window.__plusAsked??={};if(asked['" + id + "'])delete asked['" + id + "'];"
    + "else window.__plusSay('" + id + " {\"error\":\"SyntaxError: this is not an expression in JavaScript\"}')}"
  }

  // The answer to AskScript, or what went wrong.
  function ReadAnswer(text: string): Result<Json.Json, string> {
    var none := "the page gave no answer in JSON";
    match Json.Parse(text)
    case Success(Object(fields)) => (
      match (Json.Get(fields, "value"), Json.Get(fields, "error"))
      case (Some(value), None) => Success(value)
      case (None, Some(String(message))) => Failure(message)
      case _ => Failure(none))
    case _ => Failure(none)
  }

  // ---------------------------------------------------------------- the GPU

  // What the page can draw with. "": it cannot. The names are those that the system tells pages, and not all of them tell the whole one.
  datatype Graphics = Graphics(webgl: string, webgpu: string) {
    // Drawn by the processor: right, but slow.
    predicate IsSoftware() {
      var name := Text.ToLowerAscii(webgl + " " + webgpu);
      webgl + webgpu == "" || exists mark <- ["llvmpipe", "softpipe", "swiftshader", "lavapipe", "software", "basic render"] :: Text.Contains(name, mark)
    }
  }

  const GraphicsScript :=
    "(async()=>{let webgl='',webgpu='';"
    + "try{const c=document.createElement('canvas'),gl=c.getContext('webgl2')??c.getContext('webgl');"
    + "if(gl){const e=gl.getExtension('WEBGL_debug_renderer_info');"
    + "const name=gl.getParameter(e?e.UNMASKED_RENDERER_WEBGL:gl.RENDERER);if(!gl.isContextLost())webgl=String(name||'WebGL');gl.getExtension('WEBGL_lose_context')?.loseContext()}}catch{}"
    + "try{const a=await navigator.gpu?.requestAdapter();if(a){const i=a.info??{};"
    + "webgpu=[i.vendor,i.architecture,i.device,i.description].filter(x=>x).join(' ')||'WebGPU'}}catch{}"
    + "return [webgl,webgpu]})()"

  function ReadGraphics(answer: Json.Json): Option<Graphics> {
    match answer
    case Array(names) =>
      if |names| == 2 && names[0].String? && names[1].String? then Some(Graphics(names[0].text, names[1].text)) else None
    case _ => None
  }
}
