-- Sorts complete borough-months with bus service into thirds within each school year by the 90th percentile days to close (closed traffic-related requests), then joins back to bus reports to count long delays and delay-reason mix per third.

CREATE OR REPLACE TABLE `cis9440-davidherrera.nyc_project_analysis.closure_speed_thirds` AS
WITH thirds AS (
  SELECT
    year_month,
    borough,
    p90_days_to_close,
    NTILE(3) OVER (
      PARTITION BY IF(CAST(SUBSTR(year_month, 6, 2) AS INT64) >= 9,
                      CAST(SUBSTR(year_month, 1, 4) AS INT64),
                      CAST(SUBSTR(year_month, 1, 4) AS INT64) - 1)
      ORDER BY p90_days_to_close, year_month, borough) -- 1 = fast, 3 = slow
    AS closure_speed_third
  FROM `cis9440-davidherrera.nyc_project_analysis.borough_month`
  WHERE p90_days_to_close IS NOT NULL
    AND is_complete_month
    AND bus_reports > 0
)


SELECT
  t.closure_speed_third,
  CASE
    t.closure_speed_third
    WHEN 1 THEN 'Fast'
    WHEN 2 THEN 'Middle'
    ELSE 'Slow'
    END AS closure_speed_label,
  r.reason_category,
  COUNT(*) AS bus_reports,
  COUNTIF(db.is_long_delay) AS long_delays, -- Over 45 minutes
  COUNTIF(f.delay_band_key != '-1') AS banded_reports -- known delay band only
FROM thirds AS t
JOIN `cis9440-davidherrera.nyc_project_warehouse_marts.dim_date` AS d
  ON d.year_month = t.year_month
JOIN `cis9440-davidherrera.nyc_project_warehouse_marts.fact_bus_delay` AS f
  ON f.occurred_date_key = d.date_key
JOIN `cis9440-davidherrera.nyc_project_warehouse_marts.dim_borough` AS b
  ON b.borough_key = f.borough_key
  AND b.borough = t.borough
JOIN `cis9440-davidherrera.nyc_project_warehouse_marts.dim_delay_band` AS db
  ON db.delay_band_key = f.delay_band_key
JOIN `cis9440-davidherrera.nyc_project_warehouse_marts.dim_delay_reason` AS r
  ON r.delay_reason_key = f.delay_reason_key
GROUP BY 1, 2, 3;
