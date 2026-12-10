const reportTargets = JSON.parse(
  document.getElementById("report-targets").textContent,
);
document.querySelectorAll("[data-report-scope]").forEach((radio) =>
  radio.addEventListener("change", () => {
    const select = document.querySelector("[data-report-target]");
    select.replaceChildren(
      ...reportTargets[radio.value].map(
        (target) => new Option(target.Name, target.Id),
      ),
    );
    document.getElementById("target-label").textContent = radio.value;
  }),
);
