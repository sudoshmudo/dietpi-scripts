package main

import (
	"encoding/json"
	"net/http"
	"os"
	"os/exec"
	"strings"
	"time"
)

const (
	service         = "alsa-loop.service"
	pipewireService = "soloist-pipewire.service"
	pipewireSocket  = "/run/soloist-pipewire/pipewire-0"
	addr            = ":8420"
	stateFile       = "/run/alsa-loop-stopped"
)

var playerServices = []string{"native-play.service", "soloist.service"}

var pcmDevices = []string{"/dev/snd/pcmC0D0p", "/dev/snd/pcmC0D0c"}

type loopState struct {
	Enabled bool `json:"enabled"`
}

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
	if unitActive(pipewireService) {
		run("systemctl", "stop", pipewireService)
	}
}

func waitForPipeWire() {
	for i := 0; i < 50; i++ {
		if _, err := os.Stat(pipewireSocket); err == nil {
			return
		}
		time.Sleep(100 * time.Millisecond)
	}
}

func startPlayers() {
	run("systemctl", "start", pipewireService)
	waitForPipeWire()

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

func writeJSON(w http.ResponseWriter, code int, body string) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(code)
	w.Write([]byte(body))
}

func encodeState(w http.ResponseWriter, enabled bool) {
	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(loopState{Enabled: enabled})
}

func methodNotAllowed(w http.ResponseWriter, allow string) {
	w.Header().Set("Allow", allow)
	writeJSON(w, http.StatusMethodNotAllowed, `{"error":"method not allowed"}`)
}

func handle(w http.ResponseWriter, r *http.Request) {
	path := strings.TrimSuffix(r.URL.Path, "/")
	if path != "/loop" {
		writeJSON(w, http.StatusNotFound, `{"error":"not found"}`)
		return
	}
	switch r.Method {
	case http.MethodGet:
		encodeState(w, isRunning())
	case http.MethodPost:
		encodeState(w, setRunning(true))
	case http.MethodDelete:
		encodeState(w, setRunning(false))
	default:
		methodNotAllowed(w, "GET, POST, DELETE")
	}
}

func main() {
	setRunning(false)
	http.HandleFunc("/", handle)
	http.ListenAndServe(addr, nil)
}
