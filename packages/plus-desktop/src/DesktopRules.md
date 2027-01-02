# Plus.DesktopRules

What `Plus.Desktop` decides, without a window: pure, so it can be proved and tested. Programs only need `Graphics` from it.

| | |
|---|---|
| `Decide(origins, url, byUser)` | where a link goes: `Stay` in the window, to the `Browser`, or `Refuse` |
| `Guarded` | the handler around yours: refuses requests that say they are from another site, sees to it that those of the program say where they are from, takes the origin out of the address, follows redirects |
| `TellScript`, `AskScript`, `ReadAnswer` | events and questions as scripts, with JSON for every value |
| `CallScript(key)` | `dafny.name(input)` in the page: a promise for each call, answered by its number |
| `Entry`, `Command`, `ReadKey` | menus: items, commands of the system, keys such as `Ctrl+Shift+E` |
| `Graphics(webgl, webgpu)`, `IsSoftware()` | what draws |
| `Fitted(width, height, screen, area)` | the size of a window on a screen that is larger or smaller than the one it was made for |

Proved:

| | |
|---|---|
| `Decide` | a window stays exactly on the pages of `origins` and what those made (`blob:`, `about:blank`); only a click of the user opens the browser, and only for `http:`, `https:` and `mailto:` |
| `StrangersStayOut` | with one origin, no address of another one is shown, not even one that begins with it, such as `https://app.localhost.evil.example` |
| `StrangersGetNothing` | a request with the `Origin` of another site is not answered |
| `Fitted` | the size itself on a screen like that one, and a window that fits there fits everywhere |
| `AsLocal` | the handler gets the method, path, query and body that the page sent |

That the web views ask before they go anywhere, and that they keep other sites away from the handler where a request does not say who sent it, is trusted, and tested with real windows: [desktop-live](../../../tools/desktop-live).
