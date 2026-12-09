/* =====================================================================
   CHINOOK MUSIC STORE - SQL ANALYSIS                         (v2.0)
   Database : chinook.db (SQLite)
   Period   : 2017-01-03 to 2020-12-30

   Project storyline: revenue has plateaued - where could growth come from?
     Q1. Revenue over time & markets   (WHERE and WHEN)
     Q2. Product / catalog performance (WHAT)
     Q3. Customer value & segmentation (WHO)
     Part 4. Analysis-ready datasets (star schema) for Python and other tools

   Conventions used throughout:
     - Revenue = invoice_line.unit_price * quantity (what customers paid),
       never track.unit_price (list price).
     - Years/months come from strftime() because SQLite stores dates as text.

   Tips for running in DBeaver:
     - Ctrl+Enter  : run the single statement your cursor is in
     - Statements are separated by a semicolon ;
     - Run the Q3 CREATE TEMP VIEW statements before the Q3 queries and Part 4.3
   ===================================================================== */


/* =====================================================================
   PART 0 - DATABASE EXPLORATION & VALIDATION
   Goal: confirm the data is complete and trustworthy BEFORE analysing it.
   ===================================================================== */

-- 0.1 Row counts: how big is each table?
SELECT 'customer'     AS table_name, COUNT(*) AS row_count FROM customer
UNION ALL SELECT 'invoice',      COUNT(*) FROM invoice
UNION ALL SELECT 'invoice_line', COUNT(*) FROM invoice_line
UNION ALL SELECT 'track',        COUNT(*) FROM track
UNION ALL SELECT 'album',        COUNT(*) FROM album
UNION ALL SELECT 'artist',       COUNT(*) FROM artist
UNION ALL SELECT 'genre',        COUNT(*) FROM genre;

-- 0.2 Time coverage and headline totals
SELECT MIN(invoice_date)          AS first_invoice,
       MAX(invoice_date)          AS last_invoice,
       COUNT(*)                   AS invoices,
       ROUND(SUM(total), 2)       AS total_revenue
FROM invoice;

-- 0.3 Data-quality checks (every "issues" value should be 0,
--     except 'tracks never sold', which is a business fact, not an error)
SELECT 'invoice total <> sum of its lines' AS check_name, COUNT(*) AS issues
FROM invoice i
JOIN (SELECT invoice_id, SUM(unit_price * quantity) AS line_total
      FROM invoice_line
      GROUP BY invoice_id) l ON l.invoice_id = i.invoice_id
WHERE ROUND(i.total - l.line_total, 2) <> 0
UNION ALL
SELECT 'invoice_line without a matching track', COUNT(*)
FROM invoice_line il
LEFT JOIN track t ON t.track_id = il.track_id
WHERE t.track_id IS NULL
UNION ALL
SELECT 'duplicate customer emails', COUNT(*)
FROM (SELECT email FROM customer GROUP BY email HAVING COUNT(*) > 1)
UNION ALL
SELECT 'invoices with NULL/blank billing country', COUNT(*)
FROM invoice
WHERE billing_country IS NULL OR TRIM(billing_country) = ''
UNION ALL
SELECT 'tracks never sold (business fact)', COUNT(*)
FROM track
WHERE track_id NOT IN (SELECT track_id FROM invoice_line)
UNION ALL
SELECT 'sale price <> catalog price (found: 3 lines, see note)', COUNT(*)
FROM invoice_line il
JOIN track t ON t.track_id = il.track_id
WHERE il.unit_price <> t.unit_price;

-- NOTE on the last check: 3 sold tracks have a catalog price of $1.99 but were sold
-- at $0.99. Invoice totals still match their lines, so revenue is unaffected.
-- RULE FOR THIS PROJECT: always compute revenue from invoice_line.unit_price * quantity
-- (what the customer actually paid), never from track.unit_price (list price).


/* =====================================================================
   Q1 - HOW HAS REVENUE PERFORMED OVER TIME, AND WHICH MARKETS DRIVE
        OR HOLD BACK GROWTH?
   ===================================================================== */

-- Q1.1 Headline KPIs for the whole period
SELECT ROUND(SUM(i.total), 2)                                  AS total_revenue,
       COUNT(*)                                                AS orders,
       COUNT(DISTINCT i.customer_id)                           AS customers,
       ROUND(AVG(i.total), 2)                                  AS avg_order_value,
       ROUND(SUM(i.total) * 1.0 / COUNT(DISTINCT i.customer_id), 2) AS revenue_per_customer,
       (SELECT SUM(quantity) FROM invoice_line)                AS units_sold
