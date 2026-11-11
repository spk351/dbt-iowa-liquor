with source as (
    select * from {{ source('iowa_liquor_sales', 'sales') }}
),

renamed as (
    select
        -- ids
        invoice_and_item_number                                     as sales_line_id,
        store_number                                                as store_id,
        county_number                                               as county_id,
        CAST(REGEXP_REPLACE(category, r'\.0$', '') AS INT64)        as category_id,
        CAST(REGEXP_REPLACE(vendor_number, r'\.0$', '') AS INT64)   as vendor_id,
        item_number                                                 as item_id,

        -- dates
        date                                                        as order_date,

        -- store
        store_name,
        address                                                     as store_address,
        city                                                        as store_city,
        zip_code                                                    as store_zip_code,
        county                                                      as store_county,
        store_location,

        -- product
        category_name,
        vendor_name,
        item_description,
        pack                                                        as bottles_per_case,
        bottle_volume_ml,

        -- prices (USD per bottle)
        cast(state_bottle_cost as numeric)                          as bottle_cost_usd,
        cast(state_bottle_retail as numeric)                        as bottle_price_usd,

        -- measures
        bottles_sold,
        cast(sale_dollars as numeric)                               as sales_amount_usd,
        cast(volume_sold_liters as numeric)                         as volume_sold_liters,
        cast(volume_sold_gallons as numeric)                        as volume_sold_gallons
    from source
)

select * from renamed