"""
Reviews domain - REST API over the MongoDB "reviews" collection.
Interactive documentation: http://localhost:8000/docs
"""
import os

from fastapi import FastAPI
from pymongo import MongoClient

MONGO_URI = os.getenv("MONGO_URI", "mongodb://reviews_db:27017")

client = MongoClient(MONGO_URI, serverSelectionTimeoutMS=5000)
reviews = client["reviews"]["reviews"]          # database "reviews", collection "reviews"

app = FastAPI(
    title="Reviews API",
    description="Data products of the Reviews domain (MongoDB + FastAPI).",
    version="1.0.0",
)


@app.get("/health", tags=["service"])
def health():
    """Checks that the service can reach MongoDB."""
    client.admin.command("ping")
    return {"status": "ok"}


@app.get("/reviews", tags=["reviews"])
def list_reviews():
    """Returns all reviews."""
    return list(reviews.find({}, {"_id": 0}))