"""The desktop benchmark with pywebview: see ../page/bench.js for what each answer has to be."""
import base64, functools, json, os, time

import bottle     # comes with pywebview, which serves its pages with it
import webview

MOST = 10_001_000
page = os.path.join(os.path.dirname(os.path.abspath(__file__)), "page")


@functools.lru_cache
def data():     # made when the page asks for the first time
    return bytes((i * 7 + (i >> 8)) % 251 for i in range(MOST))


def now(i):
    return f"{i} {time.perf_counter_ns()}"


def describe(body):
    return f"{len(body)} {body[-1]}"


def total(order):
    return {"count": len(order["items"]), "sum": sum(item["price"] for item in order["items"])}


class Api:
    """What the page can call directly, as window.pywebview.api. Values are JSON, so bytes go as base64."""

    def plan(self):
        return os.environ["BENCH_PLAN"]

    def now(self, i):
        return now(i)

    def data(self, size):
        return base64.b64encode(data()[:size]).decode("ascii")

    def upload(self, text):
        return describe(base64.b64decode(text))

    def total(self, order):
        return total(order)

    def ready(self, at):
        print("ready", at, flush=True)

    def done(self, results):
        print("done", results, flush=True)
        window.destroy()


# The same for fetch(). pywebview has no scheme of its own: it takes a WSGI application, and serves it on a port of 127.0.0.1.
site = bottle.Bottle()


@site.get("/api/now")
def get_now():
    bottle.response.content_type = "text/plain"
    return now(bottle.request.query.i)


@site.get("/api/data")
def get_data():
    bottle.response.content_type = "application/octet-stream"
    bottle.response.set_header("Cache-Control", "no-store")
    return data()[:int(bottle.request.query.size)]


@site.post("/api/upload")
def post_upload():
    bottle.response.content_type = "text/plain"
    return describe(bottle.request.body.read())


@site.post("/api/total")
def post_total():
    return total(json.load(bottle.request.body))


@site.get("/")
@site.get("/<name:path>")
def file(name="index.html"):
    return bottle.static_file(name, root=page)


if __name__ == "__main__":
    window = webview.create_window("Desktop benchmark", site, js_api=Api(), width=800, height=600)
    webview.start(gui="gtk")
    os._exit(0)     # the thread of done() waits for a page that is gone (6.2.1), and Python would wait for that thread
