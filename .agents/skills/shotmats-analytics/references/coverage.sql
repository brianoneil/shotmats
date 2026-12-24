SELECT event, properties.$os AS platform, properties.$app_version AS version,
       properties.$app_build AS build, properties.analytics_schema AS schema_version,
       min(timestamp) AS first_seen, max(timestamp) AS last_seen,
       count() AS events_seen, uniqExact(distinct_id) AS ids
FROM events
WHERE timestamp >= now() - INTERVAL 30 DAY AND coalesce(properties.debug_build, false) = false
GROUP BY 1,2,3,4,5 ORDER BY events_seen DESC LIMIT 100
