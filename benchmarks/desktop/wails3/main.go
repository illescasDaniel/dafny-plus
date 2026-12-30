// The desktop benchmark with Wails v3: see ../page/bench.js for what each answer has to be.
package main

import (
	"embed"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/wailsapp/wails/v3/pkg/application"
)

//go:embed all:frontend/dist
var assets embed.FS

type Item struct {
	ID    int     `json:"id"`
	Name  string  `json:"name"`
	Price float64 `json:"price"`
}

type Order struct {
	Items []Item `json:"items"`
}

type Total struct {
	Count int     `json:"count"`
	Sum   float64 `json:"sum"`
}

const most = 10_001_000

// Made when the page asks for the first time.
var data = sync.OnceValue(func() []byte {
	bytes := make([]byte, most)
	for i := range bytes {
		bytes[i] = byte((i*7 + i/256) % 251)
	}
	return bytes
})

var start = time.Now()

// Bench has what the page can call directly.
type Bench struct{}

func (b *Bench) Plan() string { return os.Getenv("BENCH_PLAN") }

func (b *Bench) Now(i string) string {
	return i + " " + strconv.FormatInt(time.Since(start).Nanoseconds(), 10)
}

func (b *Bench) Data(size int) ([]byte, error) {
	if size < 0 || size > most {
		return nil, errors.New("there is less")
	}
	return data()[:size], nil
}

func (b *Bench) Upload(body []byte) string {
	if len(body) == 0 {
		return "0 "
	}
	return strconv.Itoa(len(body)) + " " + strconv.Itoa(int(body[len(body)-1]))
}

func (b *Bench) Total(order Order) Total {
	sum := 0.0
	for _, item := range order.Items {
		sum += item.Price
	}
	return Total{Count: len(order.Items), Sum: sum}
}

func (b *Bench) Ready(at string) { fmt.Println("ready " + at) }

func (b *Bench) Done(results string) {
	fmt.Println("done " + results)
	application.Get().Quit()
}

// The same for fetch().
type Site struct{ b *Bench }

func (site Site) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	switch r.URL.Path {
	case "/api/now":
		io.WriteString(w, site.b.Now(r.URL.Query().Get("i")))
	case "/api/data":
		size, _ := strconv.Atoi(r.URL.Query().Get("size"))
		bytes, err := site.b.Data(size)
		if err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		w.Header().Set("Content-Type", "application/octet-stream")
		w.Header().Set("Cache-Control", "no-store")
		w.Write(bytes)
	case "/api/upload":
		body, err := io.ReadAll(r.Body)
		if err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		io.WriteString(w, site.b.Upload(body))
	case "/api/total":
		var order Order
		if err := json.NewDecoder(r.Body).Decode(&order); err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		json.NewEncoder(w).Encode(site.b.Total(order))
	default:
		http.NotFound(w, r)
	}
}

func main() {
	bench := &Bench{}
	files, site := application.AssetFileServerFS(assets), Site{bench}
	app := application.New(application.Options{
		Name:     "bench-wails3",
		Services: []application.Service{application.NewService(bench)},
		Assets: application.AssetOptions{Handler: http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if strings.HasPrefix(r.URL.Path, "/api/") {
				site.ServeHTTP(w, r)
			} else {
				files.ServeHTTP(w, r)
			}
		})},
	})
	app.Window.NewWithOptions(application.WebviewWindowOptions{Title: "Desktop benchmark", Width: 800, Height: 600, URL: "/"})
	if err := app.Run(); err != nil {
		log.Fatal(err)
	}
}
