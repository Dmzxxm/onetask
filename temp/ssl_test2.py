import ssl
import threading
import urllib.request
import urllib.error

URLS = [
    "https://dav.jianguoyun.com/dav/",
    "https://dav.jianguoyun.com/dav/onetask/tasks.json",
]

def try_req(url, in_thread, headers=None, label=""):
    def run():
        try:
            req = urllib.request.Request(url, method="GET")
            for k, v in (headers or {}).items():
                req.add_header(k, v)
            with urllib.request.urlopen(req, timeout=15) as r:
                print(f"{label}: OK HTTP {r.status}")
        except urllib.error.HTTPError as e:
            print(f"{label}: TLS OK, HTTP {e.code}")
        except Exception as e:
            print(f"{label}: FAIL {e}")
    if in_thread:
        t = threading.Thread(target=run, daemon=True)
        t.start()
        t.join()
    else:
        run()

HEADERS = {
    "Authorization": "Basic dGVzdDp0ZXN0",
    "Content-Type": "application/json; charset=utf-8",
}

try_req(URLS[0], False, None, "主线程+根路径+无头")
try_req(URLS[0], True, HEADERS, "子线程+根路径+带头")
try_req(URLS[1], True, HEADERS, "子线程+tasks.json+带头")
try_req(URLS[1], False, HEADERS, "主线程+tasks.json+带头")
