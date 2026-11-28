// Keyboard shortcuts for the review app: P = pond, N = not pond,
// U = unclear, Enter = next. Each key clicks its button, so Shiny sees the
// same input as a mouse click.
const reviewKeys = {
  p: "pond",
  n: "not_pond",
  u: "unclear",
  Enter: "next_pond",
};

document.addEventListener("keydown", (event) => {
  // Leave browser shortcuts (Cmd+P, Ctrl+N) alone, and ignore a held key.
  if (event.metaKey || event.ctrlKey || event.altKey || event.repeat) {
    return;
  }
  const key = event.key.length === 1 ? event.key.toLowerCase() : event.key;
  const button = document.getElementById(reviewKeys[key]);
  if (button) {
    // Stop Enter from also clicking the button that has focus.
    event.preventDefault();
    button.click();
  }
});
