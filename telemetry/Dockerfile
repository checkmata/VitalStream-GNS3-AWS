FROM python:3.12-slim
WORKDIR /app
RUN pip install --no-cache-dir --only-binary=:all: 'werkzeug>=3.1.3,<4' 'gunicorn>=23,<27'
COPY model.py inference.py ./
COPY serve /usr/local/bin/serve
RUN chmod +x /usr/local/bin/serve
CMD ["serve"]
