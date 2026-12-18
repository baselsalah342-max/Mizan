const activityRows = document.getElementById("activity-rows");
const activityTemplate = document.getElementById("activity-template");

document.getElementById("append-activity").addEventListener("click", () => {
  const index = activityRows.children.length;
  if (index >= 100) return;

  const row = activityTemplate.content.cloneNode(true);
  row.querySelectorAll("[name]").forEach((field) => {
    field.name = field.name.replace("INDEX", index);
  });
  const firstField = row.querySelector("input");
  activityRows.append(row);
  firstField.focus();
});
