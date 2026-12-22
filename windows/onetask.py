# -*- coding: utf-8 -*-
"""OneTask - 桌面浮窗待办工具（单任务制）

数据存放于坚果云 WebDAV 上的 tasks.json，与手机端共享同一份数据。
规则：最多只有一个待完成任务，完成前不允许创建新任务。
"""
import base64
import json
import os
import ssl
import threading
import tkinter as tk
import urllib.error
import urllib.request
from datetime import datetime

CONFIG_PATH = os.path.join(
    os.environ.get("APPDATA", os.path.expanduser("~")), "OneTask", "config.json"
)
DEFAULT_DAV_URL = "https://dav.jianguoyun.com/dav/onetask/tasks.json"
REFRESH_MS = 20000  # 自动刷新间隔，同步手机端的改动

EMPTY_DOC = {"version": 1, "current": None, "done": []}


def load_config():
    try:
        with open(CONFIG_PATH, "r", encoding="utf-8") as f:
            cfg = json.load(f)
        if cfg.get("url") and cfg.get("user") is not None and cfg.get("password"):
            return cfg
    except Exception:
        pass
    return {"url": DEFAULT_DAV_URL, "user": "", "password": ""}


def save_config(cfg):
    os.makedirs(os.path.dirname(CONFIG_PATH), exist_ok=True)
    with open(CONFIG_PATH, "w", encoding="utf-8") as f:
        json.dump(cfg, f, ensure_ascii=False, indent=2)


class DavClient:
    """极简 WebDAV 客户端，仅支持坚果云需要的 GET/PUT，标准库实现零依赖。"""

    def __init__(self, cfg):
        self.url = cfg["url"].rstrip("/")
        self.auth = base64.b64encode(
            f"{cfg['user']}:{cfg['password']}".encode("utf-8")
        ).decode("ascii")
        # 商店版 Python / 部分网络环境下系统证书库缺中间证书，优先用 certifi
        try:
            import certifi
            self.ctx = ssl.create_default_context(cafile=certifi.where())
        except Exception:
            self.ctx = ssl.create_default_context()

    def _request(self, method, data=None):
        req = urllib.request.Request(self.url, data=data, method=method)
        req.add_header("Authorization", "Basic " + self.auth)
        req.add_header("Content-Type", "application/json; charset=utf-8")
        return urllib.request.urlopen(req, timeout=15, context=self.ctx)

    def get(self):
        """返回 (doc, None) 或 (None, 错误字符串)；404 视为远端还没有文件。"""
        try:
            with self._request("GET") as resp:
                doc = json.loads(resp.read().decode("utf-8-sig"))
                if not isinstance(doc, dict) or "current" not in doc:
                    return dict(EMPTY_DOC), None
                return doc, None
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None, None  # 远端无文件
            return None, f"HTTP {e.code}"
        except Exception as e:
            return None, str(e)

    def put(self, doc):
        # UTF-8 带 BOM，便于记事本等编辑器正确识别中文
        data = ("\ufeff" + json.dumps(doc, ensure_ascii=False, indent=2)).encode("utf-8")
        try:
            with self._request("PUT", data) as resp:
                return None
        except Exception as e:
            return str(e)

    def ensure_remote(self):
        """远端不存在时创建初始文件；目录不存在时用 MKCOL 逐级建。"""
        doc, err = self.get()
        if err is None:
            return doc, None
        root = self.url.rsplit("/", 1)[0]
        try:
            req = urllib.request.Request(root, method="MKCOL")
            req.add_header("Authorization", "Basic " + self.auth)
            urllib.request.urlopen(req, timeout=15)
        except Exception:
            pass  # 目录已存在等情况忽略
        err = self.put(dict(EMPTY_DOC))
        if err:
            return None, err
        return dict(EMPTY_DOC), None


