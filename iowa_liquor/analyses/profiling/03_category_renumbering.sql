-- ===== 03_category_renumbering.sql =====
/*
  Profiling 03: category codes and the 2016 renumbering
  Purpose:     Check whether category can be used as a stable key for category
               share and growth analysis.
  Source:      iowa_liquor_sales.sales (State of Iowa wholesale sales)
  Data as of:  2026-10-20 (data through 2026-04-30)
  Used for:    README Data notes (category format, renumbering, scope decision);
               planned code normalisation in staging; marts start 2016-08-29
  Status:      Done. Open: investigate the empty category_name row (Q6).
               Candidate singular test: one name per normalised code after
               2016-08-29.
  How to run:  Compiled by dbt, never materialised. Run each query separately
               from target/compiled/ and check the scan estimate first.

  Summary of findings
  - category is a STRING stored in two formats ('1011600' and '1011600.0'),
    overlapping between 2022 and 2025. Fix: normalise in staging.
  - On 2016-08-29 the state renumbered and consolidated categories. Codes were
    reused for other products, and ~50 old categories were merged into broader
    ones (many-to-one).
  - Decision: marts cover sales from 2016-08-29 onward, so categories are
    comparable over time. Remapping older history is a roadmap item.
*/


/* Q1. Does one category code have multiple category_names?
   Result:   Yes, up to 2 names per code. Example: 1011600.0 has
             STRAIGHT RYE WHISKIES and CORN WHISKIES.
   Finding:  These are different products, not spelling variants.
             Taking the most recent name would mislabel history.
*/
SELECT
  category,
  COUNT(DISTINCT category_name)               AS name_variants,
  ARRAY_AGG(DISTINCT category_name LIMIT 5)   AS examples
FROM {{ source('iowa_liquor_sales', 'sales') }}
GROUP BY category
HAVING name_variants > 1
ORDER BY name_variants DESC;


/* Q2. When does each name apply for code 1011600 (both formats)?
   Result:
     category   category_name           first_seen  last_seen   row_count
     1011600.0  CORN WHISKIES           2015-10-19  2016-08-24      752
     1011600.0  STRAIGHT RYE WHISKIES   2016-08-29  2025-07-09   143524
     1011600    STRAIGHT RYE WHISKIES   2022-04-08  2026-04-30    37752
   Finding:  Two problems. (1) Format: '1011600' and '1011600.0' are the
             same code. (2) Reuse: the code meant corn whiskies before
             2016-08-29 and rye whiskies after, without overlap.
*/
SELECT
  category,
  category_name,
  MIN(date)  AS first_seen,
  MAX(date)  AS last_seen,
  COUNT(*)   AS row_count
FROM {{ source('iowa_liquor_sales', 'sales') }}
WHERE category LIKE '1011600%'
GROUP BY category, category_name
ORDER BY first_seen;


/* Q3. Did corn whiskies get a new code?
   Result:
     category   category_name   first_seen  last_seen   row_count
     1011600.0  CORN WHISKIES   2015-10-19  2016-08-24      752
     1011700.0  CORN WHISKIES   2016-08-31  2025-05-15    12172
     1011700    CORN WHISKIES   2022-04-11  2026-04-30     1755
   Finding:  Yes, corn whiskies moved to 1011700 around the cutover.
*/
SELECT
  category,
  category_name,
  MIN(date)  AS first_seen,
  MAX(date)  AS last_seen,
  COUNT(*)   AS row_count
FROM {{ source('iowa_liquor_sales', 'sales') }}
WHERE category_name LIKE '%CORN%'
GROUP BY category, category_name
ORDER BY first_seen;


/* Q4. How many codes are affected after normalising the format?
   Result:   20 codes with 2 names each (40 code-name combinations).
   Finding:  Two types mixed together:
             - Renames, same category (e.g. AMERICAN FLAVORED VODKA /
               VODKA FLAVORED, COCKTAILS/RTD / AMERICAN COCKTAILS)
             - Reclassifications, different product (e.g. JAPANESE WHISKY /
               IRISH WHISKIES, TRIPLE SEC / ROCK & RYE)
*/
SELECT
  REGEXP_REPLACE(category, r'\.0$', '')       AS category_code,
  COUNT(DISTINCT category_name)               AS name_variants,
  ARRAY_AGG(DISTINCT category_name LIMIT 5)   AS examples
