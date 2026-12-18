"""shop-api: a small demo API that exposes Prometheus RED metrics."""
import asyncio
import os
import random
import time

from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import Response
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

# Behaviour knobs, set via environment variables in compose.yaml.
ERROR_RATE = float(os.getenv("ERROR_RATE", "0.02"))  # share of orders that fail with 500
SLOW_RATE = float(os.getenv("SLOW_RATE", "0.05"))    # share of requests that are slow

app = FastAPI(title="shop-api")

# --- RED metrics ---------------------------------------------------------
# Rate + Errors: one counter, split by method, route template and status code.
REQUESTS = Counter(
    "http_requests_total",
    "Total HTTP requests handled.",
    ["method", "route", "status"],
)
# Duration: a histogram, so Prometheus can compute percentiles (p50/p95/p99).
LATENCY = Histogram(
    "http_request_duration_seconds",
    "HTTP request latency in seconds.",
    ["method", "route"],
    buckets=(0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5, 5.0),
)

# Paths that are not "real" traffic and are left out of the RED metrics.
SKIP_PATHS = {"/metrics", "/healthz"}


@app.middleware("http")
async def record_metrics(request: Request, call_next):
    if request.url.path in SKIP_PATHS:
        return await call_next(request)
    start = time.perf_counter()
    status = 500  # used if the handler crashes without returning a response
    try:
        response = await call_next(request)
        status = response.status_code
        return response
    finally:
        # Use the route *template* (e.g. /api/products/{product_id}), not the raw
        # path, so every product ID does not create a new time series.
        route = request.scope.get("route")
        route_label = route.path if route else "unmatched"
        REQUESTS.labels(request.method, route_label, str(status)).inc()
        LATENCY.labels(request.method, route_label).observe(time.perf_counter() - start)


# --- Simulated work ------------------------------------------------------
async def simulate_work(low: float, high: float) -> None:
    """Sleep for a random time; a share of requests (SLOW_RATE) is much slower."""
    if random.random() < SLOW_RATE:
        await asyncio.sleep(random.uniform(0.3, 1.2))
    else:
        await asyncio.sleep(random.uniform(low, high))


PRODUCTS = [{"id": i, "name": f"product-{i}", "price": round(5 + i * 1.5, 2)} for i in range(1, 21)]


# --- Endpoints -----------------------------------------------------------
@app.get("/")
async def root():
    return {"service": "shop-api", "status": "ok"}


@app.get("/api/products")
async def list_products():
    await simulate_work(0.01, 0.05)
    return PRODUCTS


@app.get("/api/products/{product_id}")
async def get_product(product_id: int):
    await simulate_work(0.005, 0.02)
    if not 1 <= product_id <= len(PRODUCTS):
        raise HTTPException(status_code=404, detail="product not found")
    return PRODUCTS[product_id - 1]


@app.post("/api/orders", status_code=201)
async def create_order():
    await simulate_work(0.05, 0.15)
    if random.random() < ERROR_RATE:
        raise HTTPException(status_code=500, detail="payment backend failed")
    return {"order_id": random.randint(10000, 99999), "status": "created"}


@app.get("/healthz", include_in_schema=False)
async def healthz():
    return {"status": "ok"}


@app.get("/metrics", include_in_schema=False)
def metrics():
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)
