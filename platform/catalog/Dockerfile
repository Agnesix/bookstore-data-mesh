FROM python:3.12-slim

WORKDIR /job

COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt

COPY load_catalog.py ./

CMD ["python", "load_catalog.py"]
