document
  .querySelectorAll("[data-open-dialog]")
  .forEach((button) =>
    button.addEventListener("click", () =>
      document.getElementById(button.dataset.openDialog).showModal(),
    ),
  );
document
  .querySelectorAll("[data-close-dialog]")
  .forEach((button) =>
    button.addEventListener("click", () => button.closest("dialog").close()),
  );
document
  .querySelectorAll('dialog[data-open="true"]')
  .forEach((dialog) => dialog.showModal());
