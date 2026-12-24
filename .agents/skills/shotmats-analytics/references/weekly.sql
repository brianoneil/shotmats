SELECT countIf(imports + exports > 0) AS active_installations,
       countIf(exports > 0) AS exporting_installations,
       countIf(export_days >= 3) AS power_installations,
       sum(exports) AS completed, sum(failed) AS failed_exports, sum(cancelled) AS cancellations,
       round(100.0 * sum(exports) / nullIf(sum(exports) + sum(failed), 0), 1) AS success_pct
FROM (
 SELECT distinct_id, countIf(event = 'screenshots_imported') AS imports,
        countIf(event = 'export_completed') AS exports,
        uniqExactIf(toDate(timestamp, 'UTC'), event = 'export_completed') AS export_days,
        countIf(event = 'export_failed') AS failed, countIf(event = 'export_cancelled') AS cancelled
 FROM events
 WHERE timestamp >= toStartOfDay(now(), 'UTC') - INTERVAL 7 DAY
   AND timestamp < toStartOfDay(now(), 'UTC')
   AND event IN ('screenshots_imported','export_completed','export_failed','export_cancelled')
   AND coalesce(properties.debug_build, false) = false
 GROUP BY distinct_id
)
