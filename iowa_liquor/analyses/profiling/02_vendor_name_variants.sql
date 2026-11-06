-- ===== 02_vendor_name_variants.sql =====
/*
  Profiling 02: vendor name variants
  Purpose:     Check whether vendor_number can be used directly as the key for
               dim_vendor, or whether vendor names need to be resolved.
  Source:      iowa_liquor_sales.sales (State of Iowa wholesale sales)
  Data as of:  2026-10-20 (data through 2026-04-30)
  Used for:    README Data notes (vendors); planned dim_vendor (SCD Type 1)
  Status:      Done (2026-11-06). vendor_number is the key for dim_vendor,
               after normalising the notation ('294' vs '294.0').
  How to run:  Compiled by dbt, never materialised. Check the scan estimate first.
*/


/* Q1. Does one vendor_number have multiple vendor_names?
   Result:   Yes, up to 4 name variants per vendor number. Example:
               vendor_number 322
                 USDP / UNITED STATES DISTILLED PRODUCTS CO
                 PRESTIGE WINE & SPIRITS GROUP / UNITED STATES DISTILLED PRODUCTS CO
                 PRESTIGE WINE & SPIRITS GROUP
                 PRESTIGE WINE AND SPIRITS GROUP
   Finding:  Two causes mixed together: spelling variants ("&" vs "AND")
             and real changes (rebrand or ownership change).
   Decision: dim_vendor uses the most recent name per vendor_number
             (SCD Type 1). Sufficient for current vendor share questions.
   Note:     vendor_number is a STRING with mixed notation ('294' vs '294.0').
             Ran without date scope; Q2 confirms variants also exist from
             2016-08-29 onwards.
*/
SELECT
  vendor_number,
  COUNT(DISTINCT vendor_name)               AS name_variants,
  ARRAY_AGG(DISTINCT vendor_name LIMIT 5)   AS examples
FROM {{ source('iowa_liquor_sales', 'sales') }}
GROUP BY vendor_number
HAVING name_variants > 1
ORDER BY name_variants DESC;


/* Q2. Does one vendor_name appear under multiple vendor_numbers?
   Scope:    date >= '2016-08-29' (mart period).
   Result:   Raw: 304 names with > 1 vendor_number. After casting the number
             (so '294' and '294.0' are equal): 3 names.
               KOENIG DISTILLERY INC   290 (36 rows, 2017-2020), 951 (1 row, 2024)
               LEVECKE CORPORATION     803 (1,701 rows), 294 (2 rows, 2016-12 to 2017-02)
               ROYAL WINE CORPORATION  832 (5 rows), 407 (1 row, 2023-05)
   Finding:  1. Almost all of the 304 are a notation artefact, not real duplicates.
             2. Renumbering hypothesis rejected: the minor number falls inside
                the period of the main number (Levecke, Royal Wine).
             3. 294 is its own vendor (Jesse James Distilling, also registered
                as "LEVECKE CORPORATION JJB"). The 2 rows "LEVECKE CORPORATION"
                under 294 are a name issue, not a number issue (same type as Q1).
   Decision: dim_vendor key = vendor_number, normalised to INT64 in staging.
             A name is not an identity. No rows are dropped: fct_sales keeps
             the source vendor_id. The 3 cases are documented noise.
   Pitfall:  Filtering vendor_number IN ('294') misses '294.0'. Always
             normalise before comparing.
*/
WITH names_with_multiple_numbers AS (
  SELECT vendor_name
  FROM {{ source('iowa_liquor_sales', 'sales') }}
  WHERE date >= '2016-08-29'
  GROUP BY vendor_name
  HAVING COUNT(DISTINCT CAST(vendor_number AS BIGNUMERIC)) > 1
)

SELECT
  vendor_name,
  CAST(vendor_number AS BIGNUMERIC) AS vendor_number,
  MIN(date)                         AS first_date,
  MAX(date)                         AS last_date,
  COUNT(*)                          AS rows_n
FROM {{ source('iowa_liquor_sales', 'sales') }}
WHERE date >= '2016-08-29'
  AND vendor_name IN (SELECT vendor_name FROM names_with_multiple_numbers)
GROUP BY vendor_name, vendor_number
ORDER BY vendor_name, first_date;
