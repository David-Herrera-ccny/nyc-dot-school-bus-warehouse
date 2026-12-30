-- This creates one row per school day per borough with the count of traffic-related DOT requests and traffic-caused bus delays that day. Labels each day High- or Low- complaint against that borough's median daily request count within the same school year.

CREATE OR REPLACE TABLE `cis9440-davidherrera.nyc_project_analysis.school_day_grid` AS
WITH grid AS (
  SELECT d.date_key, d.full_date, d.year_month, d.school_year, b.borough_key, b.borough
  FROM `cis9440-davidherrera.nyc_project_warehouse_marts.dim_date` AS d
  CROSS JOIN `cis9440-davidherrera.nyc_project_warehouse_marts.dim_borough` AS b
  WHERE d.is_school_day
    AND b.borough_key != '-1'
),

dot AS (
  SELECT
    f.created_date_key AS date_key,
    f.borough_key,
    COUNT(*) AS traffic_requests
  FROM `cis9440-davidherrera.nyc_project_warehouse_marts.fact_dot_request` AS f
  JOIN `cis9440-davidherrera.nyc_project_warehouse_marts.dim_complaint_type` AS ct
    ON f.complaint_type_key = ct.complaint_type_key
  WHERE ct.is_traffic_related
  GROUP BY 1, 2
),

bus AS (
  SELECT
    f.occurred_date_key AS date_key,
    f.borough_key,
    COUNT(*) AS traffic_delays
  FROM `cis9440-davidherrera.nyc_project_warehouse_marts.fact_bus_delay` AS f
  JOIN `cis9440-davidherrera.nyc_project_warehouse_marts.dim_delay_reason` AS r
    ON f.delay_reason_key = r.delay_reason_key
  WHERE r.is_traffic_caused
  GROUP BY 1, 2
),

daily AS (
  SELECT
    g.*,
    COALESCE(dot.traffic_requests, 0) AS traffic_requests,
    COALESCE(bus.traffic_delays, 0) AS traffic_delays
  FROM grid AS g
  LEFT JOIN dot USING (date_key, borough_key)
  LEFT JOIN bus USING (date_key, borough_key)
)

SELECT
  *,
  PERCENTILE_CONT(traffic_requests, 0.5) OVER (PARTITION BY borough_key, school_year) AS borough_median_requests,

  -- Days equal to the median are labeled as Low
  IF(traffic_requests > PERCENTILE_CONT(traffic_requests, 0.5) OVER (PARTITION BY borough_key, school_year),
    'High-complaint day', 'Low-complaint day') AS complaint_day_group
FROM daily;
