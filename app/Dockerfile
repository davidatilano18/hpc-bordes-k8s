# Imagen del worker de detección de bordes: bordes:1.0
FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY worker.py merge.py ./
# Usuario sin privilegios; /data lo monta el Job desde el nodo de kind.
RUN useradd -u 1000 -m worker
USER 1000
ENTRYPOINT ["python", "/app/worker.py"]
