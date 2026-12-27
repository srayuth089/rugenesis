//go:build linux

package main

import (
	"bufio"
	"context"
	_ "embed"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

//go:embed Dockerfile
var recipe string

const name = "rugenesis"
const tag = "rugenesis:0.16.32-5.3.30"
const quick = "crazymax/rtorrent-rutorrent@sha256:e4667da47a43ad304caca26a80e205540076dcae2cc57ff1fb39de272d09974e"
const owner = "io.rugenesis.managed"

type Config struct {
	Dir  string
	Port int
	Fast bool
}
type State struct {
	Mode, Status, Detail, URL, Dir, ID, Image string
	Running, Ready, Blocked                   bool
}

func run(ctx context.Context, args ...string) (string, error) {
	c := exec.CommandContext(ctx, args[0], args[1:]...)
	b, err := c.CombinedOutput()
	s := strings.TrimSpace(string(b))
	if err != nil && s != "" {
		return s, errors.New(s)
	}
	return s, err
}
func native() bool {
	_, err := os.Stat("/etc/systemd/system/rtorrent.service")
	return err == nil
}
func inspect(ctx context.Context) State {
	ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	if native() {
		s := State{Mode: "Native", Status: "Offline", Blocked: true, Detail: "Manage this installation with systemctl.", URL: "http://127.0.0.1/", Dir: "/run/rtorrent"}
		start, _ := run(ctx, "systemctl", "show", "rtorrent", "-p", "ExecStart", "--value")
		if _, after, found := strings.Cut(start, "import="); found && len(strings.Fields(after)) > 0 {
			s.Dir = filepath.Dir(strings.Fields(after)[0])
		}
		_, e := run(ctx, "systemctl", "is-active", "--quiet", "rtorrent")
		s.Running = e == nil
		if s.Running {
			s.Status = "Running"
			s.Detail = "Checking Apache and RPC socket"
		}
		_, web := run(ctx, "systemctl", "is-active", "--quiet", "apache2")
		sock, sockErr := os.Stat("/run/rtorrent/rpc.socket")
		s.Ready = s.Running && web == nil && sockErr == nil && sock.Mode()&os.ModeSocket != 0
		if s.Ready {
			s.Status = "Online"
			s.Detail = "Apache active · RPC socket present"
		}
		if v, _ := run(ctx, "rtorrent", "-h"); strings.Contains(v, "client version ") {
			s.Image = "rTorrent " + strings.TrimSuffix(strings.TrimSpace(strings.Split(strings.SplitN(v, "client version ", 2)[1], "\n")[0]), ".")
		}
		return s
	}
	s := State{Mode: "Docker", Status: "Unavailable", Blocked: true}
	if _, err := exec.LookPath("docker"); err != nil {
		s.Detail = "Install Docker Engine and start its service."
		return s
	}
	endpoint := os.Getenv("DOCKER_HOST")
	if endpoint == "" {
		endpoint, _ = run(ctx, "docker", "context", "inspect", "--format", "{{.Endpoints.docker.Host}}")
	}
	if !strings.HasPrefix(endpoint, "unix://") {
		s.Detail = "Choose a local Docker socket."
		return s
	}
	result, err := run(ctx, "docker", "container", "inspect", name)
	if err != nil {
		if strings.Contains(result, "No such container") || strings.Contains(result, "No such object") {
			s.Status = "Not installed"
			s.Detail = "Review storage and web port before setup."
			s.Blocked = false
		} else {
			s.Detail = err.Error()
		}
		return s
	}
	var data []struct {
		Id     string
		Config struct {
			Labels map[string]string
			Image  string
		}
		State struct {
			Running bool
			Status  string
			Health  struct{ Status string }
		}
	}
	if json.Unmarshal([]byte(result), &data) != nil || len(data) != 1 {
		s.Detail = "Invalid Docker response"
		return s
	}
	c := data[0]
	l := c.Config.Labels
	if l[owner] != "1" {
		s.Detail = "Container rugenesis is owned by another installation."
		return s
	}
	s.ID = c.Id
	s.Running = c.State.Running
	s.Blocked = false
	s.Dir = l["io.rugenesis.dir"]
	s.Image = "rTorrent 0.16.32 · ruTorrent 5.3.30"
	if c.Config.Image == quick {
		s.Image = "rTorrent 0.16.29 · ruTorrent 5.3.29"
	}
	s.URL = "http://127.0.0.1:" + l["io.rugenesis.port"] + "/"
	s.Status = c.State.Status
	s.Detail = "Data kept on disk"
	if s.Running {
		s.Detail = "Health check · " + c.State.Health.Status
		if c.State.Health.Status == "healthy" && healthy(ctx, s.URL) {
			s.Status = "Online"
			s.Ready = true
			s.Detail = "rTorrent RPC and ruTorrent HTTP ready"
		}
	}
	return s
}
func healthy(ctx context.Context, url string) bool {
	req, err := http.NewRequestWithContext(ctx, "GET", url, nil)
	if err != nil {
		return false
	}
	client := http.Client{Timeout: 2 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	resp, err := client.Do(req)
	if err != nil {
		return false
	}
	defer resp.Body.Close()
	return resp.StatusCode == 200
}
func (c Config) validate() error {
	if c.Port < 1024 || c.Port > 65535 {
		return errors.New("web port must be 1024–65535")
	}
	if !filepath.IsAbs(c.Dir) || filepath.Clean(c.Dir) == "/" || strings.ContainsAny(c.Dir, ":,\n\r\x00") {
		return errors.New("use a dedicated absolute path without commas")
	}
	if _, err := os.Lstat(c.Dir); err == nil {
		return errors.New("choose a new directory; existing files are protected")
	} else if !os.IsNotExist(err) {
		return err
	}
	return nil
}
func (c Config) args() []string {
	p := strconv.Itoa(c.Port)
	args := []string{"run", "-d", "--name", name, "--restart", "unless-stopped", "--health-interval", "10s", "--label", owner + "=1", "--label", "io.rugenesis.port=" + p, "--label", "io.rugenesis.dir=" + c.Dir, "-p", "127.0.0.1:" + p + ":8080"}
	for _, d := range []string{"data", "downloads", "passwd"} {
		args = append(args, "-v", filepath.Join(c.Dir, d)+":/"+d+":Z")
	}
	if os.Getuid() != 0 {
		args = append(args, "-e", fmt.Sprint("PUID=", os.Getuid()), "-e", fmt.Sprint("PGID=", os.Getgid()))
	}
	if c.Fast {
		return append(args, quick)
	}
	return append(args, tag)
}
func stream(ctx context.Context, log func(string), input string, args ...string) error {
	cmd := exec.CommandContext(ctx, "docker", args...)
	cmd.Stdin = strings.NewReader(input)
	r, err := cmd.StdoutPipe()
	if err != nil {
		return err
	}
	cmd.Stderr = cmd.Stdout
	if err = cmd.Start(); err != nil {
		return err
	}
	scan := bufio.NewScanner(r)
	scan.Buffer(make([]byte, 65536), 4<<20)
	for scan.Scan() {
		if msg := strings.TrimSpace(scan.Text()); msg != "" {
			log(msg)
		}
	}
	if err = scan.Err(); err != nil {
		cmd.Process.Kill()
		cmd.Wait()
		return err
	}
	return cmd.Wait()
}
func apply(ctx context.Context, action string, conf Config, expected string, log func(string)) error {
	s := inspect(ctx)
	if s.Blocked {
		return errors.New(s.Detail)
	}
	if s.ID != expected {
		return errors.New("container changed, review again")
	}
	switch action {
	case "Install":
		if s.ID != "" {
			return errors.New("already installed")
		}
		if err := conf.validate(); err != nil {
			return err
		}
		listener, err := net.Listen("tcp", "127.0.0.1:"+strconv.Itoa(conf.Port))
		if err != nil {
			return err
		}
		listener.Close()
		if conf.Fast {
			log("Pulling the pinned multi-platform image")
			if err := stream(ctx, log, "", "pull", quick); err != nil {
				return err
			}
		} else if _, err := run(ctx, "docker", "image", "inspect", tag); err != nil {
			log("Compiling rTorrent and libtorrent 0.16.32")
			if err := stream(ctx, log, recipe, "build", "-t", tag, "-"); err != nil {
				return err
			}
		}
		if err := os.MkdirAll(filepath.Dir(conf.Dir), 0755); err != nil {
			return err
		}
		if err := os.Mkdir(conf.Dir, 0700); err != nil {
			return err
		}
		for _, d := range []string{"data", "downloads", "passwd"} {
			if err := os.Mkdir(filepath.Join(conf.Dir, d), 0755); err != nil {
				return err
			}
		}
		log("Creating the local web service")
		if err := stream(ctx, log, "", conf.args()...); err != nil {
			return err
		}
	case "Start", "Stop":
		if s.ID == "" {
			return errors.New("container missing")
		}
		if err := stream(ctx, log, "", strings.ToLower(action), s.ID); err != nil {
			return err
		}
		if action == "Stop" {
			log("Stopped · downloads preserved")
			return nil
		}
	default:
		return errors.New("unknown action")
	}
	log("Waiting for RPC and HTTP checks")
	for i := 0; i < 40; i++ {
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-time.After(2 * time.Second):
		}
		result := inspect(ctx)
		if result.Ready {
			log("Ready · " + result.URL)
			return nil
		}
		if !result.Running {
			break
		}
	}
	return errors.New("not ready; inspect docker logs rugenesis")
}
