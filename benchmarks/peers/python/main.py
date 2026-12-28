"""The four jobs of ../README.md, in Python, with FastAPI and the sqlite3 module of Python. One process for each core."""
import csv, json, os, sys


def words(path):
    data = open(path, "rb").read()
    text = data.decode()
    print(text.count("\n"), len(text.split()), len(data), path)


def keep(key, argument):
    try:
        expected = json.loads(argument)
    except ValueError:
        expected = argument
    for line in sys.stdin:
        try:
            value = json.loads(line)
        except ValueError:
            continue
        if isinstance(value, dict) and value.get(key) == expected:
            sys.stdout.write(line)


def csv2json():
    for row in csv.DictReader(sys.stdin):
        sys.stdout.write(json.dumps(row, ensure_ascii=False) + "\n")


def make_app():
    import datetime, sqlite3, threading
    from typing import Annotated
    from fastapi import FastAPI, HTTPException, Path, Query, Response
    from pydantic import BaseModel, Field

    class NewNote(BaseModel):
        text: str = Field(min_length=1, max_length=1000)

    class Note(BaseModel):
        id: int
        text: str
        created: datetime.datetime

    app = FastAPI()
    local = threading.local()

    def db():
        if not hasattr(local, "db"):
            local.db = sqlite3.connect(os.environ["DATABASE"], timeout=5, isolation_level=None)
            local.db.execute("PRAGMA journal_mode = WAL")
            local.db.execute("PRAGMA synchronous = NORMAL")
        return local.db

    def note_of(row):
        return Note(id=row[0], text=row[1], created=datetime.datetime.fromtimestamp(row[2] / 1000, datetime.timezone.utc))

    @app.get("/notes/{id}")
    def one(id: Annotated[int, Path(ge=0)]) -> Note:
        row = db().execute("SELECT id, text, created FROM notes WHERE id = ?", (id,)).fetchone()
        if row is None:
            raise HTTPException(404, "There is no such note.")
        return note_of(row)

    @app.get("/notes")
    def many(limit: Annotated[int, Query(ge=1, le=100)] = 20) -> list[Note]:
        return [note_of(row) for row in db().execute("SELECT id, text, created FROM notes ORDER BY id DESC LIMIT ?", (limit,))]

    @app.post("/notes", status_code=201)
    def add(note: NewNote, response: Response) -> Note:
        now = int(datetime.datetime.now().timestamp() * 1000)
        id = db().execute("INSERT INTO notes (text, created) VALUES (?, ?)", (note.text, now)).lastrowid
        response.headers["Location"] = f"/notes/{id}"
        return note_of((id, note.text, now))

    return app


if __name__ == "__main__":
    job, *a = sys.argv[1:]
    if job == "words": words(a[0])
    elif job == "filter": keep(*a)
    elif job == "csv2json": csv2json()
    elif job == "serve":
        import sqlite3, uvicorn
        os.environ["DATABASE"] = a[1]
        with sqlite3.connect(a[1]) as first:     # before there are several processes
            first.execute("PRAGMA journal_mode = WAL")
            first.execute("CREATE TABLE IF NOT EXISTS notes (id INTEGER PRIMARY KEY, text TEXT NOT NULL, created INTEGER NOT NULL)")
        uvicorn.run("main:make_app", factory=True, host="127.0.0.1", port=int(a[0]), workers=os.cpu_count(), access_log=False,
                    log_level="warning", app_dir=os.path.dirname(os.path.abspath(__file__)))
