-- =====================================================================
-- Domain: SALES | Data warehouse (database "sales_dw")
-- ---------------------------------------------------------------------
-- The analytical system of the Sales domain: a star schema for the
-- "book sale" business process. It is filled by the ETL job from the
-- Sales operational system (BillMaster) and HR data (employees sheet).
--
--   schema "dw"  internal star schema (dimensions + facts)
--   schema "dp"  public interface (data products); views come later
--
-- Translated from the SQL Server version (bookstoreDW.sql) of the
-- "Book's Bookstore data warehouse" design.
-- =====================================================================

CREATE SCHEMA dw;
COMMENT ON SCHEMA dw IS 'Internal star schema of the Sales data warehouse.';

-- Must exist before 99_roles.sh grants read access to it.
CREATE SCHEMA dp;
COMMENT ON SCHEMA dp IS 'Data products of the Sales data warehouse (public interface).';

-- ---------------------------------------------------------------------
-- Dimensions generated before the ETL (calendar, clock, junk)
-- ---------------------------------------------------------------------

-- One row = one day.
CREATE TABLE dw.dim_date (
    date_key           integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    calendar_date      date        NOT NULL UNIQUE,
    year               smallint    NOT NULL,
    month              varchar(10) NOT NULL,
    month_no           smallint    NOT NULL,
    day_of_week        varchar(10) NOT NULL,
    day_of_week_no     smallint    NOT NULL,
    working_day        varchar(15) NOT NULL,
    vacation           varchar(20) NOT NULL,
    holiday            varchar(50),
    before_holiday_day varchar(62),
    CONSTRAINT chk_month CHECK (month IN ('January', 'February', 'March', 'April', 'May', 'June', 'July',
                                          'August', 'September', 'October', 'November', 'December')),
    CONSTRAINT chk_day_of_week CHECK (day_of_week IN ('Monday', 'Tuesday', 'Wednesday', 'Thursday',
                                                      'Friday', 'Saturday', 'Sunday')),
    CONSTRAINT chk_working_day CHECK (working_day IN ('day off', 'working day')),
    CONSTRAINT chk_vacation CHECK (vacation IN ('non-holiday', 'winter holiday', 'summer holiday'))
);
COMMENT ON TABLE dw.dim_date IS 'Dimension: calendar day with working days, school holidays and public holidays.';

-- One row = one hour of the day (independent of the date).
CREATE TABLE dw.dim_time (
    time_key    integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    hour        smallint    NOT NULL UNIQUE,
    time_of_day varchar(20) NOT NULL,
    CONSTRAINT chk_hour CHECK (hour BETWEEN 0 AND 23),
    CONSTRAINT chk_time_of_day CHECK (time_of_day IN ('between 0 and 8', 'between 9 and 12', 'between 13 and 15',
                                                      'between 16 and 20', 'between 21 and 23'))
);
COMMENT ON TABLE dw.dim_time IS 'Dimension: hour of the sale and part of the day.';

-- One row = one combination of checkout position and payment type.
CREATE TABLE dw.dim_junk (
    junk_key        integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    position        varchar(20) NOT NULL,
    type_of_payment varchar(10) NOT NULL,
    UNIQUE (position, type_of_payment),
    CONSTRAINT chk_position CHECK (position IN ('exit', 'info', 'island', 'left', 'main', 'right', 'wall', 'windows')),
    CONSTRAINT chk_type_of_payment CHECK (type_of_payment IN ('check', 'card', 'cash'))
);
COMMENT ON TABLE dw.dim_junk IS 'Junk dimension: checkout position in the shop and payment type.';

-- ---------------------------------------------------------------------
-- Dimensions filled by the ETL
-- ---------------------------------------------------------------------

-- One row = one title sold within one price category (not one copy).
CREATE TABLE dw.dim_book (
    book_key       integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    isbn           varchar(17) NOT NULL,
    title          varchar(30) NOT NULL,
    genre          varchar(15) NOT NULL,
    price_category varchar(15) NOT NULL,
    UNIQUE (isbn, price_category),
    CONSTRAINT chk_genre CHECK (genre IN ('encyclopedia', 'album', 'fantasy', 'other', 'informatics', 'magazine',
                                          'history', 'language', 'cooking', 'drama', 'poetry', 'thriller')),
    CONSTRAINT chk_price_category CHECK (price_category IN ('occasion', 'cheap', 'typical', 'expensive', 'absurd'))
);
COMMENT ON TABLE dw.dim_book IS 'Dimension: book title within a price category (isbn = business key).';

