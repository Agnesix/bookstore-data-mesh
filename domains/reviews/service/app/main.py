"""
Reviews domain - REST API over the MongoDB "reviews" collection.

/reviews and /ratings are the domain's data products (contracts in
domains/reviews/products/); consumers never connect to MongoDB directly.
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
    """Checks that the service can reach MongoDB (used by the Docker healthcheck)."""
    client.admin.command("ping")
    return {"status": "ok"}


@app.get("/reviews", tags=["reviews"])
def list_reviews(isbn: str | None = None, min_rating: int | None = None):
    """Returns reviews, optionally only for one book (?isbn=...) and/or with a minimum rating (?min_rating=...).

    Without any filter it returns all reviews (about 7,500) at once - the platform reads the whole
    product this way. This docs page cannot display such a long answer, so here try it with an isbn,
    e.g. 972-13-4684-165-0.
    """
    query = {}
    if isbn:
        query["isbn"] = isbn
    if min_rating:
        query["rating"] = {"$gte": min_rating}
    return list(reviews.find(query, {"_id": 0}))   # _id (ObjectId) is not JSON


@app.get("/ratings", tags=["ratings"])
def book_ratings():
    """Average rating and number of reviews for every reviewed book."""
    # Aggregation pipeline = GROUP BY isbn ... ORDER BY isbn, computed in MongoDB
    pipeline = [
        {"$group": {
            "_id": "$isbn",
            "avg_rating": {"$avg": "$rating"},
            "review_count": {"$sum": 1},
        }},
        {"$project": {
            "_id": 0,
            "isbn": "$_id",
            "avg_rating": {"$round": ["$avg_rating", 2]},
            "review_count": 1,
        }},
        {"$sort": {"isbn": 1}},
    ]
    return list(reviews.aggregate(pipeline))
