SELECT count() AS google_referred_sessions,
       uniqExact(browser_id) AS browsers,
       countIf(accepted_at >= landed_at) AS sessions_with_request,
       uniqExactIf(browser_id, accepted_at >= landed_at) AS requesting_browsers
FROM (
    SELECT distinct_id AS browser_id, properties.$session_id AS visit,
           minIf(timestamp, event = '$pageview') AS landed_at,
           argMinIf(properties.$referring_domain, timestamp, event = '$pageview') AS referrer,
           countIf(event = '$pageview' AND
              (notEmpty(properties.gclid) OR notEmpty(properties.utm_medium)
               OR position(properties.$current_url, 'gclid=') > 0)) AS tagged,
           maxIf(timestamp, event = 'testflight_request_accepted') AS accepted_at
    FROM events
    WHERE event IN ('$pageview', 'testflight_request_accepted')
      AND properties.$host IN ('shotmats.com', 'www.shotmats.com')
      AND notEmpty(properties.$session_id)
      AND timestamp >= toStartOfDay(now(), 'America/Los_Angeles') - INTERVAL 28 DAY
      AND timestamp < toStartOfDay(now(), 'America/Los_Angeles')
    GROUP BY browser_id, visit
)
WHERE referrer IN ('google.com', 'www.google.com') AND tagged = 0
