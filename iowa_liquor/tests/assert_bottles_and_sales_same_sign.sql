-- Promise: bottles_sold and sales_amount_usd never have opposite signs.
-- Fails when: the query returns 1 or more rows.
-- Not covered: volume_sold_liters; rows where only one of the two 
--              values is 0; rows where either value is NULL.
SELECT 
  sales_line_id,
  bottles_sold,
  sales_amount_usd
FROM {{ ref("stg_iowa_liquor_sales__sales") }}
WHERE 1=1
AND ((bottles_sold < 0 AND sales_amount_usd > 0) OR (bottles_sold > 0 AND sales_amount_usd < 0))