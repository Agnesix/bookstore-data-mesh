-- Flat columns only: nested tags and replies stay in the Reviews API
SELECT review_id, isbn, rating, title, author_nick, created_at,
       helpful_votes, verified_purchase, len(tags) AS tag_count, len(replies) AS reply_count
FROM reviews.reviews
