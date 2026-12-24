(() => {
  const token = "phc_ySknydtfBmkT79UthMYpUkLsaKkRj6JhomY5CvZuZ5PK";
  let client;
  window.shotMatsFlags = {
    isEnabled(key, fallback = false) {
      return client?.isFeatureEnabled(key) ?? fallback;
    },
  };

  if (!token || !["shotmats.com", "www.shotmats.com"].includes(location.hostname)) return;

  // Only queue known actions. Never send a mailto URL, element text or form data.
  const pending = [];
  function capture(name) {
    if (client) client.capture(name);
    else if (pending.length < 20) pending.push(name);
  }
  document.addEventListener("invite-request-accepted", () => capture("testflight_request_accepted"));
  document.addEventListener("click", (event) => {
    const target = event.target;
    let name;
    if (target.closest("[data-open-download]")) name = "testflight_invite_opened";
    else if (target.closest('#download-dialog a[href^="mailto:"]')) name = "testflight_email_clicked";
    else if (target.closest('a[href^="https://apps.apple.com/"]')) name = "app_store_clicked";
    else return;
    capture(name);
  });

  const sdk = document.createElement("script");
  sdk.src = "https://us-assets.i.posthog.com/static/array.js";
  sdk.onload = () => {
    if (!window.posthog?.init) return;
    client = window.posthog.init(token, {
      api_host: "https://us.i.posthog.com",
      defaults: "2025-11-30",
      autocapture: false,
      capture_pageview: true,
      capture_pageleave: true,
      disable_session_recording: true,
      disable_surveys: true,
      disable_heatmaps: true,
      person_profiles: "never",
      respect_dnt: true,
      mask_all_text: true,
      mask_all_element_attributes: true,
    });
    client.onFeatureFlags(() => window.dispatchEvent(new Event("shotmats:flags")));
    for (const name of pending.splice(0)) client.capture(name);
  };
  document.head.append(sdk);
})();