class App:
    def __init__(self, root):
        self.root = root
        self.cfg = load_config()
        self.dav = DavClient(self.cfg)
        self.doc = dict(EMPTY_DOC)
        self.drag_x = 0
        self.drag_y = 0
        self.net_busy = False
        self.view = None  # 当前视图: "settings" / "main"

        root.title("OneTask")
        root.overrideredirect(True)  # 无边框
        root.attributes("-topmost", True)  # 置顶
        root.configure(bg="#2b2b2b")
        W, H = 340, 110
        self._w, self._h = W, H
        root.geometry(f"{W}x{H}+{root.winfo_screenwidth() - W - 30}"
                      f"+{root.winfo_screenheight() - H - 120}")
        root.after(150, self._place_bottom_right)  # 映射完成后再次校正位置

        self.body = tk.Frame(root, bg="#2b2b2b")
        self.body.pack(fill="both", expand=True)

        # 任意位置可拖动浮窗
        for w in (root, self.body):
            w.bind("<Button-1>", self._drag_start)
            w.bind("<B1-Motion>", self._drag_move)

        self._build_settings_view()
        self._build_main_view()
        self._show_settings() if not self.cfg["user"] else self._show_main()

        self._refresh_async()
        root.after(REFRESH_MS, self._auto_refresh)

    # ---------- 拖动 ----------
    def _place_bottom_right(self):
        """窗口映射完成后按真实屏幕尺寸校正到右下角；未映射则稍后重试。"""
        try:
            if not self.root.winfo_ismapped():
                self.root.after(100, self._place_bottom_right)
                return
            w = self.root.winfo_width()
            h = self.root.winfo_height()
            if w <= 1:
                w = self._w
            if h <= 1:
                h = self._h
            sw = self.root.winfo_screenwidth()
            sh = self.root.winfo_screenheight()
            self.root.geometry(f"+{max(0, sw - w - 30)}+{max(0, sh - h - 120)}")
        except Exception:
            pass

    def _drag_start(self, e):
        if e.widget in (self.entry, self.done_btn, self.cancel_btn, self.gear):
            return
        self.drag_x, self.drag_y = e.x, e.y

    def _drag_move(self, e):
        self.root.geometry(f"+{e.x_root - self.drag_x}+{e.y_root - self.drag_y}")

    # ---------- 设置视图 ----------
    def _build_settings_view(self):
        self.settings = tk.Frame(self.body, bg="#2b2b2b")
        f = ("Microsoft YaHei UI", 10)
        tk.Label(self.settings, text="坚果云 WebDAV 设置", bg="#2b2b2b", fg="#bbbbbb",
                 font=f).pack(anchor="w", padx=8, pady=(6, 2))
        self.e_url, self.e_user, self.e_pass = {}, {}, {}
        rows = [("地址", "url"), ("账号", "user"), ("应用密码", "password")]
        for label, key in rows:
            row = tk.Frame(self.settings, bg="#2b2b2b")
            row.pack(fill="x", padx=8, pady=1)
            tk.Label(row, text=label, bg="#2b2b2b", fg="#dddddd", font=f,
                     width=8, anchor="e").pack(side="left")
            ent = tk.Entry(row, font=f, bg="#1e1e1e", fg="#eeeeee",
                           insertbackground="#ffffff", relief="flat")
            if key == "password":
                ent.configure(show="•")
            ent.pack(side="left", fill="x", expand=True, ipady=2)
            self._entry_set(ent, key)
        btns = tk.Frame(self.settings, bg="#2b2b2b")
        btns.pack(fill="x", padx=8, pady=6)
        tk.Button(btns, text="保存并连接", font=f, command=self._save_settings,
                  bg="#4a7dbc", fg="white", relief="flat", width=12
                  ).pack(side="right")
        tk.Button(btns, text="返回", font=f, command=self._show_main,
                  bg="#555555", fg="white", relief="flat", width=6
                  ).pack(side="right", padx=6)
        tk.Button(btns, text="退出程序", font=f, command=self.root.destroy,
                  bg="#8a4a4a", fg="white", relief="flat", width=8
                  ).pack(side="left")
        self.settings_status = tk.Label(self.settings, text="", bg="#2b2b2b",
                                        fg="#e8a15c", font=f, anchor="w")
        self.settings_status.pack(fill="x", padx=8)

    def _entry_set(self, ent, key):
        ent.insert(0, self.cfg.get(key, ""))
        self.e_url[key] = ent

    def _save_settings(self):
        cfg = {
            "url": self.e_url["url"].get().strip() or DEFAULT_DAV_URL,
            "user": self.e_url["user"].get().strip(),
            "password": self.e_url["password"].get().strip(),
        }
        if not cfg["user"]:
            self.settings_status.config(text="请填写坚果云账号")
            return
        if self.net_busy:
            return
        self.net_busy = True
        self.settings_status.config(text="连接中…（最长约 45 秒，界面可正常操作）")
        threading.Thread(target=self._save_worker, args=(cfg,), daemon=True).start()

    def _save_worker(self, cfg):
        try:
            dav = DavClient(cfg)
            doc, err = dav.ensure_remote()
            if err:
                self.root.after(0, lambda: self._save_done(None, err))
                return
            self.cfg = cfg
            self.dav = dav
            self.doc = doc
            save_config(cfg)
            self.root.after(0, lambda: self._save_done(doc, None))
        except Exception as e:
            self.root.after(0, lambda err=str(e): self._save_done(None, err))

    def _save_done(self, doc, err):
        self.net_busy = False
        if err:
            self.settings_status.config(text="连接失败: " + err)
            return
        self.settings_status.config(text="已连接 ✓")
        self.root.after(300, self._show_main)
        self._refresh_async()

    def _show_settings(self):
        self.view = "settings"
        self.main.pack_forget()
        self.settings.pack(fill="both", expand=True)
        self._resize(480, 250)

    # ---------- 主视图 ----------
    def _build_main_view(self):
        self.main = tk.Frame(self.body, bg="#2b2b2b")
        f = ("Microsoft YaHei UI", 11)
        fs = ("Microsoft YaHei UI", 9)

        self.task_label = tk.Label(self.main, text="", bg="#2b2b2b", fg="#f0f0f0",
                                   font=f, wraplength=250, justify="left", anchor="w")
        self.task_label.pack(side="left", fill="both", expand=True, padx=(12, 4),
                             pady=10)
        self.task_label.bind("<Button-1>", self._drag_start)
        self.task_label.bind("<B1-Motion>", self._drag_move)

        self.done_btn = tk.Button(self.main, text="✓", font=("Microsoft YaHei UI", 13, "bold"),
                                  command=self._finish_task, bg="#3d9c5a", fg="white",
                                  relief="flat", width=3, cursor="hand2")

        self.cancel_btn = tk.Button(self.main, text="✕", font=("Microsoft YaHei UI", 13, "bold"),
                                    command=self._cancel_task, bg="#b04a4a", fg="white",
                                    relief="flat", width=3, cursor="hand2")

        self.entry = tk.Entry(self.main, font=f, bg="#1e1e1e", fg="#eeeeee",
                              insertbackground="#ffffff", relief="flat")
        self.entry.pack(side="left", fill="both", expand=True, padx=(12, 4),
                        pady=10, ipady=4)
        self.entry.bind("<Return>", self._create_task)

        self.hint = tk.Label(self.main, text="", bg="#2b2b2b", fg="#e8a15c", font=fs)

        self.gear = tk.Label(self.main, text="⚙", bg="#2b2b2b", fg="#888888",
                             font=fs, cursor="hand2")
        self.gear.bind("<Button-1>", lambda e: self._show_settings())

        self.status = tk.Label(self.main, text="", bg="#2b2b2b", fg="#888888", font=fs)

    def _show_main(self):
        self.view = "main"
        self.settings.pack_forget()
        self._render()

    def _resize(self, w, h):
        x = self.root.winfo_x()
        y = self.root.winfo_y()
        self.root.geometry(f"{w}x{h}+{x}+{y}")

    # ---------- 渲染 ----------
    def _render(self, status=""):
        if self.view != "main":
            return  # 设置界面打开时不允许刷新回调重建主界面
        if not self.main.winfo_ismapped():
            self.main.pack(fill="both", expand=True)  # 确保主容器已装配
        cur = self.doc.get("current")
        for w in (self.task_label, self.done_btn, self.cancel_btn, self.entry,
                  self.hint, self.gear, self.status):
            w.pack_forget()
        if cur:
            self.task_label.config(text=cur.get("text", ""))
            self.task_label.pack(side="left", fill="both", expand=True,
                                 padx=(12, 4), pady=10)
            self.done_btn.pack(side="right", padx=(0, 10), pady=10)
            self.cancel_btn.pack(side="right", pady=10)
            self._resize(340, 110)
        else:
            self.entry.delete(0, "end")
            self.entry.insert(0, "")
            self.entry.pack(side="left", fill="both", expand=True,
                            padx=(12, 4), pady=10, ipady=4)
            self.gear.pack(side="right", padx=(0, 10), pady=10)
            self.hint.pack_forget()
            self._resize(340, 90)
        if status:
            self.status.config(text=status)
            self.status.pack(side="bottom", fill="x", padx=12, pady=(0, 4))
            self._resize(340, 118 if cur else 100)

    # ---------- 网络 ----------
    def _auto_refresh(self):
        self._refresh_async()
        self.root.after(REFRESH_MS, self._auto_refresh)

    def _refresh_async(self):
        if not self.cfg["user"]:
            return  # 未配置时不发起无意义的 401 请求
        if self.net_busy:
            return
        self.net_busy = True
        threading.Thread(target=self._refresh_worker, daemon=True).start()

    def _refresh_worker(self):
        doc, err = self.dav.get()
        if err is None and doc is not None:
            self.doc = doc
        elif err is None:  # 远端无文件
            err2 = self.dav.put(dict(EMPTY_DOC))
            if not err2:
                self.doc = dict(EMPTY_DOC)
        msg = "" if err is None else "同步失败: " + str(err)
        self.root.after(0, lambda: self._render(status=msg))
        self.net_busy = False

    def _create_task(self, _event=None):
        text = self.entry.get().strip()
        if not text:
            return
        if self.doc.get("current"):
            self._render(status="已有未完成任务，无法新建")
            return
        task = {"text": text, "created": datetime.now().strftime("%Y-%m-%d %H:%M")}
        self.doc["current"] = task
        self._render()
        threading.Thread(target=self._push_worker, daemon=True).start()

    def _finish_task(self):
        cur = self.doc.get("current")
        if not cur:
            return
        cur["finished"] = datetime.now().strftime("%Y-%m-%d %H:%M")
        cur["result"] = "done"
        self.doc.setdefault("done", []).append(cur)
        if len(self.doc["done"]) > 200:  # 存档上限，避免文件无限膨胀
            self.doc["done"] = self.doc["done"][-200:]
        self.doc["current"] = None
        self._render()
        threading.Thread(target=self._push_worker, daemon=True).start()

    def _cancel_task(self):
        cur = self.doc.get("current")
        if not cur:
            return
        cur["finished"] = datetime.now().strftime("%Y-%m-%d %H:%M")
        cur["result"] = "cancelled"
        self.doc.setdefault("done", []).append(cur)
        if len(self.doc["done"]) > 200:
            self.doc["done"] = self.doc["done"][-200:]
        self.doc["current"] = None
        self._render()
        threading.Thread(target=self._push_worker, daemon=True).start()

    def _push_worker(self):
        err = self.dav.put(self.doc)
        msg = "" if err is None else "上传失败: " + str(err)
        self.root.after(0, lambda: self._render(status=msg))


def main():
    root = tk.Tk()
    App(root)
    root.mainloop()


if __name__ == "__main__":
    main()
