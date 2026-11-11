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
             Examples: 13 schnapps flavours (APPLE, PEACH, CINNAMON, ...),
             fruit brandies, vodkas by proof (100 PROOF, LOW PROOF, ...),
             TEQUILA, JAPANESE WHISKY, AMERICAN COCKTAILS.
   Finding:  The renumbering also consolidated fine-grained categories into
             broader ones (many-to-one). An automatic name match cannot
             remap pre-2016 history.
   Caveat:   The NULL row may be an artefact of this query: NULL never
             matches in a join, so a NULL name always shows up as
             "no counterpart". To be investigated separately.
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

/*
Q7: 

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