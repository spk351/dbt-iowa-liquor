SELECT
    county_fips_code,                               
    county_name,                                  
    state_code                                    
FROM {{ ref('iowa_counties') }}