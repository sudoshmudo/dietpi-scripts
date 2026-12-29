package main

import (
	"net/http"
	"os/exec"
	"strings"
)

const (
	service = "alsa-loop.service"
	addr    = ":8420"
)

func isRunning() bool {
	return exec.Command("systemctl", "is-active", "--quiet", service).Run() == nil
}

func setRunning(enabled bool) bool {
	action := "stop"
	if enabled {
		action = "start"
	}
	exec.Command("systemctl", action, service).Run()
	return isRunning()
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
