-- ===== 01_grain_and_period.sql =====
/*
  Profiling 01: grain and period
  Purpose:     Confirm what one row represents and which period the data covers,
               as the basis for the fct_sales grain and growth analysis.
  Source:      iowa_liquor_sales.sales (State of Iowa wholesale sales)
  Data as of:  2026-10-20 (data through 2026-04-30)
  Used for:    README Data notes (grain, period, publication lag); fct_sales grain
  Status:      Done. Q1 is also enforced by the unique and not_null tests on
               sales_line_id in staging.
  How to run:  Compiled by dbt, never materialised. Run each query separately
               from target/compiled/ and check the scan estimate first.
*/


/* Q1. Is invoice_and_item_number unique and complete?
   Scan:     ~500 MB
   Result:   row_count 34,016,839 | distinct_ids 34,016,839 | null_ids 0
   Finding:  Grain confirmed: one row per invoice line.
*/
SELECT
  COUNT(*)                                  AS row_count,
  COUNT(DISTINCT invoice_and_item_number)   AS distinct_ids,
  COUNTIF(invoice_and_item_number IS NULL)  AS null_ids
FROM {{ source('iowa_liquor_sales', 'sales') }};


/* Q2. Row count per month
   Scan:     ~260 MB
   Finding:  Stable pattern with a slight upward trend and monthly spikes.
             Caveats: rows are invoice lines, not sales value, so a rising
             row count does not prove rising sale_dollars. Spikes are
             likely calendar effects (number of business days per month).
*/
SELECT
  DATE_TRUNC(date, MONTH)  AS month,
  COUNT(*)                 AS row_count
FROM {{ source('iowa_liquor_sales', 'sales') }}
GROUP BY month
ORDER BY month;


/* Q3. First date, last date and number of sales days
   Result:   first_date 2012-01-03 | last_date 2026-04-30 | sales_days 3,818
   Finding:  2026-04-30 is a Thursday, the last business day of April,
             so April 2026 is the last complete month.
             Publication lag of about 6 months (checked on 2026-10-20).
             Sales days roughly match business days.
*/
SELECT
  MIN(date)             AS first_date,
  MAX(date)             AS last_date,
  COUNT(DISTINCT date)  AS sales_days
FROM {{ source('iowa_liquor_sales', 'sales') }};