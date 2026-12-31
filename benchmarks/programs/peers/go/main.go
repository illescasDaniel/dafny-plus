// The jobs of ../../src/Main.dfy with the standard library of Go.
package main

import (
	"archive/zip"
	"fmt"
	"io"
	"io/fs"
	"log/slog"
	"os"
	"path/filepath"
	"time"
)

func check(err error) {
	if err != nil {
		panic(err)
	}
}

func pack(file, folder string) {
	out, err := os.Create(file)
	check(err)
	archive := zip.NewWriter(out)
	check(filepath.WalkDir(folder, func(path string, entry fs.DirEntry, err error) error {
		if err != nil || entry.IsDir() {
			return err
		}
		name, _ := filepath.Rel(folder, path)
		to, err := archive.Create(name)
		check(err)
		from, err := os.Open(path)
		check(err)
		defer from.Close()
		_, err = io.Copy(to, from)
		return err
	}))
	check(archive.Close())
	check(out.Close())
}

func unpack(file, folder string) {
	archive, err := zip.OpenReader(file)
	check(err)
	for _, entry := range archive.File {
		path := filepath.Join(folder, entry.Name)
		if entry.FileInfo().IsDir() {
			check(os.MkdirAll(path, 0o755))
			continue
		}
		check(os.MkdirAll(filepath.Dir(path), 0o755))
		from, err := entry.Open()
		check(err)
		to, err := os.Create(path)
		check(err)
		_, err = io.Copy(to, from)
		check(err)
		check(to.Close())
	}
}

func main() {
	start := time.Now()
	switch os.Args[1] {
	case "log", "json":
		var handler slog.Handler = slog.NewTextHandler(os.Stderr, nil)
		if os.Args[1] == "json" {
			handler = slog.NewJSONHandler(os.Stderr, nil)
		}
		log := slog.New(handler).With("service", "notes")
		for i := 0; i < 300000; i++ {
			log.Info("note saved", "id", i, "title", "a title of it", "done", true)
		}
	case "pack":
		pack(os.Args[2], os.Args[3])
	case "unpack":
		unpack(os.Args[2], os.Args[3])
	}
	fmt.Println(time.Since(start).Milliseconds())
}
