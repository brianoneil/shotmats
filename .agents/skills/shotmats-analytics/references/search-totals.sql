SELECT min(toDate(date)) AS first_day, max(toDate(date)) AS last_day,
       uniqExact(toDate(date)) AS days_present,
       sum(clicks) AS total_clicks, sum(impressions) AS total_impressions,
       round(100.0 * sum(clicks) / nullIf(sum(impressions), 0), 2) AS ctr_pct,
       round(sum(position * impressions) / nullIf(sum(impressions), 0), 2) AS avg_position
FROM {{date_table}}
WHERE toDate(date) >= toDate('{{start}}') AND toDate(date) < toDate('{{end}}')
HAVING count() > 0
