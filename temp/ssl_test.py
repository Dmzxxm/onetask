import ssl
import urllib.request
import urllib.error

URL = "https://dav.jianguoyun.com/dav/"


def try_ctx(name, ctx):
    try:
        req = urllib.request.Request(URL, method="GET")
        with urllib.request.urlopen(req, timeout=15, context=ctx) as r:
            print(f"{name}: OK ({r.status})")
            return True
    except urllib.error.HTTPError as e:
        print(f"{name}: TLS OK, HTTP {e.code} (401=正常，未带密码)")
        return True
    except Exception as e:
        print(f"{name}: FAIL {e}")
        return False


try_ctx("系统默认证书", ssl.create_default_context())

try:
    import certifi
    try_ctx("certifi", ssl.create_default_context(cafile=certifi.where()))
except ImportError:
    print("certifi: 未安装")

win = ssl.create_default_context()
try:
    n = 0
    for store in ("ROOT", "CA"):
        for cert, enc, typ in ssl.enum_certificates(store):
            win.load_verify_locations(cadata=cert)
            n += 1
    print(f"Windows 证书存储: 导出 {n} 张")
    try_ctx("Windows证书存储", win)
except Exception as e:
    print(f"Windows 证书存储: FAIL {e}")
