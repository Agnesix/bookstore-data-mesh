-- =====================================================================
-- Domain: SALES | Data warehouse ETL, step 3: dimensions from sources
-- ---------------------------------------------------------------------
-- Sources: Sales operational system (staging.book, author, bill, ...),
-- Sellers (HR) domain (staging.employees, staging.bookstores),
-- reference data (staging.postal_codes).
-- =====================================================================

-- Bill lines with the price category - used by dim_book and the fact table.
CREATE VIEW staging.sale_lines AS
SELECT bs.fk_book                    AS isbn,
       bs.fk_bill                    AS bill_number,
       bs.price,
       bs.numberofcopies             AS copies,
       b.issuedate,
       b.paymentdate,
       b.place,
       b.payment,
       b.fk_salesperson              AS pin,
       CASE WHEN bs.price < 20  THEN 'occasion'
            WHEN bs.price < 50  THEN 'cheap'
            WHEN bs.price < 90  THEN 'typical'
            WHEN bs.price < 150 THEN 'expensive'
            ELSE                     'absurd' END AS price_category
FROM staging.booksale bs
JOIN staging.bill b ON b.billnumber = bs.fk_bill;

-- Reference date for "age" and "work experience": the day of the last
-- sale in the data (the data ends in 2015; today's date would make
-- every seller decades older than in the sales period).
CREATE TABLE staging.load_info AS
SELECT max(issuedate)::date AS reference_date FROM staging.bill;

-- ---------------------------------------------------------------------
-- dim_book: one row per title and price category actually sold
-- ---------------------------------------------------------------------
INSERT INTO dw.dim_book (isbn, title, genre, price_category)
SELECT DISTINCT bk.isbn, bk.title, bk.genre, sl.price_category
FROM staging.sale_lines sl
JOIN staging.book bk ON bk.isbn = sl.isbn
ORDER BY 1, 4;

-- ---------------------------------------------------------------------
-- dim_author
-- ---------------------------------------------------------------------
INSERT INTO dw.dim_author (author_id, name_and_surname)
SELECT idauthor, concat_ws(' ', name1, nullif(name2, ''), surname)
FROM staging.author
ORDER BY idauthor;

-- ---------------------------------------------------------------------
-- dim_bookstore: name from Sales, address from Sellers (HR),
-- province from postal codes, size from the number of current employees
-- ---------------------------------------------------------------------
INSERT INTO dw.dim_bookstore (bookstore_id, bookstore_name, province, city, size_category)
SELECT s.identificationnumber,
       s.name,
       pc.province,
       a.city,
       CASE WHEN e.employees <= 10 THEN 'small'
            WHEN e.employees <= 30 THEN 'average'
            ELSE                        'big' END
FROM staging.bookstore s
LEFT JOIN staging.bookstores a    ON a.bookstore_id = s.identificationnumber
LEFT JOIN staging.postal_codes pc ON pc.postal_code = a.postal_code
LEFT JOIN (SELECT bookstore_id, count(*) AS employees
           FROM staging.employees
           WHERE termination_date IS NULL
           GROUP BY bookstore_id) e ON e.bookstore_id = s.identificationnumber
ORDER BY s.identificationnumber;

-- ---------------------------------------------------------------------
-- dim_seller (SCD2 structure; one load = one current version per person)
-- ---------------------------------------------------------------------
INSERT INTO dw.dim_seller (pin, name_and_surname, age_category, education, employment_position,
                           work_experience, is_current, bookstore_key)
SELECT e.pin,
       e.name || ' ' || e.surname,
       CASE WHEN age < 18 THEN 'between 15 and 17'
            WHEN age < 22 THEN 'between 18 and 21'
            WHEN age < 30 THEN 'between 22 and 29'
            WHEN age < 50 THEN 'between 30 and 49'
            WHEN age < 65 THEN 'between 50 and 64'
            ELSE               'more than 64' END,
       -- HR values -> education categories of the warehouse design
       -- (vocational and incomplete higher exist in the design but no HR value maps to them)
       CASE e.education
            WHEN 'primary'    THEN 'incomplete secondary'
            WHEN 'secondary'  THEN 'secondary'
            WHEN 'technician' THEN 'secondary'
            WHEN 'BSc'        THEN 'higher'
            WHEN 'engineer'   THEN 'higher'
            WHEN 'MSc'        THEN 'higher'
            WHEN 'Phd'        THEN 'doctorate'
            WHEN 'profesor'   THEN 'doctorate'
       END,
       CASE e.position WHEN 'salesperson' THEN 'seller' ELSE e.position END,
       CASE WHEN experience < 1 THEN 'up to one year'
            WHEN experience <= 5 THEN 'between one and five years'
            ELSE                      'more than five years' END,
       true,
       b.bookstore_key
FROM staging.employees e
CROSS JOIN staging.load_info li
-- age and experience at the end of employment or at the reference date
CROSS JOIN LATERAL (
    SELECT extract(year FROM age(coalesce(e.termination_date, li.reference_date), e.date_of_birth))   AS age,
           extract(year FROM age(coalesce(e.termination_date, li.reference_date), e.employment_date)) AS experience
) calc
LEFT JOIN dw.dim_bookstore b ON b.bookstore_id = e.bookstore_id
ORDER BY e.bookstore_id, e.pin;

-- Boss = the current director of the seller's bookstore (directors have no boss).
UPDATE dw.dim_seller s
SET boss_key = d.seller_key
FROM dw.dim_seller d
JOIN staging.employees de ON de.pin = d.pin
WHERE d.employment_position = 'director'
  AND de.termination_date IS NULL
  AND d.bookstore_key = s.bookstore_key
  AND s.employment_position = 'seller';
