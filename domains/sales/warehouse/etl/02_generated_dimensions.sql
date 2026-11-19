-- =====================================================================
-- Domain: SALES | Data warehouse ETL, step 2: generated dimensions
-- ---------------------------------------------------------------------
-- Dimensions that do not depend on sales: calendar, clock, junk.
-- =====================================================================

-- ---------------------------------------------------------------------
-- dim_date: every day 1980-01-01 .. 2015-12-31 (covers all bills and
-- the holiday / school break reference data)
-- ---------------------------------------------------------------------
WITH days AS (
    SELECT d::date AS day
    FROM generate_series(date '1980-01-01', date '2015-12-31', interval '1 day') AS d
),
-- The source has both combined rows ("Good Friday/April Fool's Day") and
-- separate rows for the same date: split on "/" and keep distinct names.
holidays AS (
    SELECT holiday_date,
           string_agg(DISTINCT name, ' / ' ORDER BY name) AS holiday,
           bool_or(bank_holiday)                          AS bank_holiday
    FROM staging.holidays,
         unnest(string_to_array(holiday, '/')) AS name
    GROUP BY holiday_date
)
INSERT INTO dw.dim_date (calendar_date, year, month, month_no, day_of_week, day_of_week_no,
                         working_day, vacation, holiday, before_holiday_day)
SELECT d.day,
       extract(year FROM d.day),
       to_char(d.day, 'FMMonth'),          -- FM = no padding with spaces
       extract(month FROM d.day),
       to_char(d.day, 'FMDay'),
       extract(isodow FROM d.day),         -- 1 = Monday
       CASE WHEN extract(isodow FROM d.day) IN (6, 7) OR h.bank_holiday
            THEN 'day off' ELSE 'working day' END,
       coalesce(sb.break_type, 'non-holiday'),
       h.holiday,
       'tomorrow is ' || tomorrow.holiday
FROM days d
LEFT JOIN holidays h               ON h.holiday_date = d.day
LEFT JOIN holidays tomorrow        ON tomorrow.holiday_date = d.day + 1
LEFT JOIN staging.school_breaks sb ON d.day BETWEEN sb.start_date AND sb.end_date
ORDER BY d.day;

-- ---------------------------------------------------------------------
-- dim_time: 24 hours
-- ---------------------------------------------------------------------
INSERT INTO dw.dim_time (hour, time_of_day)
SELECT h,
       CASE WHEN h <= 8  THEN 'between 0 and 8'
            WHEN h <= 12 THEN 'between 9 and 12'
            WHEN h <= 15 THEN 'between 13 and 15'
            WHEN h <= 20 THEN 'between 16 and 20'
            ELSE              'between 21 and 23' END
FROM generate_series(0, 23) AS h;

-- ---------------------------------------------------------------------
-- dim_junk: every combination of checkout position and payment type
-- ---------------------------------------------------------------------
INSERT INTO dw.dim_junk (position, type_of_payment)
SELECT position, type_of_payment
FROM unnest(ARRAY['exit', 'info', 'island', 'left', 'main', 'right', 'wall', 'windows']) AS position
CROSS JOIN unnest(ARRAY['check', 'card', 'cash']) AS type_of_payment
ORDER BY 1, 2;
