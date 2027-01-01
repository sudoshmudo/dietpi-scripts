import asyncio
import json
import os
import socket
import subprocess
import time

from dotenv import load_dotenv
import http.server
import socketserver
import websockets
import multiprocessing

load_dotenv()

ipc_socket = "/tmp/mpvsocket"
timeout_in_seconds = 3

class NativePlay:
    def __init__(self):
        self.active = False
        self.process = None
        self.mpv = None
        self.af = None
        self.channels = None
        self.lastPlaySeek = None

    def init_mpv_process(self):
        self.active = False
        os.system("killall -9 mpv")
        print("\ncreating mpv instance...")
        env = os.environ.copy()
        env.setdefault("XDG_RUNTIME_DIR", "/run/soloist-pipewire")
        subprocess.Popen(["mpv", "--no-video", "--idle", "--ao=pipewire", "--audio-channels=stereo", f"--input-ipc-server={ipc_socket}"], env=env)
        time.sleep(4)
        self.mpv = socket.socket(socket.AF_UNIX)
        self.mpv.connect(ipc_socket)
        self.mpv.settimeout(timeout_in_seconds)
        self.active = True
        if self.channels is not None:
            self.send({ "command": ["set_property", "audio-channels", self.channels] })
        if self.af is not None:
            self.send({ "command": ["set_property", "af", self.af] })
        print("created and connected to mpv")


    def send(self, data):
        self.mpv.send(json.dumps(data).encode('utf-8') + b'\n')

    def healthcheck(self):
        try:
            self.send({ "command": ["get_property", "time-pos"], "request_id": 7001 })
            
            response = self.mpv.recv(1024).decode('utf-8').strip()

            if response is not None and len(response) > 0:
                return True
            
            return False
        except Exception as e:
            print(f"Error during healthcheck: {e}")
            return False


    async def listen_websocket(self):
        self.init_mpv_process()
        async for websocket in websockets.connect("ws://127.0.0.1:6492/ws"):
            try:
                # my_websocket = websocket
                async for message in websocket:
                    if message is None or message == '':
                        continue
                    
                    #if not 'ping' in repr(message) and False:
                        #print("RAW MESSAGE:", repr(message))

                    data = json.loads(message)

                    if data["EventName"] == "restart":
                        self.init_mpv_process()

                    if not self.active:
                        continue

                    if data["EventName"] == "loadstart":
                        self.send({ "command": ["loadfile", os.getenv('BASE_URI') + "/" + data["MediaId"] + "/" + data["FileId"] + "." + data["Extension"], "replace" ] })

                    if data["EventName"] == "seeked":
                        self.send({ "command": ["set_property", "time-pos", data["CurrentTime"]] })
                        self.lastPlaySeek = time.time()

                    if data["EventName"] == "play":
                        self.send({ "command": ["set_property", "pause", False] })
                        self.send({ "command": ["set_property", "time-pos", data["CurrentTime"]] })
                        self.lastPlaySeek = time.time()
                    
                    if data["EventName"] == "pause":
                        self.send({ "command": ["set_property", "pause", True] })

                    if data["EventName"] == "channels":
                        self.send({ "command": ["set_property", "audio-channels", data["channels"]] })
                        self.channels = data["channels"]

                    if data["EventName"] == "filter":
                        self.send({ "command": ["set_property", "af", data["af"]] })
                        self.af = data["af"]

                    if data["EventName"] == "info" and self.af is not None:
                        try:
                            print(self.af)
                            await websocket.send(json.dumps({ "EventName": "infoOut", "af": self.af }))
                        except Exception as e:
                            print(e)

                    if data["EventName"] == "nudge":
                        self.send({"command": ["seek", data["value"]]})

                    if data["EventName"] == "ping":
                        time_now = time.time()
                        if self.lastPlaySeek != None and time_now - self.lastPlaySeek <= 6:
                            self.send({ "command": ["set_property", "time-pos", data["CurrentTime"]] })

                    if (data["EventName"] == "play" or data["EventName"] == "pause") and not self.healthcheck():
                        self.init_mpv_process()

            except json.JSONDecodeError as e:
                print("Error on JSONDecodeError")
                print(e, e.msg, e.__traceback__)
                continue

            except websockets.ConnectionClosed:
                websocket = None
                continue

def web_server():
    os.chdir("./www/public")
    httpd = socketserver.TCPServer(("", 8005), http.server.SimpleHTTPRequestHandler)
    httpd.serve_forever()
    return True

if __name__ == '__main__':
    p = multiprocessing.Process(target=web_server, args=())
    p.daemon = True
    p.start()

    native_play = NativePlay()
    asyncio.run(native_play.listen_websocket())
