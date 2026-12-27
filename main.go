//go:build linux

package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"os"
	"os/signal"
	"path/filepath"
	"strings"
	"syscall"
	"time"
)

const version = "0.1.0"

func defaults() Config {
	home, _ := os.UserHomeDir()
	return Config{Dir: filepath.Join(home, "rugenesis-storage"), Port: 8080}
}
func main() {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	if err := cli(ctx, os.Args[1:]); err != nil {
		fmt.Fprintln(os.Stderr, "rugenesis:", err)
		os.Exit(1)
	}
}
func cli(ctx context.Context, args []string) error {
	cmd := "dashboard"
	if len(args) > 0 {
		cmd = args[0]
		args = args[1:]
	}
	switch cmd {
	case "version", "--version":
		fmt.Println("rugenesis", version)
		return nil
	case "help", "-h", "--help":
		fmt.Print(`rugenesis   rTorrent + ruTorrent for Linux

  rugenesis                      Open the interactive dashboard
  rugenesis inspect [--json]     Check the local installation
  rugenesis install [--yes]      Review or install a private Docker stack
  rugenesis start --yes          Start the managed stack
  rugenesis stop --yes           Stop the stack and keep downloads
  rugenesis logs                 Show recent service logs
  rugenesis version              Print the CLI version

Use rugenesis <command> --help for options.
`)
		return nil
	case "install", "inspect", "status", "start", "stop", "logs", "dashboard":
	default:
		return fmt.Errorf("unknown command %q; see rugenesis --help", cmd)
	}
	c := defaults()
	f := flag.NewFlagSet("rugenesis "+cmd, flag.ContinueOnError)
	var jsonOut, yes bool
	if cmd == "inspect" || cmd == "status" {
		f.BoolVar(&jsonOut, "json", false, "machine-readable status")
	}
	if cmd == "install" || cmd == "dashboard" {
		f.IntVar(&c.Port, "port", c.Port, "localhost web port")
		f.StringVar(&c.Dir, "dir", c.Dir, "new absolute storage directory")
		f.BoolVar(&c.Fast, "quick", false, "use prebuilt 0.16.29 / 5.3.29 instead of 0.16.32 / 5.3.30")
	}
	if cmd == "install" || cmd == "start" || cmd == "stop" {
		f.BoolVar(&yes, "yes", false, "apply changes after reviewing the plan")
	}
	if err := f.Parse(args); err != nil {
		if err == flag.ErrHelp {
			return nil
		}
		return err
	}
	if f.NArg() != 0 {
		return fmt.Errorf("unexpected argument %q", f.Arg(0))
	}
	c.Dir = filepath.Clean(c.Dir)
	if cmd == "dashboard" {
		return dashboard(ctx, c)
	}
	s := inspect(ctx)
	if cmd == "logs" {
		msg, err := logs(ctx, s)
		if err == nil {
			fmt.Println(msg)
		}
		return err
	}
	if cmd == "inspect" || cmd == "status" {
		if jsonOut {
			return json.NewEncoder(os.Stdout).Encode(s)
		}
		fmt.Printf("%s  /  %s\n%s\n%s\n%s\n%s\n", s.Mode, s.Status, s.Image, s.Detail, s.URL, s.Dir)
		return nil
	}
	action := strings.ToUpper(cmd[:1]) + cmd[1:]
	if s.Blocked {
		return errors.New(s.Detail)
	}
	if cmd == "install" {
		if s.ID != "" {
			return errors.New("rugenesis is already installed")
		}
		if err := c.validate(); err != nil {
			return err
		}
		fmt.Printf("Install %s\nStorage  %s\nWeb      http://127.0.0.1:%d/\n", c.profile(), c.Dir, c.Port)
	}
	if !yes {
		fmt.Printf("No changes. Apply with rugenesis %s --yes (include the same options).\n", cmd)
		return nil
	}
	return apply(ctx, action, c, s.ID, func(line string) { fmt.Println(line) })
}
func (c Config) profile() string {
	if c.Fast {
		return "Quick   0.16.29 / 5.3.29"
	}
	return "Source  0.16.32 / 5.3.30"
}
func logs(ctx context.Context, s State) (string, error) {
	ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	if s.Mode == "Native" {
		return run(ctx, "journalctl", "-u", "rtorrent", "-n", "50", "--no-pager")
	}
	if s.ID == "" {
		return "", errors.New("no managed installation")
	}
	return run(ctx, "docker", "logs", "--tail", "50", s.ID)
}
