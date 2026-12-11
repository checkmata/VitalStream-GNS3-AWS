FROM python:3.12-slim
WORKDIR /app
COPY requirements-inference.txt ./
RUN pip install --no-cache-dir --only-binary=:all: --require-hashes -r requirements-inference.txt
COPY model.py inference.py ./
COPY serve /usr/local/bin/serve
RUN chmod +x /usr/local/bin/serve
USER 65534:65534
CMD ["serve"]
