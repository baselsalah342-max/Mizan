# FE-03 design reconciliation

Reference: approved PDF pages 9, 10 and 17, inspected visually with pdftoppm.

- Follow the assigned shared SampleData contracts where PDF values conflict: CLOG is Non-compliant, AMBK is EGP 31.20 in Financial services, GZCM is in Materials. Seven shared stocks replace the PDF's eight displayed rows / claimed 124 records; there is no fictitious pagination.
- Rule counts are computed from SampleData.Rules, including all four rules passing for LXTL and AMBK. Overall status is a distinct ruling: LXTL's activities remain under review and AMBK's conventional banking is prohibited. Do not derive status solely from financial rule counts.
- PDF NDFD activity shares sum to 98%; the illustrative breakdown uses 71% packaged foods, 26% dairy and 3% interest income to total 100%.
- Dashboard PDF totals conflict with its attention rows and other portfolio screens. Use an explicitly illustrative seven-holding snapshot, computing all values and counts from quantities and shared prices. Portfolio IDs/names follow the assigned three-portfolio contract. The lead may align this snapshot with FE-04 after integration. The PDF's open-alert metric is replaced with a computed needs-attention count to avoid an unsupported alert total; Open alerts navigation remains.
- Report navigation is labeled Preview report because no download occurs on this page. It targets the assigned single Stock scope and canonical ticker. Add to portfolio targets the assigned demo modal route; both destinations are integrated by other workers.
- Financial rings show measured / limit from outside in and cap their visible arc at 100%; the table retains uncapped values and explicit Pass/Fail text. Equality passes because the rules say "at most".
