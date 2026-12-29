# Plus.OpenApi

Describes a [`Plus.Rest`](Rest.md) API. Pure. `RestServer` already serves both; use this to write them to a file.

| Function | Result |
|---|---|
| `Document(api)` | the OpenAPI 3.1 document as a `Plus.Json` value: paths, an `operationId` for each that no other has (`get_notes_id`, then `get_notes_id_2`), parameters with their limits, bodies (JSON, forms with files, or bytes), answers (400, 415 and 422 included), named schemas under `components`, and the bearer token or the cookie of a session |
| `Page(api, documentPath)` | an HTML page to read, without scripts and without anything from another server |

Everything in it comes from the table of endpoints, so it cannot be out of date. All texts are escaped in the page.
