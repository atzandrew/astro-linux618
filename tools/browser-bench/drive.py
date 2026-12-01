#!/usr/bin/env python3
"""Drive Firefox (Marionette, port 2828) or Chromium (CDP, port 9222) with
stdlib only: navigate, evaluate JS, poll until a JS condition is true.
  drive.py ff|cr eval  '<js expression>'
  drive.py ff|cr nav   <url>
  drive.py ff|cr wait  '<js expression truthy when done>' [timeout_s]
Chromium: page JS. Firefox: content context unless FFCTX=chrome."""
import base64, json, os, socket, sys, time, urllib.request

class Marionette:
    def __init__(s, port=2828):
        s.sock = socket.create_connection(("127.0.0.1", port)); s.id = 0; s.buf = b""
        s._recv()
        s.cmd("WebDriver:NewSession", {"capabilities": {}})
        s.cmd("Marionette:SetContext", {"value": os.environ.get("FFCTX", "content")})
    def _recv(s):
        while b":" not in s.buf: s.buf += s.sock.recv(65536)
        n, rest = s.buf.split(b":", 1); n = int(n)
        while len(rest) < n: rest += s.sock.recv(65536)
        s.buf = rest[n:]; return json.loads(rest[:n])
    def cmd(s, name, params):
        s.id += 1; m = json.dumps([0, s.id, name, params]).encode()
        s.sock.sendall(str(len(m)).encode() + b":" + m)
        r = s._recv()
        if r[2]: raise RuntimeError(r[2])
        return r[3]
    def eval(s, js):
        return s.cmd("WebDriver:ExecuteScript", {"script": "return (" + js + ");", "args": []}).get("value")
    def nav(s, url):
        s.cmd("WebDriver:Navigate", {"url": url})

class CDP:
    def __init__(s, port=9222):
        tabs = json.load(urllib.request.urlopen(f"http://127.0.0.1:{port}/json"))
        ws = [t for t in tabs if t["type"] == "page"][0]["webSocketDebuggerUrl"]
        host, path = ws[5:].split("/", 1)
        s.sock = socket.create_connection(tuple([host.split(":")[0], int(host.split(":")[1])]))
        key = base64.b64encode(os.urandom(16)).decode()
        s.sock.sendall((f"GET /{path} HTTP/1.1\r\nHost: {host}\r\nUpgrade: websocket\r\n"
            f"Connection: Upgrade\r\nSec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n").encode())
        h = b""
        while b"\r\n\r\n" not in h: h += s.sock.recv(1)
        s.id = 0
    def _send(s, data):
        data = data.encode(); mask = os.urandom(4); n = len(data)
        hdr = bytes([0x81]) + (bytes([0x80 | n]) if n < 126 else bytes([0x80 | 126]) + n.to_bytes(2, "big") if n < 65536 else bytes([0x80 | 127]) + n.to_bytes(8, "big"))
        s.sock.sendall(hdr + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(data)))
    def _rx(s, n):
        b = b""
        while len(b) < n: b += s.sock.recv(n - len(b))
        return b
    def _recv(s):
        out = b""
        while True:
            b0, b1 = s._rx(2); n = b1 & 0x7f
            if n == 126: n = int.from_bytes(s._rx(2), "big")
            elif n == 127: n = int.from_bytes(s._rx(8), "big")
            out += s._rx(n)
            if b0 & 0x80: return out.decode()
    def cmd(s, method, params):
        s.id += 1; s._send(json.dumps({"id": s.id, "method": method, "params": params}))
        while True:
            r = json.loads(s._recv())
            if r.get("id") == s.id:
                if "error" in r: raise RuntimeError(r["error"])
                return r["result"]
    def eval(s, js):
        r = s.cmd("Runtime.evaluate", {"expression": js, "returnByValue": True, "awaitPromise": True})
        if "exceptionDetails" in r: raise RuntimeError(r["exceptionDetails"])
        return r["result"].get("value")
    def nav(s, url):
        s.cmd("Page.navigate", {"url": url})

def main():
    b, op, arg = sys.argv[1], sys.argv[2], sys.argv[3]
    d = Marionette() if b == "ff" else CDP()
    if op == "eval":
        r = d.eval(arg); print(r if isinstance(r, str) else json.dumps(r, indent=1))
    elif op == "nav": d.nav(arg)
    elif op == "wait":
        t0 = time.time(); to = float(sys.argv[4]) if len(sys.argv) > 4 else 1800
        while time.time() - t0 < to:
            try:
                if d.eval(arg): print(f"done {time.time()-t0:.0f}s"); return
            except Exception: pass
            time.sleep(5)
        print("timeout"); sys.exit(1)
if __name__ == "__main__":
    main()
