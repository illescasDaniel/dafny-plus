"""The jobs of ../src/Main.dfy with what Python brings."""
import json, logging, os, sys, time, zipfile

job, *more = sys.argv[1:]
start = time.perf_counter()
if job in ("log", "json"):
    class Json(logging.Formatter):
        def format(self, r): return json.dumps({"time": self.formatTime(r), "level": r.levelname, "message": r.getMessage(), "service": r.service, "id": r.id, "title": r.title, "done": r.done})
    handler = logging.StreamHandler()
    handler.setFormatter(Json() if job == "json" else logging.Formatter("%(asctime)s %(levelname)s %(message)s service=%(service)s id=%(id)s title=%(title)s done=%(done)s"))
    log = logging.getLogger("notes"); log.addHandler(handler); log.setLevel(logging.INFO)
    for i in range(300_000): log.info("note saved", extra={"service": "notes", "id": i, "title": "a title of it", "done": True})
elif job == "pack":
    with zipfile.ZipFile(more[0], "w", zipfile.ZIP_DEFLATED) as archive:
        for folder, _, names in os.walk(more[1]):
            for name in names: archive.write(os.path.join(folder, name), os.path.relpath(os.path.join(folder, name), more[1]))
else:
    with zipfile.ZipFile(more[0]) as archive: archive.extractall(more[1])
print(round((time.perf_counter() - start) * 1000))
