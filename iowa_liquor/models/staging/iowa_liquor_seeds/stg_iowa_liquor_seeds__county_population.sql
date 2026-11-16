SELECT
    LPAD(CAST(county_fips_code AS STRING), 5, '0') AS county_fips_code,
    EXTRACT(year FROM calendar_year) AS population_year,
    population
FROM {{ ref('county_population_in_iowa_by_year') }}