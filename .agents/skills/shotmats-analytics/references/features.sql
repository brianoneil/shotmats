SELECT properties.$os AS platform, properties.background AS background,
       properties.frame AS frame, properties.destination AS destination,
       count() AS exports, uniqExact(distinct_id) AS installations
FROM events WHERE event = 'export_completed' AND timestamp >= now() - INTERVAL 30 DAY
AND coalesce(properties.debug_build, false) = false
GROUP BY 1,2,3,4 ORDER BY exports DESC LIMIT 50
