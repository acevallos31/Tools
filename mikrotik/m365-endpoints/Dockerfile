FROM python:3.12-slim-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends dnsutils ca-certificates && rm -rf /var/lib/apt/lists/* \
    && groupadd -g 10001 m365 && useradd -u 10001 -g 10001 -m m365
WORKDIR /app
COPY generator.py dns_observer.py lab_sync.py worker.py service.py test_*.py /app/
COPY standalone/dns_fixture.py /app/standalone/dns_fixture.py
RUN mkdir /state && chown 10001:10001 /state
USER 10001:10001
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
CMD ["python","generator.py","--state","/state","--areas","Exchange"]