FROM {{ source('iowa_liquor_sales', 'sales') }}
GROUP BY category_code
HAVING name_variants > 1
ORDER BY name_variants DESC;


/* Q5. Do the reclassifications happen on the same date?
   Result (sample of 7 codes):
     category_code  category_name             first_seen  last_seen   row_count
     1011400        BOTTLED IN BOND BOURBON   2012-01-03  2016-08-25     6417
     1011400        TENNESSEE WHISKIES        2016-08-29  2026-04-30   681619
     1011500        STRAIGHT RYE WHISKIES     2012-01-03  2016-08-26    59869
     1011500        BOTTLED IN BOND BOURBON   2016-08-29  2026-04-30    53618
     1011600        CORN WHISKIES             2015-10-19  2016-08-24      752
     1011600        STRAIGHT RYE WHISKIES     2016-08-29  2026-04-30   181276
     1012300        IRISH WHISKIES            2012-01-03  2016-08-26    88389
     1012300        SINGLE MALT SCOTCH        2016-08-29  2026-04-30   180643
     1012400        JAPANESE WHISKY           2013-05-20  2016-07-28      286
     1012400        IRISH WHISKIES            2016-08-29  2026-04-30   297333
     1081400        TRIPLE SEC                2012-01-03  2016-08-26    48609
     1081400        AMERICAN SCHNAPPS         2016-08-29  2026-04-30   808264
     1081500        ROCK & RYE                2012-01-03  2016-08-25     2660
     1081500        TRIPLE SEC                2016-08-29  2026-04-30    83874
   Finding:  Every new name starts on 2016-08-29 (a Monday); every old name
             stops in the last business days before. One systematic
             renumbering with a single cutover date.
             Note: first_seen 2012-01-03 is the start of the dataset, not a
             change date (left censoring).
   Caveat:   Verified for this sample of 7 codes, not all 20.
*/
SELECT
  REGEXP_REPLACE(category, r'\.0$', '')  AS category_code,
  category_name,
  MIN(date)  AS first_seen,
  MAX(date)  AS last_seen,
  COUNT(*)   AS row_count
FROM {{ source('iowa_liquor_sales', 'sales') }}
WHERE REGEXP_REPLACE(category, r'\.0$', '') IN
  ('1011400', '1011500', '1011600', '1012300', '1012400', '1081400', '1081500')
GROUP BY category_code, category_name
ORDER BY category_code, first_seen;



/* Q6. Which category_names before the cutover have no counterpart after it?
   Result:   51 rows: 50 category names plus one empty (NULL) row.
             The NULL row is a query artefact (see Caveat), so 50 names
             really have no counterpart.
             Examples: 13 schnapps flavours (APPLE, PEACH, CINNAMON, ...),
             fruit brandies, vodkas by proof (100 PROOF, LOW PROOF, ...),
             TEQUILA, JAPANESE WHISKY, AMERICAN COCKTAILS.
   Finding:  The renumbering also consolidated fine-grained categories into
             broader ones (many-to-one). An automatic name match cannot
             remap pre-2016 history.
   Caveat:   The NULL row is an artefact of this query: NULL never matches
             in a join, so a NULL name always shows up as "no counterpart".
             Q7 confirms that NULL names also occur after the cutover
             (15,132 rows), so NULL does have a counterpart.
   Decision: Model from 2016-08-29 onward (scope decision, see README).
*/

WITH pre AS (
  SELECT DISTINCT category_name
  FROM {{ source('iowa_liquor_sales', 'sales') }}
  WHERE date < '2016-08-29'
),

post AS (
  SELECT DISTINCT category_name
  FROM {{ source('iowa_liquor_sales', 'sales') }}
  WHERE date >= '2016-08-29'
)

SELECT pre.category_name
FROM pre
LEFT JOIN post USING (category_name)
WHERE post.category_name IS NULL;

