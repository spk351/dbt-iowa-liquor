-- ===== 02_vendor_name_variants.sql =====
/*
  Profiling 02: vendor name variants
  Purpose:     Check whether vendor_number can be used directly as the key for
               dim_vendor, or whether vendor names need to be resolved.
  Source:      iowa_liquor_sales.sales (State of Iowa wholesale sales)
  Data as of:  2026-10-20 (data through 2026-04-30)
  Used for:    README Data notes (vendors); planned dim_vendor (SCD Type 1)
  Status:      Open question. Reverse check still to do: does one vendor name
               appear under multiple vendor_numbers?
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
   Open:     Reverse check not done yet: does one name appear under
             multiple vendor_numbers (e.g. after an acquisition)?
*/
SELECT
  vendor_number,
  COUNT(DISTINCT vendor_name)               AS name_variants,
  ARRAY_AGG(DISTINCT vendor_name LIMIT 5)   AS examples
FROM {{ source('iowa_liquor_sales', 'sales') }}
GROUP BY vendor_number
HAVING name_variants > 1
ORDER BY name_variants DESC;