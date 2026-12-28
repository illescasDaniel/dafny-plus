// The four jobs of ../README.md, in Go: only the standard library, and a driver for SQLite.
package main

import (
	"bufio"
	"database/sql"
	"encoding/csv"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	_ "github.com/mattn/go-sqlite3"
)

func words(path string) {
	bytes, err := os.ReadFile(path)
	if err != nil || !utf8.Valid(bytes) {
		log.Fatal("not a text file")
	}
	text := string(bytes)
	fmt.Println(strings.Count(text, "\n"), len(strings.Fields(text)), len(bytes), path)
}

func filter(key, argument string) {
	var expected any
	if json.Unmarshal([]byte(argument), &expected) != nil {
		expected = argument
	}
	out := bufio.NewWriter(os.Stdout)
	defer out.Flush()
	in := bufio.NewReader(os.Stdin)
	for {
		line, err := in.ReadBytes('\n')
		var value map[string]any
		if len(line) > 0 && json.Unmarshal(line, &value) == nil && value[key] == expected {
			out.Write(line)
		}
		if err != nil {
			return
		}
	}
}

func csvToJson() {
	in := csv.NewReader(bufio.NewReader(os.Stdin))
	header, err := in.Read()
	if err != nil {
		log.Fatal(err)
	}
	out := bufio.NewWriter(os.Stdout)
	defer out.Flush()
	encoder := json.NewEncoder(out)
	encoder.SetEscapeHTML(false)
	for {
		row, err := in.Read()
		if err == io.EOF {
			return
		}
		if err != nil {
			log.Fatal(err)
		}
		object := make(map[string]string, len(header))
		for i, name := range header {
			object[name] = row[i]
		}
		encoder.Encode(object)
	}
}

type Note struct {
	Id      int64     `json:"id"`
	Text    string    `json:"text"`
	Created time.Time `json:"created"`
}

func reply(w http.ResponseWriter, status int, value any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	json.NewEncoder(w).Encode(value)
}

func problem(w http.ResponseWriter, status int, detail string) {
	w.Header().Set("Content-Type", "application/problem+json")
	w.WriteHeader(status)
	json.NewEncoder(w).Encode(map[string]any{"title": http.StatusText(status), "status": status, "detail": detail})
}

func serve(port, file string) {
	db, err := sql.Open("sqlite3", "file:"+file+"?_journal_mode=WAL&_synchronous=NORMAL&_busy_timeout=5000&_txlock=immediate")
	if err != nil {
		log.Fatal(err)
	}
	db.SetMaxOpenConns(16)
	db.SetMaxIdleConns(16)
	if _, err = db.Exec("CREATE TABLE IF NOT EXISTS notes (id INTEGER PRIMARY KEY, text TEXT NOT NULL, created INTEGER NOT NULL)"); err != nil {
		log.Fatal(err)
	}
	http.HandleFunc("GET /notes/{id}", func(w http.ResponseWriter, r *http.Request) {
		id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
		if err != nil || id < 0 {
			problem(w, 422, "id is not a number")
			return
		}
		var note Note
		var created int64
		err = db.QueryRowContext(r.Context(), "SELECT id, text, created FROM notes WHERE id = ?", id).Scan(&note.Id, &note.Text, &created)
		if errors.Is(err, sql.ErrNoRows) {
			problem(w, 404, "There is no such note.")
			return
		}
		if err != nil {
			problem(w, 500, "database")
			return
		}
		note.Created = time.UnixMilli(created).UTC()
		reply(w, 200, note)
	})
	http.HandleFunc("GET /notes", func(w http.ResponseWriter, r *http.Request) {
		limit := 20
		if text := r.URL.Query().Get("limit"); text != "" {
			if limit, err = strconv.Atoi(text); err != nil || limit < 1 || limit > 100 {
				problem(w, 422, "limit is not between 1 and 100")
				return
			}
		}
		rows, err := db.QueryContext(r.Context(), "SELECT id, text, created FROM notes ORDER BY id DESC LIMIT ?", limit)
		if err != nil {
			problem(w, 500, "database")
			return
		}
		defer rows.Close()
		notes := []Note{}
		for rows.Next() {
			var note Note
			var created int64
			if rows.Scan(&note.Id, &note.Text, &created) != nil {
				problem(w, 500, "database")
				return
			}
			note.Created = time.UnixMilli(created).UTC()
			notes = append(notes, note)
		}
		reply(w, 200, notes)
	})
	http.HandleFunc("POST /notes", func(w http.ResponseWriter, r *http.Request) {
		var body struct{ Text *string }
		if json.NewDecoder(io.LimitReader(r.Body, 1<<20)).Decode(&body) != nil || body.Text == nil ||
			len(*body.Text) == 0 || utf8.RuneCountInString(*body.Text) > 1000 {
			problem(w, 422, "text has to have 1 to 1000 characters")
			return
		}
		now := time.Now().UTC().Truncate(time.Millisecond)
		done, err := db.ExecContext(r.Context(), "INSERT INTO notes (text, created) VALUES (?, ?)", *body.Text, now.UnixMilli())
		if err != nil {
			problem(w, 500, "database")
			return
		}
		id, _ := done.LastInsertId()
		w.Header().Set("Location", "/notes/"+strconv.FormatInt(id, 10))
		reply(w, 201, Note{id, *body.Text, now})
	})
	log.Fatal(http.ListenAndServe("127.0.0.1:"+port, nil))
}

func main() {
	switch a := os.Args[1:]; a[0] {
	case "words":
		words(a[1])
	case "filter":
		filter(a[1], a[2])
	case "csv2json":
		csvToJson()
	case "serve":
		serve(a[1], a[2])
	}
}
