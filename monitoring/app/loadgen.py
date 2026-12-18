"""loadgen: sends a steady mix of requests to shop-api (runs in its own container)."""
import os
import random
import threading
import time
import urllib.error
import urllib.request

TARGET = os.getenv("TARGET", "http://shop-api:8000")
WORKERS = int(os.getenv("WORKERS", "3"))    # parallel request loops
PAUSE = float(os.getenv("PAUSE", "0.3"))    # seconds each worker waits between requests


def one_request() -> None:
    r = random.random()
    if r < 0.5:
        method, path = "GET", "/api/products"
    elif r < 0.8:
        # IDs 21-22 do not exist, so a few requests return 404 (client errors).
        method, path = "GET", f"/api/products/{random.randint(1, 22)}"
    else:
        method, path = "POST", "/api/orders"
    data = b"" if method == "POST" else None
    req = urllib.request.Request(TARGET + path, method=method, data=data)
    try:
        with urllib.request.urlopen(req, timeout=5) as resp:
            resp.read()
    except urllib.error.HTTPError:
        pass  # 4xx/5xx answers are expected; the app counts them in its metrics
    except OSError as exc:
        print(f"request failed: {exc}", flush=True)  # e.g. app not up yet
        time.sleep(1)


def worker() -> None:
    while True:
        one_request()
        time.sleep(PAUSE)


if __name__ == "__main__":
    print(f"loadgen: {WORKERS} workers -> {TARGET}", flush=True)
    for _ in range(WORKERS):
        threading.Thread(target=worker, daemon=True).start()
    while True:
        time.sleep(3600)
