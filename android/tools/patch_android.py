# -*- coding: utf-8 -*-
"""CI 用：把 native_template 中的原生文件覆盖到 flutter create 生成的 android/ 目录。"""
import shutil
import pathlib

root = pathlib.Path(__file__).resolve().parent.parent  # android/
src = root / "native_template" / "android"
dst = root / "android"

if not dst.exists():
    raise SystemExit("错误：android/ 不存在，请先运行 flutter create .")

count = 0
for p in src.rglob("*"):
    if p.is_file():
        rel = p.relative_to(src)
        target = dst / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(p, target)
        count += 1
print(f"patched {count} native files into android/")
