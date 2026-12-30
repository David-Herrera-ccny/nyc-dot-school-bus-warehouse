-- Builds one row per borough-month with traffic-related DOT request counts and bus breakdown/delay counts side by side, so every borough-month metric reads from one table

CREATE OR REPLACE TABLE `cis9440-davidherrera.nyc_project_analysis.borough_month` AS
WITH dot AS (
  SELECT
    d.year_month,
    b.borough,
    COUNT(*) AS traffic_requests,

    -- Slow-closure: closed after more than 30 days OR not closed
    COUNTIF(f.days_to_close > 30 OR NOT rp.is_closed) AS slow_or_open_requests,

    -- Median and 90th percentile days to close, closed requests only
    APPROX_QUANTILES(IF(rp.is_closed, f.days_to_close, NULL), 100 IGNORE NULLS)[OFFSET(50)]
      AS median_days_to_close,
    APPROX_QUANTILES(IF(rp.is_closed, f.days_to_close, NULL), 100 IGNORE NULLS)[OFFSET(90)]
      AS p90_days_to_close
  FROM `cis9440-davidherrera.nyc_project_warehouse_marts.fact_dot_request` AS f
  JOIN `cis9440-davidherrera.nyc_project_warehouse_marts.dim_date` AS d
  ON f.created_date_key = d.date_key
  JOIN `cis9440-davidherrera.nyc_project_warehouse_marts.dim_borough` AS b
  ON f.borough_key = b.borough_key
  JOIN `cis9440-davidherrera.nyc_project_warehouse_marts.dim_complaint_type` AS ct
  ON f.complaint_type_key = ct.complaint_type_key
  JOIN `cis9440-davidherrera.nyc_project_warehouse_marts.dim_request_profile` AS rp
  ON f.request_profile_key = rp.request_profile_key
  WHERE ct.is_traffic_related
  AND f.borough_key != '-1'
  GROUP BY 1, 2
),

bus AS (
  SELECT
    d.year_month,
    b.borough,
    COUNT(*) AS bus_reports,
    COUNTIF(r.is_traffic_caused) AS traffic_caused_delays,
    COUNTIF(db.is_long_delay) AS long_delays, --Over 45 minutes
    COUNTIF(f.delay_band_key != '-1') AS banded_reports  --known delay band only
  FROM `cis9440-davidherrera.nyc_project_warehouse_marts.fact_bus_delay` AS f
  JOIN `cis9440-davidherrera.nyc_project_warehouse_marts.dim_date` AS d
  ON f.occurred_date_key = d.date_key
  JOIN `cis9440-davidherrera.nyc_project_warehouse_marts.dim_borough` AS b
  ON f.borough_key = b.borough_key
  JOIN `cis9440-davidherrera.nyc_project_warehouse_marts.dim_delay_reason` AS r
  ON f.delay_reason_key = r.delay_reason_key
  JOIN `cis9440-davidherrera.nyc_project_warehouse_marts.dim_delay_band` AS db
  ON f.delay_band_key = db.delay_band_key
  WHERE f.borough_key != '-1'
  GROUP BY 1, 2
)

SELECT
  year_month,
  borough,
  dot.traffic_requests,
  dot.slow_or_open_requests,
  dot.median_days_to_close,
  dot.p90_days_to_close,

  -- Months with no bus data (summer) show 0, not NULL
  COALESCE(bus.bus_reports, 0) AS bus_reports,
  COALESCE(bus.traffic_caused_delays, 0) AS traffic_caused_delays,
  COALESCE(bus.long_delays, 0) AS long_delays,
  COALESCE(bus.banded_reports, 0) AS banded_reports,

  SAFE_DIVIDE(bus.traffic_caused_delays, dot.traffic_requests) AS traffic_delay_rate,
  SAFE_DIVIDE(dot.slow_or_open_requests, dot.traffic_requests) AS slow_closure_share,
  SAFE_DIVIDE(bus.traffic_caused_delays, bus.bus_reports) AS traffic_caused_share,
  SAFE_DIVIDE(bus.long_delays, bus.banded_reports) AS long_delay_share,

  -- 30-day rule: month ended >= 30 days before the 2026-11-20 load
  LAST_DAY(PARSE_DATE('%Y-%m', year_month)) <= DATE_SUB(DATE '2026-11-20', INTERVAL 30 DAY)
    AS is_complete_month
FROM dot
FULL OUTER JOIN bus USING (year_month, borough);
