// The desktop benchmark with Wails v2: see ../page/bench.js for what each answer has to be.
package main

import (
	"context"
	"embed"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"strconv"
	"sync"
	"time"

	"github.com/wailsapp/wails/v2"
	"github.com/wailsapp/wails/v2/pkg/options"
	"github.com/wailsapp/wails/v2/pkg/options/assetserver"
	"github.com/wailsapp/wails/v2/pkg/runtime"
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

// App has what the page can call directly.
type App struct {
	ctx context.Context
}

func (b *App) Plan() string { return os.Getenv("BENCH_PLAN") }

func (b *App) Now(i string) string {
	return i + " " + strconv.FormatInt(time.Since(start).Nanoseconds(), 10)
}

func (b *App) Data(size int) ([]byte, error) {
	if size < 0 || size > most {
		return nil, errors.New("there is less")
	}
	return data()[:size], nil
}

func (b *App) Upload(body []byte) string {
	if len(body) == 0 {
		return "0 "
	}
	return strconv.Itoa(len(body)) + " " + strconv.Itoa(int(body[len(body)-1]))
}

func (b *App) Total(order Order) Total {
	sum := 0.0
	for _, item := range order.Items {
		sum += item.Price
	}
	return Total{Count: len(order.Items), Sum: sum}
}

func (b *App) Ready(at string) { fmt.Println("ready " + at) }

func (b *App) Done(results string) {
	fmt.Println("done " + results)
	runtime.Quit(b.ctx)
}

// The same for fetch().
type Site struct{ b *App }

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
	app := &App{}
	err := wails.Run(&options.App{
		Title:       "Desktop benchmark",
		Width:       800,
		Height:      600,
		AssetServer: &assetserver.Options{Assets: assets, Handler: Site{app}},
		OnStartup:   func(ctx context.Context) { app.ctx = ctx },
		Bind:        []interface{}{app},
	})
	if err != nil {
		println("Error:", err.Error())
		os.Exit(1)
	}
}
