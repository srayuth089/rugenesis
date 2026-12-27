//go:build linux

package main

import (
	"context"
	"fmt"
	"math"
	"os"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"time"
	"unicode"

	t "github.com/gdamore/tcell/v2"
	"github.com/rivo/uniseg"
	"github.com/shirou/gopsutil/v4/cpu"
	"github.com/shirou/gopsutil/v4/disk"
	"github.com/shirou/gopsutil/v4/mem"
)

var bg = t.NewHexColor(0x0b141c)
var ink = t.NewHexColor(0xe0edf5)
var faint = t.NewHexColor(0x91a8ba)
var border = t.NewHexColor(0x355165)
var mint = t.NewHexColor(0x54e5bc)
var sky = t.NewHexColor(0x78bfff)
var amber = t.NewHexColor(0xffcb78)
var rose = t.NewHexColor(0xff858d)

type ui struct {
	t.Screen
	Config
	state                                                State
	cpu                                                  []float64
	ram, disk                                            float64
	ramInfo, diskInfo, host, page, input, action, target string
	events                                               []string
	index                                                int
	busy, checking                                       bool
	updates                                              chan any
}
type finished struct{ err error }

func (u *ui) line(x, y, n int, color t.Color, s string) {
	style := t.StyleDefault.Foreground(color).Background(bg)
	limit := x + n
	for _, r := range s {
		if unicode.IsControl(r) {
			r = ' '
		}
		width := uniseg.StringWidth(string(r))
		if width < 1 {
			continue
		}
		if x+width > limit {
			break
		}
		u.SetContent(x, y, r, nil, style)
		x += width
	}
}
func (u *ui) box(x, y, w, h int, title string, color t.Color) {
	rule := strings.Repeat("─", w-2)
	u.line(x, y, w, border, "╭"+rule+"╮")
	u.line(x, y+h-1, w, border, "╰"+rule+"╯")
	u.line(x+2, y, w-4, color, " "+title+" ")
	for i := 1; i < h-1; i++ {
		u.line(x, y+i, 1, border, "│")
		u.line(x+w-1, y+i, 1, border, "│")
	}
}
func (u *ui) sample() {
	value := 0.0
	if v, err := cpu.Percent(0, false); err == nil && len(v) > 0 {
		value = v[0]
	}
	u.cpu = append(u.cpu, value)
	if len(u.cpu) > 250 {
		u.cpu = u.cpu[1:]
	}
	if m, err := mem.VirtualMemory(); err == nil {
		u.ram = m.UsedPercent
		u.ramInfo = fmt.Sprintf("%.1f / %.1f GiB", float64(m.Used)/(1<<30), float64(m.Total)/(1<<30))
	}
	path := u.state.Dir
	if path == "" {
		path = u.Dir
	}
	for path != "/" {
		if _, err := os.Stat(path); err == nil {
			break
		}
		next := filepath.Dir(path)
		if next == path {
			path = "/"
			break
		}
		path = next
	}
	if d, err := disk.Usage(path); err == nil {
		u.disk = d.UsedPercent
		u.diskInfo = fmt.Sprintf("%.1f GiB free", float64(d.Free)/(1<<30))
	}
}
func (u *ui) note(msg string) {
	u.events = append(u.events, time.Now().Format("15:04:05")+"  "+msg)
	if len(u.events) > 120 {
		u.events = u.events[len(u.events)-120:]
	}
}
func (u *ui) refresh(ctx context.Context) {
	if u.checking || u.busy {
		return
	}
	u.checking = true
	go func() { u.updates <- inspect(ctx) }()
}
func (u *ui) choices() []string {
	a := []string{"Refresh", "Help", "Quit"}
	if u.state.ID != "" {
		next := "Start"
		if u.state.Running {
			next = "Stop"
		}
		a = append([]string{next}, a...)
	} else if !u.state.Blocked {
		a = append([]string{"Install", "Storage", "Port", "Profile"}, a...)
	}
	if u.state.ID != "" || u.state.Mode == "Native" {
		a = append([]string{"Logs"}, a...)
	}
	if u.page == "commands" {
		filtered := []string{}
		for _, item := range a {
			if strings.Contains(strings.ToLower(item), strings.ToLower(u.input)) {
				filtered = append(filtered, item)
			}
		}
		return filtered
	}
	return a
}
func (u *ui) meter(x, y, w int, label string, v float64, c t.Color) {
	count := max(1, w-13)
	full := min(count, max(0, int(math.Round(float64(count)*v/100))))
	u.line(x, y, 6, faint, label)
	u.line(x+6, y, count, border, strings.Repeat("·", count))
	u.line(x+6, y, count, c, strings.Repeat("▰", full))
	u.line(x+w-5, y, 5, c, fmt.Sprintf("%4.0f%%", v))
}
func (u *ui) draw() {
	u.Clear()
	defer u.Show()
	w, h := u.Size()
	if w < 42 || h < 18 {
		u.line(0, 0, w, amber, "ruGenesis · resize to 42×18 or press q")
		return
	}
	tone := amber
	if u.state.Ready {
		tone = mint
	} else if u.state.Blocked && !u.state.Running {
		tone = rose
	}
	u.line(1, 0, 20, mint, "◈ ruGenesis "+version)
	subtitle := u.host + "  ·  linux/" + runtime.GOARCH
	if w >= 80 {
		subtitle = "rTorrent + ruTorrent     /     " + subtitle
	}
	u.line(22, 0, w-33, faint, subtitle)
	u.line(w-9, 0, 8, ink, time.Now().Format("15:04:05"))
	panel := w
	if w >= 76 {
		panel = w - max(31, w*38/100)
	}
	u.box(0, 2, panel, 8, "01  Services", mint)
	u.line(2, 3, panel-4, tone, "● "+u.state.Status+"    "+u.state.Mode)
	image := u.state.Image
	if image == "" {
		image = u.profile()
	}
	u.line(2, 4, panel-4, ink, image)
	url := u.state.URL
	if url == "" {
		url = fmt.Sprintf("http://127.0.0.1:%d/", u.Port)
	}
	dir := u.state.Dir
	if dir == "" {
		dir = u.Dir
	}
	u.line(2, 5, panel-4, sky, url)
	u.line(2, 6, panel-4, faint, dir)
	u.line(2, 8, panel-4, tone, u.state.Detail)
	if panel < w {
		ww := w - panel
		u.box(panel, 2, ww, 8, "02  Host", sky)
		xx := panel + 2
		u.meter(xx, 3, ww-4, "CPU", u.cpu[len(u.cpu)-1], mint)
		chart := ""
		for _, v := range u.cpu[max(0, len(u.cpu)-ww+4):] {
			chart += string([]rune("▁▂▃▄▅▆▇█")[min(7, max(0, int(v*0.08)))])
		}
		u.line(w-2-uniseg.StringWidth(chart), 4, ww-4, mint, chart)
		u.meter(xx, 5, ww-4, "RAM", u.ram, sky)
		u.line(xx+6, 6, ww-10, faint, u.ramInfo)
		u.meter(xx, 7, ww-4, "Disk", u.disk, amber)
		u.line(xx+6, 8, ww-10, faint, u.diskInfo)
	}
	title := "03  Activity"
	lines := u.events
	hint := "/ commands    ? help    r refresh    q quit"
	if w < 48 {
		hint = "/ commands  ? help  r refresh  q quit"
	}
	color := mint
	switch u.page {
	case "commands":
		title = "Commands  /" + u.input
		lines = nil
		items := u.choices()
		if len(items) == 0 {
			lines = []string{"No matches"}
		}
		for i, v := range items {
			marker := "    "
			if i == u.index {
				marker = "  ▸ "
			}
			lines = append(lines, marker+v)
		}
		hint = "↑ ↓ select    Enter run    Esc back"
	case "help":
		title = "Keyboard"
		lines = []string{" /     Search commands", " i     Review installation", " p     Edit port     d  Change storage", " f     Switch build profile", " l     Fetch recent service logs", " r     Refresh       q  Quit"}
		hint = "Esc back"
	case "Port", "Storage":
		title = u.page
		lines = []string{"› " + u.input + "▏"}
		hint = "Enter save    Esc discard"
	case "confirm":
		title = u.action + " · Review"
		color = amber
		lines = []string{"Service   " + u.state.Mode, "Action    " + u.action + " rugenesis", "Downloads are kept on disk."}
		if u.action == "Install" {
			lines = []string{u.profile(), u.Dir, fmt.Sprintf("Web  127.0.0.1:%d   Local access only", u.Port), "Docker will create a persistent container."}
		}
		hint = "y confirm    Esc cancel"
	}
	if u.busy {
		title = "Working · " + u.action
		hint = "Live output    Ctrl+C interrupt"
		color = amber
	}
	body := w
	if w >= 96 && h >= 21 && !u.busy {
		body = w - 34
		u.box(body, 10, 34, h-12, "04  Shortcuts", sky)
		menu := []string{"/    Command palette", "r    Refresh services", "?    Keyboard help", "q    Quit"}
		if u.state.ID != "" || u.state.Mode == "Native" {
			menu = append([]string{"l    Service logs"}, menu...)
		} else if !u.state.Blocked {
			menu = append([]string{"i    Review installation", "d    Storage directory", "p    Web port", "f    Switch profile"}, menu...)
		}
		for j, v := range menu[:min(len(menu), h-14)] {
			u.line(body+2, 11+j, 4, mint, v[:1])
			u.line(body+7, 11+j, 25, ink, v[5:])
		}
	}
	u.box(0, 10, body, h-12, title, color)
	n := h - 14
	from := max(0, len(lines)-n)
	if u.page == "commands" {
		from = max(0, u.index-n+1)
	} else if u.page != "" {
		from = 0
	}
	for i := from; i < min(len(lines), from+n); i++ {
		c := faint
		if i == len(lines)-1 || u.page != "" {
			c = ink
		}
		if u.page == "commands" && i == u.index {
			c = mint
		}
		if strings.Contains(lines[i], "Failed") {
			c = rose
		}
		u.line(2, 11+i-from, body-4, c, lines[i])
	}
	u.line(1, h-1, w-2, sky, hint)
}
func (u *ui) choose(ctx context.Context, a string) bool {
	u.page = ""
	u.index = 0
	u.input = ""
	switch a {
	case "Quit":
		return true
	case "Help":
		u.page = "help"
	case "Refresh":
		u.refresh(ctx)
		u.note("Checking services…")
	case "Logs":
		s := u.state
		go func() {
			out, err := logs(ctx, s)
			if err != nil {
				u.updates <- err.Error()
				return
			}
			for _, l := range strings.Split(out, "\n") {
				u.updates <- l
			}
		}()
	case "Start", "Stop", "Install":
		if a == "Install" {
			if err := u.Config.validate(); err != nil {
				u.note(err.Error())
				return false
			}
		}
		u.action = a
		u.target = u.state.ID
		u.page = "confirm"
	case "Storage":
		u.page = a
		u.input = u.Dir
	case "Port":
		u.page = a
		u.input = strconv.Itoa(u.Port)
	case "Profile":
		u.Fast = !u.Fast
		u.note(u.profile())
	}
	return false
}
func (u *ui) key(ctx context.Context, k *t.EventKey) bool {
	if k.Key() == t.KeyCtrlC {
		return true
	}
	if u.busy {
		return false
	}
	if k.Key() == t.KeyEsc {
		u.page = ""
		u.input = ""
		u.index = 0
		return false
	}
	switch u.page {
	case "help":
		u.page = ""
	case "confirm":
		if k.Rune() == 'y' {
			u.page = ""
			u.busy = true
			u.note(u.action + " started")
			go func(c Config, a, id string) {
				err := apply(ctx, a, c, id, func(msg string) { u.updates <- msg })
				u.updates <- finished{err}
			}(u.Config, u.action, u.target)
		} else if k.Rune() == 'n' {
			u.page = ""
		}
	case "Port", "Storage", "commands":
		items := u.choices()
		switch k.Key() {
		case t.KeyBackspace, t.KeyBackspace2:
			r := []rune(u.input)
			if len(r) > 0 {
				u.input = string(r[:len(r)-1])
			}
			u.index = 0
		case t.KeyCtrlU:
			u.input = ""
			u.index = 0
		case t.KeyRune:
			if unicode.IsPrint(k.Rune()) {
				u.input += string(k.Rune())
				u.index = 0
			}
		case t.KeyDown:
			if len(items) > 0 {
				u.index = (u.index + 1) % len(items)
			}
		case t.KeyUp:
			if len(items) > 0 {
				u.index = (u.index + len(items) - 1) % len(items)
			}
		case t.KeyEnter:
			if u.page == "commands" {
				if u.index < len(items) {
					return u.choose(ctx, items[u.index])
				}
				return false
			}
			c := u.Config
			if u.page == "Port" {
				c.Port, _ = strconv.Atoi(u.input)
			} else {
				c.Dir = filepath.Clean(u.input)
			}
			u.page = ""
			u.input = ""
			if err := c.validate(); err != nil {
				u.note(err.Error())
			} else {
				u.Config = c
				u.note("Updated setup plan")
			}
		}
	default:
		if k.Rune() == '/' || k.Key() == t.KeyCtrlP {
			u.page = "commands"
			u.input = ""
			u.index = 0
			return false
		}
		a := map[rune]string{'q': "Quit", 'r': "Refresh", 'i': "Install", 'l': "Logs", 'p': "Port", 'd': "Storage", 'f': "Profile", '?': "Help"}[k.Rune()]
		for _, v := range u.choices() {
			if v == a {
				return u.choose(ctx, a)
			}
		}
	}
	return false
}
func dashboard(ctx context.Context, c Config) error {
	s, err := t.NewScreen()
	if err != nil {
		return err
	}
	if err = s.Init(); err != nil {
		return err
	}
	defer s.Fini()
	s.SetStyle(t.StyleDefault.Background(bg).Foreground(ink))
	host, _ := os.Hostname()
	u := ui{Screen: s, Config: c, host: host, updates: make(chan any, 256), state: State{Status: "Checking", Blocked: true}}
	u.note("Press / to browse available commands")
	u.sample()
	u.refresh(ctx)
	keys := make(chan t.Event, 10)
	quit := make(chan struct{})
	defer close(quit)
	go s.ChannelEvents(keys, quit)
	tick := time.NewTicker(time.Second)
	defer tick.Stop()
	frames := time.NewTicker(80 * time.Millisecond)
	defer frames.Stop()
	dirty := true
	for {
		select {
		case <-ctx.Done():
			return nil
		case event := <-keys:
			switch k := event.(type) {
			case nil:
				return nil
			case *t.EventKey:
				if u.key(ctx, k) {
					return nil
				}
			case *t.EventResize:
				s.Sync()
			}
		case now := <-tick.C:
			u.sample()
			if now.Unix()%5 == 0 {
				u.refresh(ctx)
			}
		case change := <-u.updates:
			switch v := change.(type) {
			case State:
				u.checking = false
				if u.state.Status != v.Status {
					u.note(v.Status + " · " + v.Detail)
					u.index = 0
				}
				u.state = v
			case finished:
				u.busy = false
				if v.err != nil {
					u.note("Failed · " + v.err.Error())
				}
				u.refresh(ctx)
			case string:
				u.note(v)
			}
		case <-frames.C:
			if dirty {
				u.draw()
				dirty = false
			}
			continue
		}
		dirty = true
	}
}
