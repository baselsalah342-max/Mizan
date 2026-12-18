namespace Mizan.Data;

public sealed record StandardsView(IReadOnlyList<StaffRow> Versions, IReadOnlyList<StaffRow> Rules, IReadOnlyList<StaffRow> Rulings);
