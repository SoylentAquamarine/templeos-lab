from http.server import HTTPServer, BaseHTTPRequestHandler
from subprocess import run, SubprocessError
from tempfile import TemporaryDirectory
from pathlib import Path

class View(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.headers.get("Host") != "127.0.0.1:18095":
            return self.send_error(403)
        if self.path == "/":
            kind = "text/html"
            data = b"""<!doctype html><title>TempleOS</title>
<style>body{margin:0;background:#101322;color:white;font:24px sans-serif;text-align:center}img{width:100vw;height:96vh;margin-top:2vh;object-fit:contain;image-rendering:auto}</style>
<div id="msg">Connecting to TempleOS...</div><img hidden>
<script>
const view=document.querySelector('img'),msg=document.querySelector('div');
async function refresh(){
try{
const response=await fetch('/frame.png');
if(!response.ok)throw Error();
const old=view.src;
view.src=URL.createObjectURL(await response.blob());
if(old)URL.revokeObjectURL(old);
msg.hidden=true;view.hidden=false;
}catch(e){view.hidden=true;msg.hidden=false;msg.textContent='TempleOS display unavailable. Check the virtual machine.'}
setTimeout(refresh,1800);
}
refresh();
</script>"""
        elif self.path == "/frame.png":
            kind = "image/png"
            with TemporaryDirectory() as folder:
                path = Path(folder)/"screen.png"
                try:
                    run(["VBoxManage","controlvm","TempleClassic","screenshotpng",str(path)],check=True,timeout=4)
                    data = path.read_bytes()
                except (OSError,SubprocessError):
                    return self.send_error(503)
        else:
            return self.send_error(404)
        self.send_response(200)
        self.send_header("Content-Type",kind)
        self.send_header("Content-Length",str(len(data)))
        self.send_header("Cache-Control","no-store")
        self.send_header("Cross-Origin-Resource-Policy","same-origin")
        self.send_header("X-Frame-Options","DENY")
        self.end_headers()
        self.wfile.write(data)

HTTPServer(("127.0.0.1",18095),View).serve_forever()