-- One row = one author.
CREATE TABLE dw.dim_author (
    author_key       integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    author_id        integer     NOT NULL UNIQUE,  -- business key from the operational system
    name_and_surname varchar(75) NOT NULL
);
COMMENT ON TABLE dw.dim_author IS 'Dimension: book author.';

-- One row = one bookstore.
CREATE TABLE dw.dim_bookstore (
    bookstore_key  integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    bookstore_id   integer     NOT NULL UNIQUE,    -- business key from the operational system
    bookstore_name varchar(25) NOT NULL,
    province       varchar(20),
    city           varchar(20),
    size_category  varchar(10),
    CONSTRAINT chk_size_category CHECK (size_category IN ('small', 'average', 'big'))
);
COMMENT ON TABLE dw.dim_bookstore IS 'Dimension: bookstore with its location and size (number of employees).';

-- One row = one seller in a given age category, education, position,
-- work experience and boss. Slowly changing dimension type 2: a change
-- adds a new row and the old one gets is_current = false.
CREATE TABLE dw.dim_seller (
    seller_key          integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    pin                 varchar(11) NOT NULL,      -- business key (not unique: SCD2 history)
    name_and_surname    varchar(50) NOT NULL,
    age_category        varchar(20),
    education           varchar(20),
    employment_position varchar(15),
    work_experience     varchar(30),
    is_current          boolean     NOT NULL DEFAULT true,
    boss_key            integer REFERENCES dw.dim_seller,
    bookstore_key       integer REFERENCES dw.dim_bookstore,
    CONSTRAINT chk_age_category CHECK (age_category IN ('between 15 and 17', 'between 18 and 21', 'between 22 and 29',
                                                        'between 30 and 49', 'between 50 and 64', 'more than 64')),
    CONSTRAINT chk_education CHECK (education IN ('vocational', 'incomplete secondary', 'secondary',
                                                  'incomplete higher', 'higher', 'doctorate')),
    CONSTRAINT chk_employment_position CHECK (employment_position IN ('seller', 'director')),
    CONSTRAINT chk_work_experience CHECK (work_experience IN ('up to one year', 'between one and five years',
                                                              'more than five years'))
);
COMMENT ON TABLE dw.dim_seller IS 'Dimension: seller with HR attributes (SCD2, is_current marks the current version).';

-- ---------------------------------------------------------------------
-- Facts
-- ---------------------------------------------------------------------

-- One row = one book title sold within one transaction (bill line).
CREATE TABLE dw.fact_book_sale (
    transaction_no   varchar(15)   NOT NULL,       -- degenerate dimension (bill number)
    book_key         integer       NOT NULL REFERENCES dw.dim_book,
    sale_date_key    integer       NOT NULL REFERENCES dw.dim_date,
    payment_date_key integer       NOT NULL REFERENCES dw.dim_date,
    time_key         integer       NOT NULL REFERENCES dw.dim_time,
    seller_key       integer       REFERENCES dw.dim_seller,
    junk_key         integer       NOT NULL REFERENCES dw.dim_junk,
    amount           integer       NOT NULL,       -- number of copies
    revenue          numeric(12,2) NOT NULL,       -- price * copies, paid by the customer
    -- A generated column cannot use another generated column, so both are computed from revenue.
    purchase_price   numeric(12,2) GENERATED ALWAYS AS (round(revenue / 1.07, 2)) STORED,
    profit           numeric(12,2) GENERATED ALWAYS AS (revenue - round(revenue / 1.07, 2)) STORED,
    PRIMARY KEY (transaction_no, book_key)
);
COMMENT ON TABLE dw.fact_book_sale IS 'Fact: sale of a book title in one transaction (revenue = purchase price + 7% margin).';
COMMENT ON COLUMN dw.fact_book_sale.purchase_price IS 'Price paid to the publisher: revenue / 1.07.';
COMMENT ON COLUMN dw.fact_book_sale.profit IS 'Bookstore margin: revenue - purchase_price.';

-- One row = one author of one book (many-to-many link as a factless fact).
CREATE TABLE dw.fact_authorship (
    author_key integer NOT NULL REFERENCES dw.dim_author,
    book_key   integer NOT NULL REFERENCES dw.dim_book,
    PRIMARY KEY (author_key, book_key)
);
COMMENT ON TABLE dw.fact_authorship IS 'Fact: being the author of a book (book-author link).';
