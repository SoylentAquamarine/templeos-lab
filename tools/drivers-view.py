"""View-only live screen of the TempleDrivers VM, for the Roku hub's browser. Only this computer can reach it."""
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from subprocess import SubprocessError, run
from tempfile import TemporaryDirectory

VM, PORT = "TempleDrivers", 18096
PAGE = b"""<!doctype html><title>TempleOS drivers</title>
<style>body{margin:0;background:#101322;color:white;font:24px sans-serif;text-align:center}
img{width:100vw;height:96vh;margin-top:2vh;object-fit:contain}[hidden]{display:none}</style>
<div id="msg">Connecting to the driver test machine...</div><img hidden>
<script>
const view=document.querySelector('img'),msg=document.querySelector('div');
async function refresh(){
  try{
    const r=await fetch('/frame.png');if(!r.ok)throw Error();
    const old=view.src;view.src=URL.createObjectURL(await r.blob());if(old)URL.revokeObjectURL(old);
    msg.hidden=true;view.hidden=false;
  }catch(e){view.hidden=true;msg.hidden=false;msg.textContent='The driver test machine is off. It only runs during tests.'}
  setTimeout(refresh,1800);
}
refresh();
</script>"""


class View(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.headers.get("Host") != f"127.0.0.1:{PORT}":
            return self.send_error(403)
        if self.path == "/":
            kind, data = "text/html", PAGE
        elif self.path == "/frame.png":
            with TemporaryDirectory() as folder:
                shot = Path(folder) / "screen.png"
                try:
                    run(["VBoxManage", "controlvm", VM, "screenshotpng", str(shot)],
                        check=True, timeout=4, capture_output=True)
                    kind, data = "image/png", shot.read_bytes()
                except (OSError, SubprocessError):
                    return self.send_error(503)
        else:
            return self.send_error(404)
        self.send_response(200)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *args):
        pass


HTTPServer(("127.0.0.1", PORT), View).serve_forever()
