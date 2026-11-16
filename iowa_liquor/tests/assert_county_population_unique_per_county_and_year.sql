-- Each county must have exactly one population estimate per year.
SELECT
  county_fips_code,
  calendar_year,
  COUNT(*) AS n_rows
FROM {{ ref('county_population_in_iowa_by_year') }}
GROUP BY county_fips_code, calendar_year
HAVING COUNT(*) > 1