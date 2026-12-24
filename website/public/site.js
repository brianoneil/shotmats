const menu = document.querySelector(".menu");
const destinations = document.querySelector(".destinations");
function setMenu(open) {
  menu.setAttribute("aria-expanded", String(open));
  destinations.classList.toggle("expanded", open);
}
menu.addEventListener("click", () => setMenu(menu.getAttribute("aria-expanded") !== "true"));
document.addEventListener("click", event => {
  if (!menu.contains(event.target)) setMenu(false);
});
document.addEventListener("focusin", event => {
  if (!destinations.contains(event.target) && event.target !== menu) setMenu(false);
});
document.addEventListener("keydown", event => {
  if (event.key === "Escape" && destinations.classList.contains("expanded")) {
    setMenu(false);
    menu.focus();
  }
});
const dialog = document.querySelector("#download-dialog");
dialog.querySelector('a[href$="#invites"]').onclick = () => dialog.close();
const form = dialog.querySelector("form");
const title = dialog.querySelector("#invite-title");
const initialTitle = title.textContent;
const receipt = dialog.querySelector(".receipt");
const submit = form.querySelector("button");
const error = form.querySelector('[role="alert"]');
document.querySelectorAll("[data-open-download]").forEach(button => {
  button.addEventListener("click", () => dialog.showModal());
});
dialog.querySelector(".dismiss").onclick = () => dialog.close();
receipt.querySelector("button").onclick = () => dialog.close();
dialog.addEventListener("close", () => {
  if (!receipt.hidden) {
    title.textContent = initialTitle;
    form.reset();
    receipt.hidden = true;
    form.hidden = false;
  }
});
form.addEventListener("submit", async event => {
  event.preventDefault();
  if (submit.disabled) return;
  const label = submit.textContent;
  submit.disabled = true;
  submit.textContent = submit.dataset.sending;
  error.hidden = true;
  const body = JSON.stringify(Object.fromEntries(new FormData(form)));
  const fields = form.querySelectorAll("input");
  fields.forEach(input => input.disabled = true);
  try {
    const response = await fetch(form.action, {
      method: "POST", headers: { "Content-Type": "application/json" }, body,
      signal: AbortSignal.timeout(15000),
    });
    if (response.status !== 204) {
      throw new Error(response.status === 400 ? "invalid" : response.status === 429 ? "busy" : "failure");
    }
    form.hidden = true;
    receipt.hidden = false;
    document.dispatchEvent(new Event("invite-request-accepted"));
    title.textContent = title.dataset.success;
    title.focus();
  } catch (reason) {
    error.textContent = error.dataset[reason.message] || error.dataset.failure;
    error.hidden = false;
  } finally {
    fields.forEach(input => input.disabled = false);
    submit.textContent = label;
    submit.disabled = false;
  }
});

const demo = document.querySelector(".comparison");
if (demo) {
  const steps = demo.querySelectorAll("button");
  steps.forEach(button => button.addEventListener("click", () => {
    demo.dataset.stage = button.value;
    steps.forEach(step => step.setAttribute("aria-pressed", String(step === button)));
    demo.querySelector("figcaption").textContent = button.dataset.caption;
  }));
}

function revealAnswer() {
  const target = document.getElementById(location.hash.slice(1));
  if (target instanceof HTMLDetailsElement) target.open = true;
}
window.addEventListener("hashchange", revealAnswer);
revealAnswer();
document.querySelectorAll(".asset-card img").forEach(image => {
  function dimensions() {
    const size = document.createElement("small");
    size.textContent = image.naturalWidth + " × " + image.naturalHeight + " · " + image.src.split(".").pop().toUpperCase();
    image.parentElement.append(size);
  }
  if (image.naturalWidth) dimensions();
  else image.addEventListener("load", dimensions, { once: true });
});

// Keep the MP4 off the critical path. The link still works without JavaScript.
const film = document.querySelector("#film");
if (film && typeof film.showModal === "function") {
  const link = document.querySelector(".film-link");
  const player = film.querySelector("video");
  link.addEventListener("click", event => {
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    film.showModal();
    if (!player.src) player.src = link.href;
    player.play().catch(() => {
      // Native controls remain available if the browser requires another tap.
      if (player.error) film.querySelector("a").hidden = false;
    });
  });
  film.querySelector("button").onclick = () => film.close();
  film.addEventListener("click", event => {
    if (event.target === film) film.close();
  });
  film.addEventListener("close", () => {
    player.pause();
    player.currentTime = 0;
  });
}
