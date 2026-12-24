SELECT {{dimension}}, sum(clicks) AS total_clicks, sum(impressions) AS total_impressions,
       round(100.0 * sum(clicks) / nullIf(sum(impressions), 0), 2) AS ctr_pct,
       round(sum(position * impressions) / nullIf(sum(impressions), 0), 2) AS avg_position
FROM {{dimension_table}}
WHERE toDate(date) >= toDate('{{start}}') AND toDate(date) < toDate('{{end}}')
GROUP BY {{dimension}}
ORDER BY total_impressions DESC, total_clicks DESC
LIMIT 50
