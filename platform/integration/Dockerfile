FROM python:3.12-slim

WORKDIR /job

RUN pip install --no-cache-dir duckdb==1.4.4

RUN python -c "import duckdb; duckdb.sql('INSTALL postgres; INSTALL httpfs')"

COPY run.py build.sql ./

CMD ["python", "run.py"]
