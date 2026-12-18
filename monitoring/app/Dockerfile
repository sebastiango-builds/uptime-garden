# Image for shop-api (FastAPI + Prometheus metrics).
FROM python:3.13-slim

# No .pyc files in the image; print logs immediately (no buffering).
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

# Install dependencies first, so this layer is cached when only main.py changes.
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY main.py loadgen.py ./

# Run as an unprivileged user, not root.
RUN useradd --create-home --uid 10001 appuser
USER appuser

EXPOSE 8000

# One uvicorn process: prometheus-client's default registry needs a single process.
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]
