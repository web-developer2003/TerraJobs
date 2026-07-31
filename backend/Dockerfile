# TerraJobs backend — Django ASGI (Daphne + Channels)
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1

WORKDIR /app

# curl for container healthchecks; wheels cover psycopg[binary] + Pillow.
RUN apt-get update && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/*

COPY requirements.txt .
RUN pip install --upgrade pip \
    && pip install -r requirements.txt \
    && pip install "psycopg[binary]>=3.1"

COPY . .

# Line-ending-safe, executable entrypoint.
RUN sed -i 's/\r$//' compose/start && chmod +x compose/start

EXPOSE 8000
CMD ["compose/start"]
