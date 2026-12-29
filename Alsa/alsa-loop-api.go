package main

import (
	"net/http"
	"os"
	"os/exec"
	"strings"
	"time"
)

const (
	service   = "alsa-loop.service"
	addr      = ":8420"
	stateFile = "/run/alsa-loop-stopped"
)

var playerServices = []string{"native-play.service", "raspotify.service"}

var pcmDevices = []string{"/dev/snd/pcmC0D0p", "/dev/snd/pcmC0D0c"}

func run(name string, args ...string) bool {
	return exec.Command(name, args...).Run() == nil
}

func isRunning() bool {
	return run("systemctl", "is-active", "--quiet", service)
}

func unitActive(unit string) bool {
	return run("systemctl", "is-active", "--quiet", unit)
}

func stopPlayers() {
	var stopped []string
	for _, unit := range playerServices {
		if unitActive(unit) {
			stopped = append(stopped, unit)
			run("systemctl", "stop", unit)
		}
	}
	os.WriteFile(stateFile, []byte(strings.Join(stopped, "\n")), 0644)
	run("pkill", "-9", "-x", "mpv")
	args := append([]string{"-k", "-9"}, pcmDevices...)
	run("fuser", args...)
}

func startPlayers() {
	data, err := os.ReadFile(stateFile)
	if err != nil {
		return
	}
	for _, unit := range strings.Split(strings.TrimSpace(string(data)), "\n") {
		if unit != "" {
			run("systemctl", "start", unit)
		}
	}
	os.Remove(stateFile)
}

func setRunning(enabled bool) bool {
	if enabled {
		if isRunning() {
			return true
		}
		stopPlayers()
		time.Sleep(200 * time.Millisecond)
		run("systemctl", "start", service)
		for i := 0; i < 8; i++ {
			time.Sleep(200 * time.Millisecond)
			if isRunning() {
				return true
			}
		}
		return false
	}
	if isRunning() {
		run("systemctl", "stop", service)
	}
	startPlayers()
	return false
}

func handle(w http.ResponseWriter, r *http.Request) {
	path := strings.TrimSuffix(r.URL.Path, "/")
	var running bool
	switch path {
	case "/status":
		running = isRunning()
	case "/toggle":
		running = setRunning(!isRunning())
	case "/on":
		running = setRunning(true)
	case "/off":
		running = setRunning(false)
	default:
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusNotFound)
		w.Write([]byte(`{"error":"not found"}`))
		return
	}
	state := "false"
	if running {
		state = "true"
	}
	w.Header().Set("Content-Type", "application/json")
	w.Write([]byte(`{"running":` + state + `}`))
}

func main() {
	http.HandleFunc("/", handle)
	http.ListenAndServe(addr, nil)
}
