# Image of the jobs "integration" (run.py build) and "integration_publish" (run.py publish)
FROM python:3.12-slim

WORKDIR /job

RUN pip install --no-cache-dir duckdb==1.4.4 pyyaml==6.0.2

# Install DuckDB extensions at build time, so the job needs no internet at run time
RUN python -c "import duckdb; duckdb.sql('INSTALL postgres; INSTALL httpfs')"

COPY run.py ./

CMD ["python", "run.py"]