FROM invoice i;

-- Q1.2 Yearly performance with year-over-year growth
--      Technique: CTE + LAG() window function
WITH yearly AS (
    SELECT strftime('%Y', invoice_date)  AS year,
           ROUND(SUM(total), 2)          AS revenue,
           COUNT(*)                      AS orders,
           COUNT(DISTINCT customer_id)   AS active_customers,
           ROUND(AVG(total), 2)          AS avg_order_value
    FROM invoice
    GROUP BY 1
)
SELECT year, revenue, orders, active_customers, avg_order_value,
       LAG(revenue) OVER (ORDER BY year) AS prior_year_revenue,
       ROUND((revenue - LAG(revenue) OVER (ORDER BY year)) * 100.0
             / LAG(revenue) OVER (ORDER BY year), 1) AS yoy_growth_pct
FROM yearly
ORDER BY year;

-- Q1.3 Monthly trend with 3-month moving average and cumulative revenue
--      Technique: window frames (ROWS BETWEEN ...) and running totals
--      Note: the first two months average over fewer than 3 months.
WITH monthly AS (
    SELECT strftime('%Y-%m', invoice_date) AS year_month,
           ROUND(SUM(total), 2)            AS revenue,
           COUNT(*)                        AS orders
    FROM invoice
    GROUP BY 1
)
SELECT year_month, revenue, orders,
       ROUND(AVG(revenue) OVER (ORDER BY year_month
             ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 2) AS rev_3m_moving_avg,
       ROUND(SUM(revenue) OVER (ORDER BY year_month), 2)   AS cumulative_revenue
FROM monthly
ORDER BY year_month;

-- Q1.4 Seasonality: average revenue for each calendar month across the 4 years
WITH monthly AS (
    SELECT strftime('%Y', invoice_date) AS year,
           strftime('%m', invoice_date) AS month_num,
           SUM(total)                   AS revenue
    FROM invoice
    GROUP BY 1, 2
)
SELECT month_num,
       ROUND(AVG(revenue), 2) AS avg_monthly_revenue,
       ROUND(MIN(revenue), 2) AS min_revenue,
       ROUND(MAX(revenue), 2) AS max_revenue
FROM monthly
GROUP BY month_num
ORDER BY month_num;

-- Q1.5 Country performance: rank, share of total, cumulative share
--      Technique: RANK(), SUM() OVER () for % of total, running cumulative %
WITH country_sales AS (
    SELECT billing_country              AS country,
           COUNT(DISTINCT customer_id)  AS customers,
           COUNT(*)                     AS orders,
           SUM(total)                   AS revenue
    FROM invoice
    GROUP BY billing_country
)
SELECT RANK() OVER (ORDER BY revenue DESC)                         AS revenue_rank,
       country, customers, orders,
       ROUND(revenue, 2)                                           AS revenue,
       ROUND(revenue * 100.0 / SUM(revenue) OVER (), 1)            AS pct_of_total,
       ROUND(SUM(revenue) OVER (ORDER BY revenue DESC
             ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
             * 100.0 / SUM(revenue) OVER (), 1)                    AS cumulative_pct,
       ROUND(revenue / customers, 2)                               AS revenue_per_customer
FROM country_sales
ORDER BY revenue DESC;

-- Q1.6 Country revenue by year (pivot) + market tier
--      Technique: conditional aggregation (SUM + CASE WHEN) to pivot rows into
--      columns, then CASE WHEN again to create a business grouping.
--      Tier thresholds are an analyst's choice - we'll justify them in the notebook.
WITH country_year AS (
    SELECT billing_country              AS country,
           strftime('%Y', invoice_date) AS year,
           SUM(total)                   AS revenue
    FROM invoice
    GROUP BY 1, 2
),
pivoted AS (
    SELECT country,
           ROUND(SUM(CASE WHEN year = '2017' THEN revenue ELSE 0 END), 2) AS rev_2017,
           ROUND(SUM(CASE WHEN year = '2018' THEN revenue ELSE 0 END), 2) AS rev_2018,
           ROUND(SUM(CASE WHEN year = '2019' THEN revenue ELSE 0 END), 2) AS rev_2019,
           ROUND(SUM(CASE WHEN year = '2020' THEN revenue ELSE 0 END), 2) AS rev_2020,
           ROUND(SUM(revenue), 2)                                         AS total_revenue
    FROM country_year
    GROUP BY country
)
SELECT country, rev_2017, rev_2018, rev_2019, rev_2020, total_revenue,
       CASE WHEN total_revenue >= 300 THEN 'Core market (>= $300)'
            WHEN total_revenue >= 150 THEN 'Mid market ($150-$300)'
            ELSE 'Long tail (< $150)' END AS market_tier
FROM pivoted
ORDER BY total_revenue DESC;

-- Q1.7 Quarterly revenue with same-quarter-last-year comparison
--      Technique: CASE WHEN to derive the quarter (SQLite has no quarter function)
--      and LAG(revenue, 4) to look back exactly 4 quarters = same quarter last year.
WITH quarterly AS (
    SELECT strftime('%Y', invoice_date) AS year,
           CASE WHEN CAST(strftime('%m', invoice_date) AS INTEGER) <= 3  THEN 'Q1'
                WHEN CAST(strftime('%m', invoice_date) AS INTEGER) <= 6  THEN 'Q2'
                WHEN CAST(strftime('%m', invoice_date) AS INTEGER) <= 9  THEN 'Q3'
                ELSE 'Q4' END                  AS quarter,
           SUM(total)                          AS revenue,
           COUNT(*)                            AS orders
    FROM invoice
    GROUP BY 1, 2
)
SELECT year, quarter,
       ROUND(revenue, 2)                                         AS revenue,
       orders,
       ROUND(LAG(revenue, 4) OVER (ORDER BY year, quarter), 2)   AS same_quarter_prior_year,
       ROUND((revenue - LAG(revenue, 4) OVER (ORDER BY year, quarter)) * 100.0
             / LAG(revenue, 4) OVER (ORDER BY year, quarter), 1) AS yoy_growth_pct
FROM quarterly
ORDER BY year, quarter;


/* =====================================================================
   Q2 - WHICH PRODUCTS (GENRES, ARTISTS, TRACKS) GENERATE REVENUE, AND
        HOW WELL IS THE CATALOG BEING MONETIZED?
   Revenue rule: always invoice_line.unit_price * quantity (what customers paid).
   ===================================================================== */

-- Q2.1 Genre performance: revenue, share, catalog size and how much of it sells
--      Technique: LEFT JOINs from genre so genres with ZERO sales still appear,
--      COALESCE to turn NULL into 0, RANK() and cumulative share.
WITH catalog AS (
    SELECT genre_id, COUNT(*) AS tracks_in_catalog
    FROM track
    GROUP BY genre_id
),
sales AS (
    SELECT t.genre_id,
           SUM(il.unit_price * il.quantity)  AS revenue,
           SUM(il.quantity)                  AS units,
           COUNT(DISTINCT il.track_id)       AS tracks_sold
    FROM invoice_line il
    JOIN track t ON t.track_id = il.track_id
    GROUP BY t.genre_id
),
genre_perf AS (
    SELECT g.name AS genre,
           COALESCE(c.tracks_in_catalog, 0) AS tracks_in_catalog,
           COALESCE(s.tracks_sold, 0)       AS tracks_sold,
           COALESCE(s.units, 0)             AS units,
           COALESCE(s.revenue, 0)           AS revenue
    FROM genre g
    LEFT JOIN catalog c ON c.genre_id = g.genre_id
    LEFT JOIN sales   s ON s.genre_id = g.genre_id
)
SELECT RANK() OVER (ORDER BY revenue DESC)                              AS revenue_rank,
       genre, tracks_in_catalog, tracks_sold,
       ROUND(tracks_sold * 100.0 / NULLIF(tracks_in_catalog, 0), 1)     AS pct_catalog_sold,
       units,
       ROUND(revenue, 2)                                                AS revenue,
       ROUND(revenue * 100.0 / SUM(revenue) OVER (), 1)                 AS pct_of_total,
       ROUND(SUM(revenue) OVER (ORDER BY revenue DESC, genre
             ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
             * 100.0 / SUM(revenue) OVER (), 1)                         AS cumulative_pct
FROM genre_perf
ORDER BY revenue DESC, genre;

-- Q2.2 Top 15 artists by revenue
--      Path: invoice_line -> track -> album -> artist
WITH artist_sales AS (
    SELECT ar.artist_id, ar.name AS artist,
           SUM(il.unit_price * il.quantity) AS revenue,
           SUM(il.quantity)                 AS units,
           COUNT(DISTINCT il.track_id)      AS tracks_sold,
           COUNT(DISTINCT t.album_id)       AS albums_sold
    FROM invoice_line il
    JOIN track  t  ON t.track_id  = il.track_id
    JOIN album  al ON al.album_id = t.album_id
    JOIN artist ar ON ar.artist_id = al.artist_id
    GROUP BY ar.artist_id, ar.name
),
ranked AS (
    SELECT *,
           RANK() OVER (ORDER BY revenue DESC)                          AS revenue_rank,
           ROUND(revenue * 100.0 / SUM(revenue) OVER (), 1)             AS pct_of_total,
           ROUND(SUM(revenue) OVER (ORDER BY revenue DESC, artist
                 ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
                 * 100.0 / SUM(revenue) OVER (), 1)                     AS cumulative_pct
    FROM artist_sales
)
SELECT revenue_rank, artist, tracks_sold, albums_sold, units,
       ROUND(revenue, 2) AS revenue, pct_of_total, cumulative_pct
FROM ranked
WHERE revenue_rank <= 15
ORDER BY revenue_rank, artist;

-- Q2.3 Artist concentration: how many artists does it take to reach 50% / 80% of revenue?
--      Note: the artist table has 275 rows, but only 204 artists have at least one track,
--      so "share of artists that sold" must use 204 as the denominator, not 275.
--      Technique: running cumulative % + MIN(CASE WHEN ...) to find the crossing point.
WITH artist_sales AS (
    SELECT ar.artist_id, ar.name AS artist,
           SUM(il.unit_price * il.quantity) AS revenue
    FROM invoice_line il
    JOIN track  t  ON t.track_id  = il.track_id
    JOIN album  al ON al.album_id = t.album_id
    JOIN artist ar ON ar.artist_id = al.artist_id
    GROUP BY ar.artist_id, ar.name
),
cum AS (
    SELECT artist,
           ROW_NUMBER() OVER (ORDER BY revenue DESC, artist) AS artist_n,
           SUM(revenue) OVER (ORDER BY revenue DESC, artist
               ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) * 100.0
               / SUM(revenue) OVER ()                         AS cum_pct
    FROM artist_sales
)
SELECT (SELECT COUNT(*) FROM artist)                  AS rows_in_artist_table,
       (SELECT COUNT(DISTINCT al.artist_id)
          FROM track t JOIN album al ON al.album_id = t.album_id) AS artists_with_tracks,
       COUNT(*)                                       AS artists_with_sales,
       MIN(CASE WHEN cum_pct >= 50 THEN artist_n END) AS artists_for_50pct_revenue,
       MIN(CASE WHEN cum_pct >= 80 THEN artist_n END) AS artists_for_80pct_revenue
FROM cum;

-- Q2.4 Catalog utilization: how much of the catalog has ever sold?
SELECT (SELECT COUNT(*) FROM track)                                                 AS tracks_in_catalog,
       (SELECT COUNT(DISTINCT track_id) FROM invoice_line)                          AS tracks_sold,
       (SELECT COUNT(*) FROM track
         WHERE track_id NOT IN (SELECT track_id FROM invoice_line))                 AS tracks_never_sold,
       ROUND((SELECT COUNT(DISTINCT track_id) FROM invoice_line) * 100.0
             / (SELECT COUNT(*) FROM track), 1)                                     AS pct_catalog_sold,
       (SELECT COUNT(*) FROM genre)                                                 AS genres_total,
       (SELECT COUNT(DISTINCT t.genre_id) FROM invoice_line il
         JOIN track t ON t.track_id = il.track_id)                                  AS genres_with_sales;

-- Q2.5 Genre trend by year for the top 6 genres: share of yearly revenue + YoY growth
--      Technique: SUM() OVER (PARTITION BY year) for share, LAG() OVER (PARTITION BY genre)
--      for growth. PARTITION BY restarts the window for each year / each genre.
WITH genre_year AS (
    SELECT strftime('%Y', i.invoice_date) AS year,
           g.name                         AS genre,
           SUM(il.unit_price * il.quantity) AS revenue
    FROM invoice_line il
    JOIN invoice i ON i.invoice_id = il.invoice_id
    JOIN track   t ON t.track_id   = il.track_id
    JOIN genre   g ON g.genre_id   = t.genre_id
    GROUP BY 1, 2
),
with_metrics AS (
    SELECT year, genre, revenue,
           revenue * 100.0 / SUM(revenue) OVER (PARTITION BY year) AS pct_of_year,
           LAG(revenue) OVER (PARTITION BY genre ORDER BY year)    AS prior_year_revenue
    FROM genre_year
),
top_genres AS (
    SELECT genre FROM genre_year GROUP BY genre ORDER BY SUM(revenue) DESC LIMIT 6
)
SELECT year, genre,
       ROUND(revenue, 2)     AS revenue,
       ROUND(pct_of_year, 1) AS pct_of_year,
       ROUND((revenue - prior_year_revenue) * 100.0 / prior_year_revenue, 1) AS yoy_growth_pct
FROM with_metrics
WHERE genre IN (SELECT genre FROM top_genres)
ORDER BY genre, year;

-- Q2.6 Top 3 genres in each country (with share of that country's revenue)
--      Technique: ROW_NUMBER() OVER (PARTITION BY country ...) = "top N per group".
--      Caution: most countries have only 1-5 customers, so read this as directional.
WITH country_genre AS (
    SELECT i.billing_country AS country, g.name AS genre,
           SUM(il.unit_price * il.quantity) AS revenue
    FROM invoice_line il
    JOIN invoice i ON i.invoice_id = il.invoice_id
    JOIN track   t ON t.track_id   = il.track_id
    JOIN genre   g ON g.genre_id   = t.genre_id
    GROUP BY 1, 2
),
ranked AS (
    SELECT country, genre, revenue,
           ROW_NUMBER() OVER (PARTITION BY country ORDER BY revenue DESC, genre) AS genre_rank,
           SUM(revenue)  OVER (PARTITION BY country)                              AS country_revenue
    FROM country_genre
)
SELECT country, genre_rank, genre,
       ROUND(revenue, 2)                          AS revenue,
       ROUND(revenue * 100.0 / country_revenue, 1) AS pct_of_country_revenue
FROM ranked
WHERE genre_rank <= 3
ORDER BY country_revenue DESC, country, genre_rank;

-- Q2.7 Top 10 tracks by units sold
--      Note: track-level sales are tiny (most tracks sold 1-3 times), so ties are common.
SELECT t.name AS track, ar.name AS artist, g.name AS genre,
       SUM(il.quantity)                       AS units,
       ROUND(SUM(il.unit_price * il.quantity), 2) AS revenue
FROM invoice_line il
JOIN track  t  ON t.track_id  = il.track_id
JOIN album  al ON al.album_id = t.album_id
JOIN artist ar ON ar.artist_id = al.artist_id
JOIN genre  g  ON g.genre_id  = t.genre_id
GROUP BY t.track_id, t.name, ar.name, g.name
ORDER BY units DESC, track
LIMIT 10;


/* =====================================================================
   Q3 - WHO ARE OUR CUSTOMERS, AND HOW DO HIGH-VALUE CUSTOMERS DIFFER
        FROM THE REST?

   Approach (RFM-style, adapted to this data):
     - Value      : lifetime spend, tiered with CUME_DIST (High = top 20%,
                    Low = bottom 20%, Mid = the rest). CUME_DIST gives tied
                    customers the SAME tier; NTILE would split ties arbitrarily
                    and most customers here have near-identical order counts.
     - Engagement : "overdue ratio" = days since last purchase divided by the
                    customer's OWN average days between purchases.
                    Customers here buy about every 140 days, so a fixed "inactive
                    after X days" rule would mislabel people.
                      <= 1.0 On track | 1.0 - 2.0 Slowing | > 2.0 Overdue
   These thresholds are provisional analyst choices (to be sensitivity-tested in Python).

   Snapshot date = the last invoice date in the data (2020-12-30), so "recency"
   is measured as of the end of the dataset, not today's date.

   Two TEMP VIEWS are created below. A temp view is a saved query that lives only
   in your current session; it does NOT change chinook.db. Run both CREATE
   statements first (Ctrl+Enter on each), then the queries that follow.
   ===================================================================== */

DROP VIEW IF EXISTS temp.v_customer_metrics;
DROP VIEW IF EXISTS temp.v_customer_segments;

-- Q3.0a Customer-level metrics (one row per customer)
CREATE TEMP VIEW v_customer_metrics AS
WITH snapshot AS (
    SELECT MAX(invoice_date) AS snapshot_date FROM invoice
),
order_stats AS (
    SELECT customer_id,
           COUNT(*)              AS orders,
           ROUND(SUM(total), 2)  AS total_spend,
           MIN(invoice_date)     AS first_purchase,
           MAX(invoice_date)     AS last_purchase
    FROM invoice
    GROUP BY customer_id
),
item_stats AS (
    -- Aggregated separately from invoice-level data to avoid multiplying rows
    SELECT i.customer_id,
           SUM(il.quantity)             AS units,
           COUNT(DISTINCT t.genre_id)   AS genres_bought,
           COUNT(DISTINCT al.artist_id) AS artists_bought
    FROM invoice i
    JOIN invoice_line il ON il.invoice_id = i.invoice_id
    JOIN track t         ON t.track_id    = il.track_id
    JOIN album al        ON al.album_id   = t.album_id
    GROUP BY i.customer_id
)
SELECT c.customer_id,
       c.first_name || ' ' || c.last_name                          AS customer_name,
       c.country, c.city,
       o.orders, it.units, o.total_spend,
       ROUND(o.total_spend / o.orders, 2)                          AS avg_order_value,
       date(o.first_purchase)                                      AS first_purchase_date,
       date(o.last_purchase)                                       AS last_purchase_date,
       CAST(julianday(s.snapshot_date) - julianday(o.last_purchase) AS INTEGER) AS recency_days,
       ROUND((julianday(o.last_purchase) - julianday(o.first_purchase))
             / NULLIF(o.orders - 1, 0), 1)                         AS avg_days_between_orders,
       it.genres_bought, it.artists_bought
FROM customer c
JOIN order_stats o  ON o.customer_id  = c.customer_id
JOIN item_stats  it ON it.customer_id = c.customer_id
CROSS JOIN snapshot s;

-- Q3.0b Add value tier, engagement status and segment
CREATE TEMP VIEW v_customer_segments AS
WITH scored AS (
    SELECT m.*,
           ROUND(m.recency_days * 1.0 / m.avg_days_between_orders, 2) AS overdue_ratio,
           CUME_DIST() OVER (ORDER BY m.total_spend)                  AS spend_cume_dist
    FROM v_customer_metrics m
),
tiered AS (
    SELECT *,
           CASE WHEN spend_cume_dist > 0.8  THEN 'High'
                WHEN spend_cume_dist <= 0.2 THEN 'Low'
                ELSE 'Mid' END                          AS value_tier,
           CASE WHEN overdue_ratio <= 1 THEN 'On track'
                WHEN overdue_ratio <= 2 THEN 'Slowing'
                ELSE 'Overdue' END                      AS engagement_status
    FROM scored
)
SELECT *,
       CASE WHEN engagement_status = 'Overdue' THEN 'At Risk'
            WHEN engagement_status = 'Slowing' THEN 'Slowing'
            WHEN value_tier = 'High'           THEN 'Champions'
            WHEN value_tier = 'Mid'            THEN 'Steady Core'
            ELSE 'Low-Value Active' END                 AS segment
FROM tiered;

-- Q3.1 Segment summary: size, revenue share and behavior of each segment
--      Technique: SUM(COUNT(*)) OVER () = a window function over an aggregate
SELECT segment,
       COUNT(*)                                                       AS customers,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 1)             AS pct_customers,
       ROUND(SUM(total_spend), 2)                                     AS lifetime_revenue,
       ROUND(SUM(total_spend) * 100.0 / SUM(SUM(total_spend)) OVER (), 1) AS pct_revenue,
       ROUND(AVG(total_spend), 2)                                     AS avg_spend,
       ROUND(AVG(orders), 1)                                          AS avg_orders,
       ROUND(AVG(recency_days), 0)                                    AS avg_recency_days,
       ROUND(AVG(genres_bought), 1)                                   AS avg_genres_bought
FROM v_customer_segments
GROUP BY segment
ORDER BY lifetime_revenue DESC;

-- Q3.2 Value concentration by customer decile (is revenue concentrated in a few customers?)
--      NTILE(10) is fine here: we only need ordered buckets of similar size.
WITH ranked AS (
    SELECT customer_id, total_spend,
           NTILE(10) OVER (ORDER BY total_spend DESC, customer_id) AS decile
    FROM v_customer_metrics
)
SELECT decile,
       COUNT(*)                                                         AS customers,
       ROUND(SUM(total_spend), 2)                                       AS revenue,
       ROUND(SUM(total_spend) * 100.0 / SUM(SUM(total_spend)) OVER (), 1) AS pct_of_revenue,
       ROUND(SUM(SUM(total_spend)) OVER (ORDER BY decile) * 100.0
             / SUM(SUM(total_spend)) OVER (), 1)                        AS cumulative_pct
FROM ranked
GROUP BY decile
ORDER BY decile;

-- Q3.3 Customers to watch: High/Mid-value customers who are Slowing or Overdue
SELECT customer_id, customer_name, country, value_tier, segment,
       total_spend, orders, last_purchase_date, recency_days,
       avg_days_between_orders, overdue_ratio
FROM v_customer_segments
WHERE engagement_status IN ('Overdue', 'Slowing')
  AND value_tier IN ('High', 'Mid')
ORDER BY overdue_ratio DESC, total_spend DESC;

-- Q3.4 Revenue exposure: how much lifetime revenue sits with Slowing / Overdue customers?
SELECT engagement_status,
       COUNT(*)                                                           AS customers,
       ROUND(SUM(total_spend), 2)                                         AS lifetime_revenue,
       ROUND(SUM(total_spend) * 100.0 / SUM(SUM(total_spend)) OVER (), 1) AS pct_of_revenue
FROM v_customer_segments
GROUP BY engagement_status
ORDER BY CASE engagement_status WHEN 'On track' THEN 1 WHEN 'Slowing' THEN 2 ELSE 3 END;

-- Q3.5 Where do the customers live? Segment mix by country (countries with 3+ customers)
SELECT country,
       COUNT(*)                                                      AS customers,
       ROUND(SUM(total_spend), 2)                                    AS lifetime_revenue,
       SUM(CASE WHEN segment = 'Champions' THEN 1 ELSE 0 END)       AS champions,
       SUM(CASE WHEN value_tier = 'High'   THEN 1 ELSE 0 END)       AS high_value_customers,
       SUM(CASE WHEN engagement_status IN ('Slowing', 'Overdue') THEN 1 ELSE 0 END) AS slowing_or_overdue
FROM v_customer_segments
GROUP BY country
HAVING COUNT(*) >= 3
ORDER BY lifetime_revenue DESC;

-- Q3.6 What do High-value customers buy vs. everyone else? Top 5 genres per value tier
WITH tier_genre AS (
    SELECT s.value_tier, g.name AS genre,
           SUM(il.unit_price * il.quantity) AS revenue
    FROM v_customer_segments s
    JOIN invoice i       ON i.customer_id = s.customer_id
    JOIN invoice_line il ON il.invoice_id = i.invoice_id
    JOIN track t         ON t.track_id    = il.track_id
    JOIN genre g         ON g.genre_id    = t.genre_id
    GROUP BY s.value_tier, g.name
),
ranked AS (
    SELECT value_tier, genre, revenue,
           ROUND(revenue * 100.0 / SUM(revenue) OVER (PARTITION BY value_tier), 1) AS pct_of_tier,
           ROW_NUMBER() OVER (PARTITION BY value_tier ORDER BY revenue DESC, genre) AS genre_rank
    FROM tier_genre
)
SELECT value_tier, genre_rank, genre, ROUND(revenue, 2) AS revenue, pct_of_tier
FROM ranked
WHERE genre_rank <= 5
ORDER BY CASE value_tier WHEN 'High' THEN 1 WHEN 'Mid' THEN 2 ELSE 3 END, genre_rank;


/* =====================================================================
   PART 4 - ANALYSIS-READY DATASETS (STAR SCHEMA)

   Design: a small STAR SCHEMA = one fact table (events/transactions) surrounded
   by dimension tables (descriptive attributes). Reporting and BI tools work well with this shape.

       dim_date  --\
       dim_customer --+--> fact_sales  (one row per invoice line = one track purchased)
       dim_track  --/

   How the tables relate:
       fact_sales[invoice_date] -> dim_date[date]
       fact_sales[customer_id]  -> dim_customer[customer_id]
       fact_sales[track_id]     -> dim_track[track_id]

   Privacy: emails, phone numbers, fax numbers and street addresses are NOT exported.
   Customer names are kept because Chinook is a public, fictional sample dataset.

   Run the Q3 temp views (Q3.0a, Q3.0b) before 4.3.
   In DBeaver: run the query -> in the results panel choose Export data -> CSV.
   ===================================================================== */

-- 4.1 dim_date : one row per calendar day, 2017-01-01 to 2020-12-31
--     Technique: recursive CTE generates a continuous calendar (no gaps).
WITH RECURSIVE days(date_value) AS (
    SELECT date('2017-01-01')
    UNION ALL
    SELECT date(date_value, '+1 day') FROM days WHERE date_value < '2020-12-31'
),
parts AS (
    SELECT date_value,
           CAST(strftime('%Y', date_value) AS INTEGER) AS year,
           CAST(strftime('%m', date_value) AS INTEGER) AS month_num
    FROM days
)
SELECT date_value                                          AS date,
       year,
       'Q' || ((month_num - 1) / 3 + 1)                    AS quarter,
       month_num,
       substr('JanFebMarAprMayJunJulAugSepOctNovDec', (month_num - 1) * 3 + 1, 3) AS month_name,
       strftime('%Y-%m', date_value)                       AS year_month
FROM parts
ORDER BY date_value;

-- 4.2 fact_sales : one row per invoice line (grain = one track on one invoice)
--     revenue = unit_price * quantity (the sale price, per the project rule)
SELECT il.invoice_line_id,
       il.invoice_id,
       date(i.invoice_date)                  AS invoice_date,
       i.customer_id,
       il.track_id,
       i.billing_country,
       il.unit_price,
       il.quantity,
       ROUND(il.unit_price * il.quantity, 2) AS revenue
FROM invoice_line il
JOIN invoice i ON i.invoice_id = il.invoice_id
ORDER BY il.invoice_line_id;

-- 4.3 dim_customer : one row per customer, with metrics and segment from Q3
SELECT s.customer_id, s.customer_name, s.country, s.city,
       e.first_name || ' ' || e.last_name AS support_rep,
       s.first_purchase_date, s.last_purchase_date,
       s.orders, s.units, s.total_spend, s.avg_order_value,
       s.recency_days, s.avg_days_between_orders, s.overdue_ratio,
       s.genres_bought, s.artists_bought,
       s.value_tier, s.engagement_status, s.segment
FROM v_customer_segments s
JOIN customer c       ON c.customer_id  = s.customer_id
LEFT JOIN employee e  ON e.employee_id  = c.support_rep_id
ORDER BY s.customer_id;

-- 4.4 dim_track : one row per track, with album/artist/genre/media type and sales flags
--     LEFT JOINs keep every track, including the ones that never sold.
WITH track_sales AS (
    SELECT track_id, SUM(quantity) AS units_sold
    FROM invoice_line
    GROUP BY track_id
)
SELECT t.track_id,
       t.name                         AS track_name,
       al.title                       AS album_title,
       ar.name                        AS artist_name,
       g.name                         AS genre,
       mt.name                        AS media_type,
       t.unit_price                   AS list_price,
       ROUND(t.milliseconds / 1000.0, 0) AS duration_seconds,
       COALESCE(ts.units_sold, 0)     AS units_sold,
       CASE WHEN ts.units_sold IS NULL THEN 0 ELSE 1 END AS ever_sold
FROM track t
LEFT JOIN album al       ON al.album_id       = t.album_id
LEFT JOIN artist ar      ON ar.artist_id      = al.artist_id
LEFT JOIN genre g        ON g.genre_id        = t.genre_id
LEFT JOIN media_type mt  ON mt.media_type_id  = t.media_type_id
LEFT JOIN track_sales ts ON ts.track_id       = t.track_id
ORDER BY t.track_id;

-- 4.5 Reconciliation: the exports must match the source data
--     Every "difference" should be 0.
SELECT 'fact_sales revenue vs invoice totals' AS check_name,
       ROUND((SELECT SUM(unit_price * quantity) FROM invoice_line) - (SELECT SUM(total) FROM invoice), 2) AS difference
UNION ALL
SELECT 'invoice lines with no matching invoice (would be lost in fact_sales)',
       (SELECT COUNT(*) FROM invoice_line il LEFT JOIN invoice i ON i.invoice_id = il.invoice_id
         WHERE i.invoice_id IS NULL)
UNION ALL
SELECT 'dim_customer rows vs customers with invoices',
       (SELECT COUNT(*) FROM v_customer_segments) - (SELECT COUNT(DISTINCT customer_id) FROM invoice)
UNION ALL
SELECT 'dim_customer spend vs invoice totals',
       ROUND((SELECT SUM(total_spend) FROM v_customer_segments) - (SELECT SUM(total) FROM invoice), 2);
