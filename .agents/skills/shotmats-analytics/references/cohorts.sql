SELECT countIf(installed >= now() - INTERVAL 31 DAY AND installed <= now() - INTERVAL 24 HOUR) AS eligible_installs,
       countIf(installed >= now() - INTERVAL 31 DAY AND installed <= now() - INTERVAL 24 HOUR
          AND activated >= installed AND activated < installed + INTERVAL 24 HOUR) AS activated_in_24h,
       countIf(activated >= now() - INTERVAL 44 DAY AND activated <= now() - INTERVAL 14 DAY) AS eligible_activated,
       countIf(activated >= now() - INTERVAL 44 DAY AND activated <= now() - INTERVAL 14 DAY
          AND arrayExists(t -> t >= activated + INTERVAL 7 DAY AND t < activated + INTERVAL 14 DAY, exports)) AS retained
FROM (
 SELECT distinct_id, minIf(timestamp, event = 'Application Installed') AS installed,
        minIf(timestamp, event = 'export_completed') AS activated,
        groupArrayIf(timestamp, event = 'export_completed') AS exports
 FROM events WHERE event IN ('Application Installed','export_completed')
 AND toString(properties.analytics_schema) = '2'
 AND coalesce(properties.debug_build, false) = false
 GROUP BY distinct_id
)
