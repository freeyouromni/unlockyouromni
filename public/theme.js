// Follows the system until someone picks the other theme.
const root = document.documentElement;
const system = matchMedia("(prefers-color-scheme: dark)");
const systemTheme = () => (system.matches ? "dark" : "light");

function apply() {
  const theme = localStorage.getItem("theme") ?? systemTheme();
  root.dataset.theme = theme;
  for (const meta of document.querySelectorAll('meta[name="theme-color"]')) {
    meta.content = theme === "dark" ? "#20223f" : "#070716";
  }
}

function toggle() {
  const next = root.dataset.theme === "dark" ? "light" : "dark";
  if (next === systemTheme()) localStorage.removeItem("theme");
  else localStorage.setItem("theme", next);
  apply();
}

apply();
system.addEventListener("change", apply);

document.addEventListener("click", async (event) => {
  const button = event.target.closest(".theme");
  if (!button) return;

  const still = matchMedia("(prefers-reduced-motion: reduce)").matches;
  if (still || !document.startViewTransition) return toggle();

  const box = button.getBoundingClientRect();
  const x = box.x + box.width / 2;
  const y = box.y + box.height / 2;
  const radius = Math.hypot(Math.max(x, innerWidth - x), Math.max(y, innerHeight - y));

  await document.startViewTransition(toggle).ready;
  root.animate(
    { clipPath: [`circle(0 at ${x}px ${y}px)`, `circle(${radius}px at ${x}px ${y}px)`] },
    {
      duration: 600,
      easing: "cubic-bezier(0.32, 0.72, 0, 1)",
      pseudoElement: "::view-transition-new(root)",
    },
  );
});
