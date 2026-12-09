# Chinook Music Store Analytics: SQL and Python

> **Revenue at a digital music store has stopped growing. Where could growth come from?**

An end-to-end analysis of a music store's sales database. I used **SQL** to explore, validate and analyse the data, and **Python** (pandas, matplotlib, seaborn) to clean it, explore it, stress-test my own assumptions and cross-check every key SQL result.

![Monthly revenue swings around a flat trend](images/q1_monthly_trend.png)

## Business problem

Management wants to know why sales have plateaued and where to focus. I translated that into three connected questions:

| # | Business question | Answered in |
|---|---|---|
| **Q1** | How has revenue performed over time, and which markets drive or hold back growth? | `sql/` section Q1, notebook section 3 |
| **Q2** | Which products generate revenue, and how well is the catalog monetized? | `sql/` section Q2, notebook section 4 |
| **Q3** | Who are our customers, and how do high-value customers differ from the rest? | `sql/` section Q3, notebook section 5 |

## Key findings

**Q1: Revenue and markets**
- Revenue is **flat, not falling**: $1,202 → $1,147 → $1,222 → $1,139 a year (2017 to 2020). A trend test finds no detectable drift (p = 0.51).
- The USA is **22.1%** of revenue and the top 5 countries **57.9%**, but **15 of 24 countries have a single customer**. I tested whether small markets are unreliable: revenue volatility falls as customer count rises (Spearman ρ = −0.63, p = 0.001), so country trends are treated as directional only.

**Q2: Products and catalog**
- **Rock is 55.4% of revenue**, and Rock, Metal and Alternative & Punk together are 78.7%. The result holds when overlapping genre labels (for example Metal and Heavy Metal) are merged.
- **Only 51.6% of the catalog has ever sold.** Latin is the largest unused pocket: 460 of its 579 tracks never sold.
- No artist dominates (the top artist is 4.0% of revenue); 21 artists make up half of it.

![Genre revenue and share of catalog sold](images/q2_genre_revenue_and_utilization.png)

**Q3: Customers**
- Customers are alike: the top 20% generate only **27.9%** of revenue.
- **19 customers have slowed down or gone quiet** relative to their own purchase rhythm, and hold 31.9% of lifetime revenue. A shortlist of **14 mid- and high-value customers** among them holds $1,224.63 (26.0% of revenue).
- High-value customers **order more often** (12.6 vs 8.7 orders) and spend more per order. They do **not** buy different music: the genre difference is negligible (Cramér's V = 0.06).

![Customer segments and engagement](images/q3_segments.png)

## Recommendations (hypotheses to test)

The data has no marketing, cost or price variation, so these are opportunities to test, not proven causes.

1. **Re-engage the 14 slowing mid/high-value customers**, and track whether they resume buying.
2. **Activate the unsold catalog, starting with Latin**, and measure uplift against an untouched genre.
3. **Focus on order frequency and basket size** rather than genre targeting, since that is what separates high-value customers.
4. **Avoid country-level targeting on growth rates** until there are more customers per market.

## How I made sure the numbers can be trusted

- **Data validation first:** invoice totals reconcile to their line items; no orphan records; 10 pass/fail checks in the notebook.
- **Found and handled a data quirk:** three lines sold below list price, so revenue is always the *sale* price paid.
- **Independent cross-checks:** 19 SQL results recomputed in Python without window functions, and all match.
- **Stress-tested my own judgement calls:** the customer segmentation thresholds were varied across 8 scenarios. *Who* is flagged is stable (18 customers flagged in all of them); the segment *labels* are not, so the findings lead with the list.
- **Reported limits honestly:** revenue only (no cost data), 59 customers over 4 years, one sale price.

## Tools and skills

| Area | What I used |
|---|---|
| **SQL (SQLite)** | JOINs, CTEs, recursive CTE, window functions (`LAG`, `RANK`, `ROW_NUMBER`, `NTILE`, `CUME_DIST`, moving averages, running totals), `CASE WHEN` pivots, temp views, data validation queries |
| **Python** | pandas, NumPy, matplotlib, seaborn, SciPy (linear trend, Spearman correlation, chi-square with Cramér's V), SQLite connection |
| **Analytics** | KPI design, Pareto/Lorenz concentration analysis, segmentation, sensitivity analysis, star-schema modelling |
| **Practice** | Reproducible notebook, relative paths, documented assumptions, findings written as hypotheses |

## Repository structure

```
chinook-music-store-analytics/
├── README.md
├── requirements.txt
├── LICENSE
├── data/
│   ├── chinook.db           source SQLite database
│   ├── fact_sales.csv       one row per invoice line (4,757 rows)
│   ├── dim_customer.csv     one row per customer, with segments (59 rows)
│   ├── dim_track.csv        one row per track (3,503 rows)
│   ├── dim_date.csv         one row per day, 2017-2020 (1,461 rows)
│   └── README.md            data dictionary and definitions
├── sql/
│   └── chinook_analysis.sql validation, Q1-Q3 queries and the CSV exports
├── notebooks/
│   └── chinook_eda.ipynb    cleaning, EDA, stress tests and SQL cross-checks
└── images/                  12 charts produced by the notebook
```

## How to reproduce

```bash
git clone https://github.com/ddkhoan/chinook-music-store-analytics.git
cd chinook-music-store-analytics

python -m venv .venv
# Windows:      .venv\Scripts\activate
# macOS/Linux:  source .venv/bin/activate

pip install -r requirements.txt
jupyter lab
```

1. Open `notebooks/chinook_eda.ipynb` and choose **Run > Run All Cells**. It runs from the `notebooks/` folder and reads `../data`.
2. To run the SQL, open `data/chinook.db` in any SQLite tool (for example DBeaver or DB Browser for SQLite) and run `sql/chinook_analysis.sql` statement by statement. In section Q3, run the two `CREATE TEMP VIEW` statements before the queries that use them.

## Dataset

The Chinook sample database models a digital music store: **59 customers, 614 invoices, 4,757 invoice lines and 3,503 tracks** across 11 tables, with sales from 2017-01-03 to 2020-12-30.

- Chinook was created by Luis Rocha: <https://github.com/lerocha/chinook-database> (MIT licence).
- Source of the SQLite copy used here: <https://www.kaggle.com/datasets/samaxtech/chinook-music-store-data>
- The exported CSVs contain no emails, phone numbers or addresses. The customers are fictional sample data.

## Limitations

- Revenue only: there is no cost or margin data, so profitability cannot be assessed.
- A small customer base (59) with almost no new customers, so acquisition and churn cannot be analysed.
- A single sale price and quantity, so price effects cannot be measured.
- Segment thresholds are judgement calls; findings describe patterns, not causes.

## Author

**Khoa Nguyen** · <https://www.linkedin.com/in/khoa-nguyen-38076b365/> · nd.duykhoa@gmail.com
