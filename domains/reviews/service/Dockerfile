# Reviews domain - FastAPI microservice

FROM python:3.12-slim

WORKDIR /app

# This layer is cached and rebuilt only
# when requirements.txt changes, not on every code change
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Application code
COPY app ./app

# The service listens on port 8000
EXPOSE 8000

# Start the web server
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
