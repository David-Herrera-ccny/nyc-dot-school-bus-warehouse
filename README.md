# NYC DOT & School Bus Data Warehouse

An end-to-end data warehouse that combines **1.5M NYC 311 transportation requests** with **460K school bus delay reports** to answer one question for city officials: do reported road problems and school bus delays show up in the same places at the same times?

**Stack:** Python · Google Cloud Functions · Cloud Scheduler · BigQuery · dbt · SQL · Looker Studio

**[View the live dashboard](https://datastudio.google.com/s/pduwcZQwm0o)**

![Dashboard page 1: DOT requests vs. traffic-caused bus delays](images/dashboard_q1.png)

## Key findings

| Question | Answer |
|---|---|
| Do borough-months with more traffic-related DOT complaints also have more traffic-caused bus delays? | **It depends on the borough.** On high-complaint school days, traffic-caused delays were higher in Manhattan (+30%), the Bronx (+13%) and Queens (+9%), about flat in Brooklyn (+1%) and lower in Staten Island (-13%). |
| Do borough-months where DOT closes complaints more slowly have a larger share of long bus delays? | **No.** The slowest-closing third had the lowest share of delays over 45 minutes (30.7%, vs. 37.1% for the fastest third). The gap was not consistent month to month. |

**What a city official could take from this:**
- Borough-level planning is more likely to help than one citywide approach.
- DOT complaint volume could be considered as an early indicator when reviewing bus routes in Manhattan and, to a lesser degree, the Bronx and Queens.
- Specific repair backlogs deserve a closer look. In August 2022, 37% of traffic signal requests took more than 90 days to close or were never closed.

![Dashboard page 2: DOT closure speed vs. long bus delays](images/dashboard_q2.png)

These results show association, not cause. Heavy traffic likely drives both complaints and delays.

## Architecture

```mermaid
flowchart LR
    A[NYC Open Data<br/>Socrata API] --> B[Cloud Functions<br/>+ Cloud Scheduler]
    B --> C[(BigQuery<br/>raw)]
    C --> D[dbt<br/>2 staging models]
    D --> E[dbt<br/>8 dimensions]
    D --> F[dbt<br/>2 fact tables]
    E --> F
    F --> G[BigQuery<br/>analysis tables]
    G --> H[Looker Studio<br/>dashboard]
```

| Source | Subset | Raw rows | Warehouse rows |
|---|---|---|---|
| [NYC 311 Service Requests](https://data.cityofnewyork.us/d/erm2-nwe9) | Agency = DOT | 1,556,114 | 1,524,296 |
| [DOE Bus Breakdown and Delays](https://data.cityofnewyork.us/d/ez4e-fazm) | Five boroughs, 2020 onward | 1,324,032 | 459,917 |

Data covers January 2020 to November 20, 2026.

## Dimensional model

Two Kimball star schemas share conformed date and borough dimensions, which is what makes the two sources comparable.

```mermaid
erDiagram
    dim_date ||--o{ fact_dot_request : "created, closed"
    dim_borough ||--o{ fact_dot_request : ""
    dim_complaint_type ||--o{ fact_dot_request : ""
    dim_request_profile ||--o{ fact_dot_request : ""
    dim_date ||--o{ fact_bus_delay : "occurred"
    dim_borough ||--o{ fact_bus_delay : ""
    dim_delay_reason ||--o{ fact_bus_delay : ""
    dim_delay_band ||--o{ fact_bus_delay : ""
    dim_trip_profile ||--o{ fact_bus_delay : ""
    dim_bus_vendor ||--o{ fact_bus_delay : ""
```

| Fact table | Grain | Measure |
|---|---|---|
| `fact_dot_request` | One row per DOT 311 service request | `days_to_close` |
| `fact_bus_delay` | One row per bus breakdown or delay report | `students_on_bus` |

**Design choices**
- **Definitions live in dimensions.** Flags such as `is_traffic_related` and `is_long_delay` can change without rebuilding a fact table.
- **Unknown members.** Unmatched values point to a `-1` row, so no fact rows are lost in joins.
- **Junk dimensions** group low-cardinality attributes and keep the fact tables narrow.

### dbt lineage

![dbt lineage graph from sources to facts](images/dbt_lineage.png)

## Problems solved

- **Overlapping loads.** Scheduled jobs sometimes started before the previous one finished, which created 60,003 duplicate rows and an equal number of missing records. I found it by comparing total and distinct IDs and checking monthly counts, then limited the function to one instance, lengthened the interval and reloaded. Remaining duplicates fell to about 0.02% and are removed in staging.
- **Inconsistent text fields.** 89 spellings of bus company names became 54 vendors, and 15 spellings of delay length became 6 ordered bands.
- **A seasonal false signal.** Slow DOT closure looked linked to fewer long delays. A within-month check showed the pattern was inconsistent and partly reflected the time of year, so I did not report it as an effect.

## Repository structure

```
models/project_work/
  staging/              Cleaning, type casting, deduplication
  marts/conformed/      dim_date, dim_borough
  marts/dot_311/        DOT request dimensions and fact
  marts/bus_breakdowns/ Bus delay dimensions and fact
analyses/               BigQuery queries behind the dashboard
macros/                 Custom schema naming
images/                 Dashboard and lineage screenshots
```

## Run it yourself

1. Load both sources into a BigQuery raw dataset. The Cloud Function loaders are not included in this repo.
2. In `models/project_work/staging/sources.yml`, set `database` and `schema` to your project and raw dataset.
3. Run:
   ```
   dbt deps
   dbt build --select project_work
   ```
4. Run the queries in `analyses/` in numbered order, replacing the project ID with yours.

## Limitations

- Borough is the only location both sources share, so results cannot be broken down by neighborhood or route.
- Bus delay reasons and lengths are self-reported by vendors.
- From fall 2026, the bus source records most incidents twice (old and new formats), so September 2026 bus counts are inflated.
- There are almost no bus reports for April to August 2020 (school closures) and none for July to August 2026.

## Author

**David Herrera**, M.S. Business Analytics, Baruch College (Zicklin)
[LinkedIn](https://linkedin.com/in/davidherrera-) · [Portfolio](https://github.com/David-Herrera-ccny/Projects)
