-- ===== 04_store_item_county_keys.sql =====
/*
  Profiling 04: store, item and county keys
  Purpose:     Check whether store_number and item_number can be used as keys
               for dim_store and dim_item, and how complete county is, for the
               county distribution question.
  Source:      iowa_liquor_sales.sales (State of Iowa wholesale sales)
  Data as of:  2026-10-28 (data through 2026-04-30)
  Scope:       date >= '2016-08-29' (see 03)
  Used for:    README Data notes (county quality, assumption); planned dim_store
  Status:      Done. Optional: NULL county per month to confirm the July 2019
               system change.
  How to run:  Compiled by dbt, never materialised. Run each query separately
               from target/compiled/ and check the scan estimate first.

  Summary of findings
  - store_number and item_number are complete: usable as keys.
  - county is NULL on ~0.35% of rows; 152 of 153 affected stores have a county
    on other rows.
  - 4 stores switch county in the same week of July 2019, with the same store
    name: a one-off data correction, not store moves.
  - Decision: dim_store takes the most recent non-NULL county per store
    (SCD Type 1). The one store without any county gets 'Unknown'.
*/


/* Q1. Completeness of keys within the scope
   Result:   row_count 24,135,177 | null_store 0 | null_item 0
             null_county 85,458 (~0.35%) | stores 3,078 | items 12,679
   Finding:  Store and item keys are complete. County has a small gap that
             affects the county distribution question.
*/
SELECT
  COUNT(*)                         AS row_count,
  COUNTIF(store_number IS NULL)    AS null_store,
  COUNTIF(item_number  IS NULL)    AS null_item,
  COUNTIF(county       IS NULL)    AS null_county,
  COUNT(DISTINCT store_number)     AS stores,
  COUNT(DISTINCT item_number)      AS items
FROM {{ source('iowa_liquor_sales', 'sales') }}
WHERE date >= '2016-08-29';


/* Q2. Stores with more than one county
   Result:   4 stores with 2 counties each: 2656 (CLAYTON / ADAMS),
             4320 (BOONE / DALLAS), 3461 (GUTHRIE / ADAIR),
             4067 (WASHINGTON / WAPELLO).
   Finding:  Different counties, not spelling variants. See Q3.
   Note:     IGNORE NULLS is needed because BigQuery arrays cannot contain NULL.
*/
SELECT
  store_number,
  COUNT(DISTINCT county)                           AS county_variants,
  ARRAY_AGG(DISTINCT county IGNORE NULLS LIMIT 5)  AS examples
FROM {{ source('iowa_liquor_sales', 'sales') }}
WHERE date >= '2016-08-29'
GROUP BY store_number
HAVING county_variants > 1
ORDER BY county_variants DESC;


/* Q3. When does each county apply for the 4 stores?
   Result:   All 4 stores: old county until 2019-06-28, NULL county from
             2019-07-05 to ~2019-07-19, new county from ~2019-07-25.
             Store name unchanged (e.g. HY-VEE FOOD STORE / CORNING).
   Finding:  Four stores changing in the same week points to a correction in
             the source system, not four moves. The town in the store name
             matches the new county (to verify), so the old value was wrong.
*/
SELECT
  store_number,
  county,
  ARRAY_AGG(DISTINCT store_name IGNORE NULLS LIMIT 3)  AS store_names,
  MIN(date)  AS first_seen,
  MAX(date)  AS last_seen,
  COUNT(*)   AS row_count
FROM {{ source('iowa_liquor_sales', 'sales') }}
WHERE date >= '2016-08-29'
  AND store_number IN ('2656', '4320', '3461', '4067')
GROUP BY store_number, county
ORDER BY store_number, first_seen;


/* Q4. Stores with a NULL county: is their county known on other rows?
   Result:   stores_with_null_county 153 | of_which_county_known_elsewhere 152
   Decision: dim_store fills county with the most recent non-NULL value
             (SCD Type 1). The remaining store gets 'Unknown', so county
             totals still add up to the overall total.
*/
SELECT
  COUNT(DISTINCT store_number)                         AS stores_with_null_county,
  COUNT(DISTINCT IF(has_county, store_number, NULL))   AS of_which_county_known_elsewhere
FROM (
  SELECT
    store_number,
    county,
    LOGICAL_OR(county IS NOT NULL) OVER (PARTITION BY store_number) AS has_county
  FROM {{ source('iowa_liquor_sales', 'sales') }}
  WHERE date >= '2016-08-29'
)
WHERE county IS NULL;