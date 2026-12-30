-- Non chart query, robustness check. This re-creates the school-year closure-speed thirds from borough_month and compares the long-delay share of the Fast and Slow thirds within each calendar month, with the number of borough-months behind each share

WITH t AS (
  SELECT
    year_month,
    borough,
    long_delays,
    banded_reports,
    NTILE(3) OVER (
      PARTITION BY IF(CAST(SUBSTR(year_month, 6, 2) AS INT64) >= 9,
                      CAST(SUBSTR(year_month, 1, 4) AS INT64),
                      CAST(SUBSTR(year_month, 1, 4) AS INT64) - 1)
      ORDER BY p90_days_to_close, year_month, borough
    ) AS third
  FROM `cis9440-davidherrera.nyc_project_analysis.borough_month`
  WHERE is_complete_month
    AND p90_days_to_close IS NOT NULL
    AND bus_reports > 0
)

SELECT
  SUBSTR(year_month, 6, 2) AS month,
  ROUND(SAFE_DIVIDE(SUM(IF(third = 1, long_delays, 0)),
                    SUM(IF(third = 1, banded_reports, 0))),
3) AS fast_share,
  ROUND(SAFE_DIVIDE(SUM(IF(third = 3, long_delays, 0)),
                    SUM(IF(third = 3, banded_reports, 0))),
3) AS slow_share,
  COUNTIF(third = 1) AS fast_bm,
  COUNTIF(third = 3) AS slow_bm
FROM t
GROUP BY 1
ORDER BY 1;
