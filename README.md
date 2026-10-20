# Iowa Liquor Sales: dbt Analytics Engineering Project

> **Note:** The client and business case below are fictional. The data is real
> public data from the State of Iowa (Alcoholic Beverages Division), available
> in BigQuery as `bigquery-public-data.iowa_liquor_sales.sales`.

## Business case
**Northfield Category Partners** (fictional) is a category consultancy that
advises spirits suppliers. Iowa publishes every wholesale sale from the state
to licensed stores. Northfield wants a reliable, tested analytics layer on
this data to benchmark suppliers within their categories.

## Questions this project answers
1. What is each vendor's share of sales within a category?
2. Is a vendor growing faster or slower than its category?
3. What is the state's markup per bottle by category and vendor?
4. How is a vendor distributed across stores and counties?

## Project status
| Component | Status |
|---|---|
| Source + staging model | Done |
| Tests on staging (unique, not_null) | Done |
| Intermediate models, star schema marts | Planned |
| dbt docs, prod target | Planned |

## Architecture
_To be added._

## How to run locally
_To be added._

## Data notes
Findings from profiling (queries in `iowa_liquor/analyses/profiling/`):
- **Grain:** one row per invoice line (`invoice_and_item_number`), unique and not null.
- **Period:** 2012-01-03 to 2026-04-30; published with a lag of about 6 months.
- **Vendors:** some vendor numbers have multiple names (spelling and rebrands). Planned: use the most recent name (SCD Type 1).
- **Category format:** `category` is a string stored as both `1011600` and `1011600.0`. Planned: normalise in staging.
- **Category renumbering:** on 2016-08-29 the state renumbered and consolidated categories. Codes were reused for other products.
- **Scope decision:** marts will cover sales from **2016-08-29** onward, so categories are comparable over time.
- Some rows have an empty `category_name`. To be investigated.