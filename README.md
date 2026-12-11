# Iowa Liquor Sales: dbt Analytics Engineering Project

> **Work in progress.** Sources, seeds, staging models and tests are done.
> Intermediate models, star schema marts, dbt docs and CI are next.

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

## Approach
- **Profile before modelling.** Every modelling decision is based on a profiling query in `iowa_liquor/analyses/profiling/`. Findings and decisions are listed under [Data notes](#data-notes).
- **Staging stays faithful to the source.** Staging renames and casts, and drops no rows. Fixes and enrichment belong in intermediate models.
- **Tests are promises about the data.** A test is only added where the data keeps that promise on every row.
- **Assumptions are marked as unverified** instead of being left out or written down as fact.

## Project status
| Component | Status |
|---|---|
| Source + staging model `stg_iowa_liquor_sales__sales` | Done (`dbt build` passing, 2026-11-06) |
| Seeds | 2 (`iowa_counties`, `county_population_in_iowa_by_year`) |
| Staging models | 3 of 3 (`stg_iowa_liquor_sales__sales`, `stg_iowa_liquor_seeds__county_population`, `stg_iowa_liquor_seeds__counties`) |
| Tests | 20 (generic and singular) on the staging models and seeds |
| Intermediate models, star schema marts | Planned |
| dbt docs, CI (GitHub Actions) | Planned |

## Architecture
```
BigQuery public dataset + seeds (CSV)
        │
        ▼
staging        views, one model per source entity: rename, cast, no business logic
        │
        ▼
intermediate   planned: recover missing categories, join counties by name, add population by year
        │
        ▼
marts          planned: fct_sales (one row per invoice line), dim_vendor, dim_category, dim_county
```

```
dbt-iowa-liquor/
├── README.md
├── requirements.txt
└── iowa_liquor/                      dbt project: run dbt from this folder
    ├── dbt_project.yml
    ├── analyses/profiling/           profiling queries behind the Data notes
    ├── models/staging/
    │   ├── iowa_liquor_sales/        source definition and sales staging model
    │   └── iowa_liquor_seeds/        staging models for the seeds
    ├── seeds/                        counties and county population
    └── tests/                        singular tests
```

## How to run locally

**Prerequisites:** Python 3.12, git, the gcloud CLI, and a Google Cloud project with BigQuery enabled.

1. **Clone the repo**
   ```bash
   git clone https://github.com/spk351/dbt-iowa-liquor.git
   cd dbt-iowa-liquor
   ```
2. **Create a virtual environment and install the pinned dependencies**
   ```bash
   python -m venv .venv
   .venv\Scripts\Activate.ps1           # Windows PowerShell
   pip install -r requirements.txt
   ```
3. **Authenticate with Google Cloud** (OAuth, no keyfile)
   ```bash
   gcloud auth application-default login
   ```
   This stores a local token that dbt uses through `method: oauth`.
4. **Create your dbt profile** in `~/.dbt/profiles.yml`. It stays outside the repo because it is personal.
   ```yaml
   iowa_liquor:                             # must match `profile:` in dbt_project.yml
     target: dev
     outputs:
       dev:
         type: bigquery
         method: oauth
         project: <your-gcp-project>
         dataset: dbt_<your-name>           # dbt creates this dataset
         location: US                       # the source data is in the US; BigQuery cannot query across locations
         threads: 4
         maximum_bytes_billed: 5000000000   # stops any query that would scan more than 5 GB
   ```
5. **Run dbt from the project folder**
   ```bash
   cd iowa_liquor
   dbt debug     # check the connection
   dbt build     # load the seeds, build the models and run all tests
   ```

## Data notes
Findings from profiling (queries in `iowa_liquor/analyses/profiling/`).
Marts cover sales from **2016-08-29** onward, so categories stay comparable over time.

| Topic | Finding | Decision |
|---|---|---|
| Grain | One row per invoice line (`invoice_and_item_number`), unique and not null | Tested in staging (`unique`, `not_null`) |
| Period | 2012-01-03 to 2026-04-30, published with a lag of about 6 months | None |
| Category renumbering | On 2016-08-29 the state renumbered and consolidated categories; codes were reused for other products | Marts start at 2016-08-29 |
| Key format | `category` and `vendor_number` appear as `1011600` and `1011600.0` | Staging casts to INT64 (`category_id`, `vendor_id`); any other notation makes the cast fail at query time |
| Vendors | 304 vendor names had more than one number, mostly notation (`294` vs `294.0`); after the cast 3 remain (Koenig, Levecke, Royal Wine). 9 rows have no vendor | `dim_vendor` key is `vendor_number`, name is SCD Type 1, no rows dropped. NULL vendor: open |
| Empty category | 15,132 of 24,135,177 rows in scope (0.063%) have no `category` and no `category_name`; 12,112 (80%) can be recovered via `item_number` | Staging keeps NULL. Intermediate recovers within scope (planned). The rest becomes unknown member `-1` in `dim_category` (planned) |
| Negative quantities | 10,734 rows (0.03%) have negative `bottles_sold`, `sales_amount_usd` and `volume_sold_liters` together; 10,713 have a `RINV` prefix, probably returns (unverified). Exceptions: 21 `INV` rows negative, 21 `RINV` rows positive (3 exact mirror pairs); 8 of the negative `INV` rows fall between 2024-01-23 and 2024-01-30. Cause unknown | Keep in staging, nothing dropped. Marts: open (net or exclude). Guarded by `assert_bottles_and_sales_same_sign` |
| County | `county_id` (source `county_number`) is NULL in 9,883,996 rows (about 29%), 9,727,123 of them from 2022 onward; probably the source stopped filling the number (unverified). 9,721,735 of those rows (98%) still have a county name, 162,261 rows (0.48% of all rows) have neither. All names are upper case without spelling variants: 99 Iowa counties plus `EL PASO` (2 rows, Colorado Springs, so outside the state) | Join sales to counties by name (`UPPER`), not by number. Seed `iowa_counties` has 100 rows: 99 Iowa counties plus `EL PASO` (FIPS `08041`, state `CO`). A name that is not in the seed falls back to unknown member `-1` (planned). Nothing dropped |
| FIPS code | `county_population_in_iowa_by_year` loads the FIPS code as INT64; `iowa_counties` is forced to STRING so `08041` keeps its leading zero | Staging casts the population FIPS to a 5-character STRING so both seeds join |
| Population | Source: Iowa Data Hub dataset 707 (official county totals, one value per county per year, 1990 to 2024). 3,465 rows (99 counties x 35 years). These are revised estimates, so never sum them over years | Sales years 2016 to 2024 use the population of the same year. 2025 and 2026 use 2024, the latest year available: keep this in mind for analyses of the last two years. One row per county per year is guarded by `assert_county_population_unique_per_county_and_year` |