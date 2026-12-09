# Data dictionary

`chinook.db` is the source SQLite database. The four CSV files are analysis-ready tables exported by `sql/chinook_analysis.sql` (Part 4). Together they form a **star schema**: one fact table surrounded by three dimension tables.

```
dim_date ----------\
dim_customer ------- fact_sales
dim_track ---------/
```

## Rules that apply to every table

- **Revenue = sale price × quantity** (what the customer paid), never the track's list price. Three lines were sold below list price.
- **Snapshot date = 2020-12-30**, the last invoice in the data. Recency is measured to this date.
- **Privacy:** no emails, phone numbers, fax numbers or street addresses are exported.
- Files are UTF-8 with a byte-order mark. In Python read them with `encoding="utf-8-sig"`.

## fact_sales (4,757 rows): one row per invoice line

| Column | Description |
|---|---|
| invoice_line_id | Primary key |
| invoice_id | The order this line belongs to |
| invoice_date | Order date (YYYY-MM-DD) |
| customer_id | Links to `dim_customer` |
| track_id | Links to `dim_track` |
| billing_country | Country of the order |
| unit_price | Sale price of the track |
| quantity | Always 1 in this data |
| revenue | unit_price × quantity |

## dim_customer (59 rows): one row per customer

| Column | Description |
|---|---|
| customer_id | Primary key |
| customer_name, country, city, support_rep | Descriptive attributes |
| first_purchase_date, last_purchase_date | First and last order dates |
| orders, units | Number of orders and tracks bought |
| total_spend | Lifetime spend |
| avg_order_value | total_spend ÷ orders |
| recency_days | Days from last purchase to the snapshot date |
| avg_days_between_orders | Average gap between a customer's orders |
| overdue_ratio | recency_days ÷ avg_days_between_orders |
| genres_bought, artists_bought | Number of distinct genres and artists bought |
| value_tier | **High** (top 20% by spend), **Low** (bottom 20%), **Mid** (the rest) |
| engagement_status | **On track** (ratio ≤ 1), **Slowing** (1 to 2), **Overdue** (> 2) |
| segment | **Champions** (High, on track), **Steady Core** (Mid, on track), **Low-Value Active** (Low, on track), **Slowing**, **At Risk** (Overdue) |

The tier and status thresholds are judgement calls and were stress-tested in the notebook.

## dim_track (3,503 rows): one row per track

| Column | Description |
|---|---|
| track_id | Primary key |
| track_name, album_title, artist_name, genre, media_type | Descriptive attributes. Track names are **not unique** (two different tracks are called "War Pigs") |
| list_price | Catalog price (not necessarily the price paid) |
| duration_seconds | Track length |
| units_sold | Lifetime units sold |
| ever_sold | 1 if the track has ever sold, otherwise 0 |

## dim_date (1,461 rows): one row per day, 2017-01-01 to 2020-12-31

| Column | Description |
|---|---|
| date | Primary key |
| year, quarter, month_num, month_name | Calendar parts |
| year_month | Text such as `2017-07` |

## Source and attribution

The underlying data comes from the **Chinook sample database** by Luis Rocha (<https://github.com/lerocha/chinook-database>), released under the MIT licence. Check the upstream repository for the full licence text.