/* Q7. Which rows have no category, and are name and code missing together?
   Scope:    date >= '2016-08-29' (mart period).
   Result:   15,132 of 24,135,177 rows (~0.063%) have no category_name and
             no category. Revenue: $3,097,773 of $3,810,183,980 (~0.081%).
             Empty strings: 0.
   Finding:  1. category_name and category are always missing together:
                name_null = code_null = both_null = 15,132, so these are the
                same rows. Why is unknown (assumption: the name is derived
                from the code in the source system).
             2. There are no empty strings (empty_name = empty_code = 0), so
                NULL is the only form of "missing" and IS NULL is sufficient.
             3. The revenue share (0.081%) is higher than the row share
                (0.063%): the average line value without category is ~$205,
                against ~$158 with category (~30% higher). The effect is
                small, but dropping these rows would lose slightly more
                revenue than the row count suggests.
   Decision: - Staging: keep NULL, stay faithful to the source.
             - Intermediate: recover the category via item_id (assumption:
               most recent known category per item). Recovery rate: see Q8.
             - Mart: rows that cannot be recovered get unknown member -1
               ("Unknown") in dim_category. No rows are dropped.
             The code is normalised to INT64 in staging, so the placeholder
             is a number (-1), not a string.
*/

SELECT
  COUNT(*)                                                                            AS rows_in_scope,
  COUNTIF(category_name IS NULL)                                                      AS name_null,
  COUNTIF(category IS NULL)                                                           AS code_null,
  COUNTIF(category_name IS NULL AND category IS NULL)                                 AS both_null,
  COUNTIF(category_name = '')                                                         AS empty_name,
  COUNTIF(category = '')                                                              AS empty_code,
  ROUND(SUM(IF(category_name IS NULL AND category IS NULL, sale_dollars, 0)), 0)              AS dollars_without_category,
  ROUND(SUM(IF(category_name IS NOT NULL AND category IS NOT NULL, sale_dollars, 0)), 0)      AS dollars_with_category
FROM {{ source('iowa_liquor_sales', 'sales') }}
WHERE date >= '2016-08-29';

/* Q8. How many rows without a category can be recovered via item_number?
   Scope:    date >= '2016-08-29' (mart period), for the rows to recover and
             for the lookup (latest known category per item_number).
   Result:   12,112 of 15,132 rows (~80%) are recoverable, 3,020 are not.
   Finding:  1. The lookup must use the same date scope. Without it, 13,272
                rows would be recoverable: 1,160 more, and those 1,160 would
                get a code from the pre-2016 numbering.
             2. Pre-2016 codes cannot be trusted. Codes were reused for other
                products (1011600 meant corn whiskies before 2016-08-29 and
                rye whiskies after, see Q2) and fine-grained categories were
                merged into broader ones (Q6). A category recovered from that
                period would be wrong, without any error to warn us.
             3. The 3,020 rows belong to items without a known category on or
                after 2016-08-29.
   Decision: - Intermediate: recover the category via the most recent known
               category per item_number, using only rows with
               date >= '2016-08-29' (tie-break: invoice_and_item_number).
             - Rows that still have no category get unknown member -1
               ("Unknown") in dim_category. The code is INT64, so the
               placeholder is a number, not a string (see Q7). No rows are
               dropped.
*/

WITH latest_category AS (
-- latest known category per item (rows without a category are ignored)
    select
        item_number,
        category
    from {{ source('iowa_liquor_sales', 'sales') }}
    where date >= '2016-08-29' AND category IS NOT NULL
    qualify ROW_NUMBER() over (partition by item_number order by date DESC, invoice_and_item_number DESC) = 1
)

SELECT
  COUNT(*)                          AS rows_without_category,
  COUNTIF(lc.category IS NOT NULL)                      AS recoverable,
  COUNTIF(lc.category IS NULL)                      AS not_recoverable
FROM {{ source('iowa_liquor_sales', 'sales') }} AS s
LEFT JOIN latest_category AS lc ON s.item_number = lc.item_number
WHERE s.date >= '2016-08-29' AND s.category IS NULL 
