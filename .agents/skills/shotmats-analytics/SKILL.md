---
name: shotmats-analytics
description: Answer ShotMats product questions with live PostHog data, and Google Search Console reports, including search discovery, usage, TestFlight interest, activation, export reliability, feature adoption, retention and release comparisons. Use for analysis and investigation. Follow AGENTS.md separately when changing tracking.
---

# ShotMats analytics

Run from the repository root with the authenticated hog CLI. Confirm posthog.json targets US project 843374. Use aggregate, read-only queries. Never put credentials, raw identifiers, URLs with query strings or user content in reports. If access fails, report the error and distinguish code coverage from observed usage.

Start with the coverage query to check event availability, platform, build and first observed dates. Then run or adapt the relevant query.

```sh
q=.agents/skills/shotmats-analytics/references
hog query run "$(cat "$q/coverage.sql")"
hog query run "$(cat "$q/weekly.sql")"
hog query run "$(cat "$q/features.sql")"
hog query run "$(cat "$q/cohorts.sql")"
```

## Google Search discovery

Google Search Console is connected through PostHog. Check current sync health before reporting SEO metrics. These project-specific calls are read-only.

```sh
hog api call external-data-sources-jobs '{"id":"01a2a9a8-11bc-0000-aa49-ae6176828212","limit":30}'
hog api call external-data-schemas-list '{"compact":false,"search":"search_analytics_by_"}'
```

- If the source changes, find GoogleSearchConsole via `hog api call external-data-sources-list '{}'`. Match enabled schema IDs to that source. Check job errors, completion times and table registration. A successful empty first import may have no table. Zero rows in a later incremental job only describes that batch. Never substitute zeros for unavailable search data. Use a provided Search Console Performance export if necessary.
- Read the registered table names from schema metadata and verify the columns with a LIMIT 0 query. Use the SQL templates in references with the actual qualified table names and ISO Pacific dates for {{start}} inclusive and {{end}} exclusive. Run the substituted SQL with `hog query run`. Confirm date coverage first with min(date), max(date) and uniqExact(date). Default to 28 days ending on the latest complete reported day. Label short history and gaps.
- For search-totals.sql set {{date_table}} to the registered search_analytics_by_date table. For search-breakdown.sql pair {{dimension_table}} with {{dimension}} using search_analytics_by_query → query, by_page → page, by_query_page → query, page, by_country → country, by_device → device or by_search_appearance → searchAppearance. For page use splitByChar('#', splitByChar('?', page)[1])[1] in both SELECT and GROUP BY to remove fragments and query strings. Verify field names against live columns. Never interpolate arbitrary user input.
- Use the date table for totals. Query rows can omit anonymized searches. Calculate CTR from total clicks divided by impressions and weight mean position by impressions. Do not sum across breakdown tables. Compare only matching date ranges. For ranking opportunities filter on weighted position before the top 50 limit.

Run `hog query run "$(cat .agents/skills/shotmats-analytics/references/google-referrals.sql)"` for Google.com referral sessions with accepted invite requests. Adjust the default 28-day window to match the report. This proxy uses the first observed page view in the window and excludes campaign-tagged visits with a medium or gclid. It can include non-search Google traffic and miss regional Google domains, blocked analytics and hidden referrers. Compare aggregate counts side by side. Never assign a specific keyword to an individual request or treat Search Console clicks as tracked sessions.

## Interpret the result

- Default to seven complete UTC days for weekly usage. Compare with the preceding seven complete days. State dates, timezone, counts, denominators and any exclusions. Use common observation windows for release comparisons. Check hasMore and query limits before claiming totals.
- Count distinct_id as installations in the app and browser IDs on the web. Keep these populations separate. Reinstalls, resets and multiple devices can change counts. Never infer a website-to-install conversion rate or link identities.
- Lead with distinct installations completing an export. Active means importing or completing an export. Power means completing exports on at least three separate UTC dates in the week. Success percentage is completed / (completed + failed). Report cancellations separately. An unmatched start is unknown. Never turn a zero denominator or missing instrumentation into a rate.
- cohorts.sql uses first observed schema 2 install and first observed successful export per installation across history. Divide activated_in_24h by eligible_installs for activation within 24 hours. Divide retained by eligible_activated for another completion 7 to under 14 days after activation. Both use rolling 30-day cohorts with fully elapsed follow-up. For version analysis, assign version at cohort entry and allow outcomes after updates.
- features.sql ranks combinations. For a single dimension, regroup the raw events by that property before counting distinct installations. Compare selection events with completed export settings to distinguish exploration from actual output.
- Investigate changes by checking event coverage and volume first, then segment by properties.$os, properties.$app_version, properties.$app_build, destination or error_category. Check release dates against tags and source history. Report uncertainty with small samples. Separate hypotheses from observed facts.

## Event dictionary

Apple schema 2 adds analytics_schema to lifecycle and custom events. Opted-in debug builds set debug_build. Legacy imports and starts lack the marker and legacy installations may include tests. Check coverage before comparing periods. Use ShotMat/ShotMatApp.swift for field definitions and the editor, Mac preview and media service callbacks for outcomes.

| Event | Meaning |
|---|---|
| Application Installed | SDK install observation, independent of store downloads |
| screenshots_imported | Successful editor addition, image_count is the batch size |
| background_changed, shadow_changed | Background type switch or shadow enabled toggle |
| device_frame_changed | Manual frame selection including finish changes, frame ID and affected image_count. Single changes include source orientation |
| layout_changed | Change in aspect, output_mode, alignment or scale_mode |
| preset_applied | Tap on a built-in solid or gradient swatch, including repeated taps |
| export_started | One explicit editor or Mac preview action. destination is files, share, photos or copy. image_count counts inputs, output_count counts expected PNGs. Includes background, frame (mixed for multiple models), shadow_enabled and layout at start |
| export_completed | Files written, Photos save returned, clipboard write or system share success. iOS copy means clipboard assignment. Sharing does not prove recipient delivery |
| export_cancelled, export_failed | Cancellation or failure with a bounded error_category on failures. All outcomes include start fields and duration_ms including time spent in system dialogs |
| $pageview, $pageleave | Website SDK activity, subject to blocking and Do Not Track |
| testflight_invite_opened, testflight_request_accepted | Invite button click and successful form response. Repeats can receive success. Neither counts approvals, unique requests or actual installs |
| testflight_email_clicked, app_store_clicked | Legacy mail link or App Store outbound click when such links exist |

Drag-out and Shortcuts are outside the explicit export funnel. Automatic frame matching is reflected in export settings. Style resets may change several settings. Autosaved preferences are not projects. For new questions, inspect website/public/analytics.js and the relevant Swift capture sites before selecting properties.
