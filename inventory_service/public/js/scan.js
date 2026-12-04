// Auto-focus scan fields, submit on Enter
document.addEventListener("DOMContentLoaded", () => {
  document.querySelectorAll("input.scan-input").forEach((el) => {
    el.addEventListener("keydown", (e) => {
      if (e.key === "Enter") {
        e.preventDefault();
        const form = el.closest("form");
        if (form) form.submit();
      }
    });
  });
});