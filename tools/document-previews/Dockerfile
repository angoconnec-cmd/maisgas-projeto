FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends poppler-utils python3 python3-pil && rm -rf /var/lib/apt/lists/*
COPY render_document.py /app/render_document.py
USER 65534:65534
ENTRYPOINT ["/usr/bin/python3","-B","/app/render_document.py","/out"]
