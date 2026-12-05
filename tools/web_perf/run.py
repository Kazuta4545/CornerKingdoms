"""Web frame time (growing map chat, step 6; see web_perf.gd for the steps):
open each web perf export in headless Chrome (Playwright), wait for the
harness's WEBPERF line, print it with the console errors. Usage:
  python3 web_perf_run.py <root dir served> <rel/index.html?query> ..."""
import sys, json, threading, http.server, functools, time
from playwright.sync_api import sync_playwright

root = sys.argv[1]
pages = sys.argv[2:]
handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=root)
class Quiet(handler.func):
    def log_message(self, *a): pass
srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Quiet, directory=root))
port = srv.server_address[1]
threading.Thread(target=srv.serve_forever, daemon=True).start()
with sync_playwright() as p:
    browser = p.chromium.launch(args=["--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"])
    for rel in pages:
        ctx = browser.new_context(viewport={"width": 512, "height": 512})
        page = ctx.new_page()
        lines, errors = [], []
        page.on("console", lambda m: (lines.append(m.text), errors.append(m.text) if m.type == "error" else None))
        page.on("pageerror", lambda e: errors.append("pageerror: " + str(e)))
        t0 = time.time()
        page.goto(f"http://127.0.0.1:{port}/{rel}")
        got = None
        while time.time() - t0 < 600:
            page.wait_for_timeout(1000)
            hit = [l for l in lines if l.startswith("WEBPERF ")]
            if hit:
                got = json.loads(hit[0][8:])
                break
        renderer = page.evaluate("""() => { const c = document.createElement('canvas'); const g = c.getContext('webgl2');
            if (!g) return 'no webgl2'; const d = g.getExtension('WEBGL_debug_renderer_info');
            return d ? g.getParameter(d.UNMASKED_RENDERER_WEBGL) : g.getParameter(g.RENDERER); }""")
        print(json.dumps({"page": rel, "secs": round(time.time() - t0), "renderer": renderer, "result": got,
                          "errors": errors[:10]}))
        sys.stdout.flush()
        ctx.close()
    browser.close()
srv.shutdown()
