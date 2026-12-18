const reportTargets = JSON.parse(document.getElementById("report-targets").textContent);
const targetSelect = document.querySelector("[data-report-target]");
const targetLabel = document.getElementById("target-label");
const emptyTargets = document.getElementById("report-empty-targets");

document.querySelectorAll("[data-report-scope]").forEach((radio) => {
  radio.addEventListener("change", () => {
    const targets = reportTargets[radio.value];
    targetSelect.replaceChildren(
      new Option("Choose a target", ""),
      ...targets.map((target) => new Option(target.Name, radio.value + ":" + target.Id)),
    );
    targetLabel.textContent = radio.value;
    emptyTargets.hidden = targets.length !== 0;
  });
});
