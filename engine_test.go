//go:build linux

package main

import (
	"context"
	tcell "github.com/gdamore/tcell/v2"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
)

func TestPlan(t *testing.T) {
	base := t.TempDir()
	c := Config{Dir: filepath.Join(base, "new space"), Port: 9080}
	if err := c.validate(); err != nil {
		t.Fatal(err)
	}
	args := strings.Join(c.args(), " ")
	if strings.Count(args, "-p ") != 1 || !strings.Contains(args, "127.0.0.1:9080:8080") || !strings.HasSuffix(args, tag) {
		t.Fatal(args)
	}
	c.Fast = true
	if !strings.HasSuffix(strings.Join(c.args(), " "), quick) {
		t.Fatal("wrong quick image")
	}
	for _, v := range []string{"/", base, "a", base + "/bad:ro"} {
		c.Dir = v
		if c.validate() == nil {
			t.Fatal(v)
		}
	}
}
func TestHTTP(t *testing.T) {
	for _, status := range []int{200, 302, 500} {
		s := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { w.WriteHeader(status) }))
		if healthy(context.Background(), s.URL) != (status == 200) {
			t.Fatal(status)
		}
		s.Close()
	}
}
func TestScreens(t *testing.T) {
	s := tcell.NewSimulationScreen("UTF-8")
	if err := s.Init(); err != nil {
		t.Fatal(err)
	}
	defer s.Fini()
	u := ui{Screen: s, Config: defaults(), cpu: []float64{42}}
	for _, sz := range [][2]int{{160, 29}, {80, 24}, {42, 18}, {30, 8}} {
		s.SetSize(sz[0], sz[1])
		for _, page := range []string{"", "commands", "confirm", "help", "Port", "Storage"} {
			u.page = page
			u.draw()
		}
	}
	u.page = ""
	for _, r := range "/ins" {
		u.key(context.Background(), tcell.NewEventKey(tcell.KeyRune, r, 0))
	}
	if a := u.choices(); len(a) != 1 || a[0] != "Install" {
		t.Fatal(a)
	}
	u.key(context.Background(), tcell.NewEventKey(tcell.KeyEscape, 0, 0))
	if u.busy || u.page != "" {
		t.Fatal("escape must cancel")
	}
}
