import argparse
import html
import http.cookiejar
import os
import re
import secrets
import ssl
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import build_opener, HTTPRedirectHandler, HTTPSHandler, HTTPCookieProcessor, Request

class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None

parser = argparse.ArgumentParser(description="Check Mizan account flows against a fresh, disposable SQL Server database.")
parser.add_argument("--dll", default="bin/Debug/net10.0/Mizan.dll")
parser.add_argument("--port", type=int, default=5225)
parser.add_argument("--production", action="store_true", help="Use Production and the local ASP.NET HTTPS certificate.")
parser.add_argument('--localdb-alerts', action='store_true', help='Exercise SQL-generated alerts in the disposable Windows LocalDB database.')
options = parser.parse_args()
connection = os.environ.get("ConnectionStrings__Mizan", "")
if not re.search(r"(?:^|;)\s*(?:Database|Initial Catalog)\s*=\s*MizanAuthVerification[A-Za-z0-9_]*(?:;|$)", connection, re.IGNORECASE):
    parser.error("Set ConnectionStrings__Mizan to a new database named MizanAuthVerification followed by an optional suffix.")

if options.localdb_alerts and not re.search(
    r"(?:^|;)\s*(?:Server|Data Source)\s*=\s*\(localdb\)\\MSSQLLocalDB(?:;|$)", connection, re.IGNORECASE
):
    parser.error("--localdb-alerts requires the default Windows LocalDB server in the connection string.")

os.environ["ASPNETCORE_ENVIRONMENT"] = "Production" if options.production else "Development"
os.environ["Logging__EventLog__LogLevel__Default"] = "None"
base = f"https://localhost:{options.port}" if options.production else f"http://127.0.0.1:{options.port}"
dll = options.dll
checks = 0
tag = secrets.token_hex(4)
email = lambda role: f"{role}-{tag}@test.example"
password = secrets.token_urlsafe(24)
new_password = secrets.token_urlsafe(24)

def client():
    handlers = [NoRedirect(), HTTPCookieProcessor(http.cookiejar.CookieJar())]
    if options.production:
        # This harness only connects to its own loopback server with a development certificate.
        handlers.append(HTTPSHandler(context=ssl._create_unverified_context()))
    return build_opener(*handlers)

def check(browser, path, status=200, *, fields=None, contains=None, redirect=None, attachment=False):
    global checks
    request = Request(base + path, data=urlencode(fields).encode() if fields is not None else None)
    try:
        response = browser.open(request, timeout=10)
    except HTTPError as exc:
        response = exc
    with response:
        body = response.read().decode()
        assert response.code == status, (path, response.code, re.findall(r"<li>(.*?)</li>|validation-for[^>]*>(.*?)</span>", body))
        if contains:
            assert contains in body, (path, contains, re.findall(r"<li>(.*?)</li>|validation-for[^>]*>(.*?)</span>", body))
        if redirect:
            assert response.headers.get("Location", "").startswith(redirect), (path, response.headers.get("Location"))
        if options.production and status == 302 and path == "/Account/Login":
            cookie = next(item for item in response.headers.get_all("Set-Cookie", []) if item.startswith("Mizan.Account="))
            assert "; secure" in cookie.lower(), "Production account cookie is missing Secure"
        checks += 1
        if attachment:
            assert response.headers.get("Content-Disposition", "").startswith("attachment; filename=")
            assert "no-store" in response.headers.get("Cache-Control", "")
        return response.headers["Location"] if redirect else body

def token(body):
    return html.unescape(re.search(r'name="__RequestVerificationToken"[^>]*value="([^"]+)"', body).group(1))

def post(browser, path, form, fields, status=200, **expected):
    return check(browser, path, status, fields={"__RequestVerificationToken": token(form), **fields}, **expected)

def login(browser, who, pwd=password, *, home=None):
    form = check(browser, "/Account/Login")
    return post(browser, "/Account/Login", form, {"Input.Email": who, "Input.Password": pwd},
                302 if home else 200, redirect=home, contains=None if home else "The email or password is incorrect")

def provision(browser, who, role):
    form = check(browser, "/Admin/Users?invite=true", contains="Initial password")
    return post(browser, "/Admin/Users?handler=Save", form,
                {"Input.Name": f"Integration {who}", "Input.Email": email(who), "Input.Role": role, "Input.InitialPassword": password},
                302, redirect="/Admin/Users")

def user_id(browser, who):
    body = check(browser, "/Admin/Users?" + urlencode({"Search": email(who)}), contains=email(who))
    return re.search(r'name="id" value="(\d+)"', body).group(1)

def open_trade(browser, portfolio_id, ticker="NDFD"):
    path = f"/Portfolios/Details?id={portfolio_id}&add=true&ticker={ticker}"
    form = check(browser, path, contains="Record a transaction")
    request = re.search(r'name="Input.RequestId"[^>]*value="([^"]+)"', form).group(1)
    selected = re.search(r'<option[^>]*value="(\d+)"[^>]*selected[^>]*>', form)
    if selected is None:
        selected = re.search(r'<option selected="selected" value="(\d+)">', form)
    assert selected is not None, f"{ticker} should be preselected"
    time = re.search(r'name="Input.TradedAt"[^>]*value="([^"]+)"', form).group(1)
    fields = {"Input.RequestId": request, "Input.StockId": selected.group(1), "Input.TradedAt": html.unescape(time),
              "Input.Type": "BUY", "Input.Quantity": "5.25", "Input.UnitPrice": "10.125"}
    return form, fields

def exercise_portfolios(investor, other_investor, admin):
    for browser in (investor, other_investor):
        check(browser, "/Portfolios", contains="No portfolios yet")

    owner_form = check(investor, "/Portfolios?create=true&ticker=NDFD")
    create = {"Name": "Owned Income", "InvestorId": 1, "OwnerUserId": 1}
    post(investor, "/Portfolios?handler=Create&ticker=NDFD", owner_form, create,
         302, redirect="/Portfolios/Details")
    post(investor, "/Portfolios?handler=Create", owner_form, create,
         contains="already have a portfolio with that name")
    listing = check(investor, "/Portfolios?InvestorId=1", contains="Owned Income")
    portfolio_id = re.search(r'/Portfolios/Details\?id=(\d+)', listing).group(1)
    details = f"/Portfolios/Details?id={portfolio_id}"
    check(other_investor, "/Portfolios?InvestorId=1", contains="No portfolios yet")
    check(other_investor, details + "&add=true", 404)
    check(admin, details, 403)
    outsider = check(other_investor, "/Investor")
    check(investor, "/Portfolios/Details?id=2147483647", 404)

    form, fields = open_trade(investor, portfolio_id)
    post(other_investor, details + "&InvestorId=1", outsider, {**fields, "InvestorId": 1}, 404)
    check(investor, details, contains="No transactions recorded.")
    post(investor, details, form, {**fields, "Input.Quantity": "5.25001"},
         contains="Use up to four decimal places.")
    post(investor, details, form, {**fields, "Input.TradedAt": "2000-01-01T00:00:00"},
         contains="on or after the portfolio opening")
    post(investor, details, form, {**fields, "Input.TradedAt": "2099-01-01T00:00:00"},
         contains="cannot be in the future")
    with ThreadPoolExecutor(max_workers=2) as workers:
        retries = [workers.submit(post, investor, details, form, fields, 302, redirect=details) for _ in range(2)]
        for retry in retries:
            retry.result()
    saved = check(investor, details, contains="10.125")
    assert saved.count("<td>Buy</td>") == 1, "Replayed form inserted a second buy"
    post(investor, details, form, {**fields, "Input.UnitPrice": "11.00"},
         contains="already recorded a different trade")

    form, fields = open_trade(investor, portfolio_id)
    post(investor, details, form, {**fields, "Input.Quantity": "4.75", "Input.UnitPrice": "20"},
         302, redirect=details)
    check(investor, details, contains="14.8156")
    form, fields = open_trade(investor, portfolio_id)
    post(investor, details, form, {**fields, "Input.Type": "SELL", "Input.Quantity": "10.01"},
         contains="cannot sell more than you hold")
    post(investor, details, form, {**fields, "Input.Type": "SELL", "Input.Quantity": "2"},
         302, redirect=details)
    check(investor, details, contains="14.8156")

    form, fields = open_trade(investor, portfolio_id)
    post(investor, details, form, {**fields, "Input.Type": "SELL", "Input.Quantity": "8"},
         302, redirect=details)
    closed = check(investor, details, contains="No open holdings")
    assert closed.count("<td>Buy</td>") == 2 and closed.count("<td>Sell</td>") == 2
    form, fields = open_trade(investor, portfolio_id)
    post(investor, details, form, {**fields, "Input.Quantity": "1.0001", "Input.UnitPrice": "31"},
         302, redirect=details)
    check(investor, details, contains="1.0001")

    form, fields = open_trade(investor, portfolio_id, "CLOG")
    post(investor, details, form, fields, contains="Non-compliant and cannot be bought")
    form, fields = open_trade(investor, portfolio_id, "LXTL")
    post(investor, details, form, fields, 302, redirect=details)
    check(investor, "/Investor", contains="Owned Income")

    other_form = check(other_investor, "/Portfolios?create=true")
    post(other_investor, "/Portfolios?handler=Create", other_form, create, 302, redirect="/Portfolios/Details")
    check(other_investor, "/Portfolios", contains="Owned Income")
    check(other_investor, details, 404)
    check(other_investor, "/Investor", contains="No transactions recorded.")
    exercise_reports(investor, other_investor, admin, portfolio_id)
    exercise_alerts(investor, other_investor, admin)
    return portfolio_id

def exercise_reports(investor, other_investor, admin, portfolio_id):
    base_report = "/Reports/Document"
    report_index = check(investor, f"/Reports?scope=Portfolio&target={portfolio_id}", contains="No reports yet")
    outsider = check(other_investor, "/Reports", contains="No reports yet")
    check(other_investor, f"/Reports?scope=Portfolio&target={portfolio_id}", 404)
    check(admin, "/Reports", 403)
    check(investor, base_report + "?id=1", 404)
    request_key = re.search(r'name="RequestId"[^>]*value="([^"]+)"', report_index).group(1)
    fields = {"RequestId": request_key, "Scope": "Portfolio", "Target": f"Portfolio:{portfolio_id}",
              "Type": "Compliance summary", "Include": "Rules and activities", "InvestorId": 1}
    post(other_investor, "/Reports", outsider, fields, 404)
    post(investor, "/Reports", report_index, {**fields, "Target": "Stock:1"}, contains="matches the report scope")
    check(investor, "/Reports", fields=[*fields.items(), ("Scope", "Stock"),
          ("__RequestVerificationToken", token(report_index))], contains="exactly one report scope")

    with ThreadPoolExecutor(max_workers=2) as workers:
        jobs = [workers.submit(post, investor, "/Reports", report_index, fields, 302, redirect=base_report) for _ in range(2)]
        documents = [job.result() for job in jobs]
    assert documents[0] == documents[1], "Report retry did not return the original report"
    doc = documents[0]
    download = doc + "&handler=Download"
    check(investor, doc, contains="Compliance summary for Owned Income")
    check(investor, download, contains="Business activities", attachment=True)
    check(other_investor, doc, 404)
    check(other_investor, download, 404)
    check(admin, download, 403)
    check(other_investor, "/Reports", contains="No reports yet")
    post(investor, "/Reports", report_index, {**fields, "Include": "Summary only"}, contains="already created a report")
    history = check(investor, "/Reports", contains="Owned Income")
    assert history.count("Download HTML") == 1, "Report retry created a duplicate history row"

    for scope, selection in (("Stock", "ticker=NDFD"), ("Company", "target=1")):
        report_form = check(investor, f"/Reports?scope={scope}&{selection}")
        fields = {"RequestId": re.search(r'name="RequestId"[^>]*value="([^"]+)"', report_form).group(1),
                  "Scope": scope, "Target": scope + ":1", "Type": "Stock detail", "Include": "Summary only"}
        doc = post(investor, "/Reports", report_form, fields, 302, redirect=base_report)
        summary = check(investor, doc, contains="Stock detail for")
        assert "Rule results" not in summary and "Business activities" not in summary

    assert check(investor, "/Reports").count("Download HTML") == 3

def exercise_alerts(investor, other_investor, admin):
    check(investor, "/Alerts", contains="No open alerts")
    outsider = check(other_investor, "/Alerts", contains="No open alerts")
    check(admin, "/Alerts", 403)
    check(investor, "/Alerts?state=forged", 400)
    post(investor, "/Alerts", check(investor, "/Alerts"), {"id": 1, "action": "handled"}, 404)

    if not options.localdb_alerts:
        return

    database = re.search(r"(?:^|;)\s*(?:Database|Initial Catalog)\s*=\s*(MizanAuthVerification[A-Za-z0-9_]*)(?:;|$)",
                         connection, re.IGNORECASE).group(1)
    # Drive the established SQL producer using the seeded scholar and current NDFD result in the isolated database.
    ruling_sql = (
        "DECLARE @result int = (SELECT TOP (1) result_id FROM dbo.Compliance_Result "
        "WHERE stock_id = 1 ORDER BY evaluated_at DESC, result_id DESC); "
        "EXEC dbo.ScholarRuling 41, @result, 'review', N'Integration test requests additional screening review.'; "
        "EXEC dbo.ScholarRuling 41, @result, 'confirm', N'Integration test confirms the stored screening outcome.';"
    )
    subprocess.run(["sqlcmd", "-S", "(localdb)\\MSSQLLocalDB", "-E", "-C", "-I", "-b", "-d", database, "-Q", ruling_sql],
                   check=True, capture_output=True, timeout=25)

    open_rows = check(investor, "/Alerts", contains="Owned Income")
    ids = re.findall(r'<input type="hidden" name="id" value="(\d+)"', open_rows)
    assert len(ids) == 2, "The SQL rulings should raise two owned alerts"
    check(other_investor, "/Alerts", contains="No open alerts")
    post(other_investor, "/Alerts", outsider, {"id": ids[0], "action": "dismissed"}, 404)
    post(investor, "/Alerts", open_rows, {"id": ids[0], "action": "handled"}, 302, redirect="/Alerts")
    post(investor, "/Alerts", open_rows, {"id": ids[0], "action": "handled"}, 302, redirect="/Alerts")
    post(investor, "/Alerts", open_rows, {"id": ids[0], "action": "dismissed"}, 404)
    post(investor, "/Alerts", open_rows, {"id": ids[1], "action": "dismissed"}, 302, redirect="/Alerts")
    check(investor, "/Alerts?state=open", contains="No open alerts")
    check(investor, "/Alerts?state=handled", contains="Owned Income")
    check(investor, "/Alerts?state=dismissed", contains="Archives ")
    check(investor, "/Alerts?state=archived", contains="No archived alerts")
    check(other_investor, "/Alerts?state=handled", contains="No handled alerts")
    check(other_investor, "/Alerts?state=dismissed", contains="No dismissed alerts")

def option_id(form, label):
    pattern = r'<option[^>]*value="(\d+)"[^>]*>' + re.escape(html.escape(label))
    return re.search(pattern, form).group(1)

def exercise_staff(investor, admin, portfolio_id):
    companies = "/Admin/Companies"
    sector = "Integration sector " + tag
    company = "Integration company " + tag
    form = check(admin, companies + "?form=sector")
    post(admin, companies + "?handler=Sector", form, {"name": sector}, 302, redirect=companies)
    destination = "Integration destination " + tag
    post(admin, companies + "?handler=Sector", form, {"name": destination}, 302, redirect=companies)
    form = check(admin, companies + "?form=add", contains=sector)
    post(admin, companies + "?handler=Add", form,
         {"Company.Name": company, "Company.Sector": option_id(form, sector)}, 302, redirect=companies)
    merge = check(admin, companies + "?form=merge")
    source_id = option_id(merge, sector)
    destination_id = option_id(merge, destination)
    post(admin, companies + "?handler=Merge", merge, {"Merge.Source": source_id, "Merge.Target": source_id},
         contains="two distinct active sectors")
    post(admin, companies + "?handler=Merge", merge, {"Merge.Source": source_id, "Merge.Target": destination_id},
         302, redirect=companies)
    check(admin, companies, contains="Merged into " + destination)
    ticker = "IT" + tag.upper()
    stocks = check(admin, "/Admin/Stocks?add=true", contains=company)
    company_id = option_id(stocks, company)
    post(admin, "/Admin/Stocks?handler=Add", stocks,
         {"Listing.Ticker": ticker, "Listing.CompanyId": company_id}, 302, redirect="/Admin/Stocks")
    stocks = check(admin, "/Admin/Stocks", contains=ticker)
    stock_id = option_id(stocks, ticker)
    now = datetime.now(timezone.utc)
    quote = {"Quote.StockId": stock_id, "Quote.Price": "25.43",
             "Quote.AsOf": now.strftime("%Y-%m-%dT%H:%M:%S"), "Quote.Source": "Manual entry"}
    post(admin, "/Admin/Stocks?handler=Price", stocks, {**quote, "Quote.Price": "25.431"}, contains="two decimal places")
    post(admin, "/Admin/Stocks?handler=Price", stocks, quote, 302, redirect="/Admin/Stocks")
    check(admin, "/Admin/Stocks?stockId=" + stock_id, contains="25.43")
    check(investor, "/Stocks/Details?ticker=" + ticker, contains="25.43")
    check(admin, "/Admin?handler=Report", contains="Listing status,Count", attachment=True)
    check(investor, "/Admin?handler=Report", 403)
    trade_form, trade = open_trade(investor, portfolio_id, ticker)
    post(investor, f"/Portfolios/Details?id={portfolio_id}", trade_form, trade, 302, redirect="/Portfolios/Details")

    provision(admin, "staffflow", "Sharia Analyst")
    analyst = client()
    login(analyst, email("staffflow"), home="/Analyst/Queue")
    standards = "/Analyst/Standards"
    form = check(analyst, standards)
    standard = "Integration standard " + tag
    draft = post(analyst, standards + "?handler=Version", form, {"name": standard, "version": "1"}, 302, redirect=standards)
    standard_id = re.search(r'standardId=(\d+)', draft).group(1)
    form = check(analyst, draft, contains=standard)
    post(analyst, standards + "?handler=Activate", form, {"StandardId": standard_id}, contains="needs active rules")
    metric_id = option_id(form, "Debt ratio")
    post(analyst, standards + "?handler=Rule", form,
         {"StandardId": standard_id, "metricId": metric_id, "comparison": "<=", "threshold": "30"},
         302, redirect=standards)
    post(analyst, standards + "?handler=Activate", form, {"StandardId": standard_id}, 302, redirect=standards)
    activities = "/Analyst/Activities"
    form = check(analyst, f"{activities}?companyId={company_id}&standardId={standard_id}", contains="Save a new activity snapshot")
    activity = {"CompanyId": company_id, "StandardId": standard_id, "ExpectedVersion": "0",
                "ValidFrom": now.strftime("%Y-%m-%d"), "Rows[0].Name": "Integration activity " + tag,
                "Rows[0].Description": "Test company services", "Rows[0].Share": "100", "Rows[0].Classification": "Permitted"}
    post(analyst, activities, form, {**activity, "Rows[0].Share": "75"}, contains="100%")
    post(analyst, activities, form, activity, 302, redirect=activities)
    post(analyst, activities, form, activity, contains="changed after this page opened")

    statements = "/Analyst/Statements"
    form = check(analyst, statements + "/Add?companyId=" + company_id)
    figures = {"Input.CompanyId": company_id, "Input.PeriodEnd": now.strftime("%Y-%m-%d"),
               "Input.TotalAssets": "1000", "Input.TotalDebt": "350", "Input.CashDeposits": "30",
               "Input.LiquidAssets": "250", "Input.TotalRevenue": "600", "Input.NonCompliantIncome": "2",
               "Input.DebtRatio": "35", "Input.DepositRatio": "5", "Input.IncomeRatio": "2", "Input.LiquidityRatio": "25"}
    post(analyst, statements + "/Add", form, {**figures, "Input.LiquidAssets": "1200"}, contains="cross-field")
    original = post(analyst, statements + "/Add", form, figures, 302, redirect=statements)
    check(analyst, original, contains="Automatically screened 1 of 1 listings")
    check(investor, "/Alerts", contains=ticker)
    original_id = re.search(r'statementId=(\d+)', original).group(1)
    correction = check(analyst, statements + "/Add?corrects=" + original_id, contains="Correct statement")
    updated = post(analyst, statements + "/Add", correction,
                   {**figures, "Input.CorrectedFrom": original_id, "Input.TotalDebt": "360", "Input.DebtRatio": "36"},
                   302, redirect=statements)
    check(analyst, updated, contains="Automatically screened 1 of 1 listings")
    check(analyst, updated, contains="Archived")
    queue = check(analyst, "/Analyst/Queue?Search=" + ticker, contains=ticker)
    automatic = re.search(r'href="(/Analyst/Result\?id=\d+)"', queue).group(1)
    check(analyst, automatic, contains="Automatic screening")
    statement_id = re.search(r'statementId=(\d+)', updated).group(1)
    screening = check(analyst, "/Analyst/Manual?stockId=" + stock_id, contains="Run screening")
    details = post(analyst, "/Analyst/Manual", screening,
                   {"StockId": stock_id, "StatementId": statement_id, "StandardId": standard_id}, 302, redirect="/Analyst/Result")
    ruling = check(analyst, details, contains="Non-compliant")
    check(analyst, "/Analyst/Queue?Search=" + ticker + "&FailedMetricId=" + metric_id, contains=ticker)
    check(analyst, "/Analyst/Manual?stockId=" + stock_id, contains="Recent manual runs")
    check(investor, "/Alerts", contains=ticker)
    check(investor, details, 403)
    data = {"Decision": "override", "ExpectedRulingId": "0",
            "Justification": "Verified analyst override recorded for this integration scenario."}
    post(analyst, details, ruling, data, 302, redirect="/Analyst/Result")
    post(analyst, details, ruling, data, contains="changed after this page opened")
    check(investor, "/Stocks/Details?ticker=" + ticker, contains="Compliant")
    check(admin, "/Admin/Standards", contains=data["Justification"])

bootstrap_input = f"Mizan Test Administrator\n{email('bootstrap')}\n{password}\n{password}\n"
for expected in (0, 1):
    result = subprocess.run(["dotnet", dll, "--bootstrap-admin"], input=bootstrap_input, capture_output=True, text=True, timeout=30)
    assert result.returncode == expected, (result.returncode, result.stderr)
    assert ("Administrator created." if expected == 0 else "already been created.") in result.stdout + result.stderr
    print("PASS bootstrap" if expected == 0 else "PASS second bootstrap rejected", flush=True)

with tempfile.TemporaryFile() as log:
    server = subprocess.Popen(["dotnet", dll, "--urls", base], stdout=log, stderr=log, creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0))
    try:
        for attempt in range(30):
            try:
                check(client(), "/")
                break
            except URLError:
                if server.poll() is not None or attempt == 29:
                    log.seek(0)
                    sys.stderr.write(log.read().decode(errors="replace"))
                    raise
                time.sleep(.25)

        public = client()
        for path in ("/Investor", "/Stocks", "/Portfolios", "/Alerts", "/Reports", "/Analyst/Queue", "/Admin/Users"):
            check(public, path, 302, redirect=base + "/Account/Login")
        check(public, "/Admin/Users?handler=Save", 302, fields={"Input.Role": "Admin"}, redirect=base + "/Account/Login")
        check(public, "/Account/Logout", 302, redirect=base + "/Account/Login")
        signup = check(public, "/Account/Register")
        form = {"Input.FullName": "New Investor", "Input.Email": email("investor").upper(),
                "Input.Password": password, "Input.Confirmation": password, "Input.Role": "Admin"}
        post(public, "/Account/Register", signup, {**form, "Input.Confirmation": new_password}, contains="do not match")
        post(public, "/Account/Register", signup, form, 302, redirect="/Account/Login")
        post(public, "/Account/Register", signup, {**form, "Input.Email": email("investor")}, contains="already uses that email")
        login(public, email("investor"), new_password)
        login(public, "admin@mizan.example")
        login(public, email("investor"), home="/Investor")
        investor_home = check(public, "/Investor", contains="New Investor")
        check(public, "/Stocks", contains="Showing 20 of 40 matching stocks")
        check(public, "/Admin/Users", 403)
        check(public, "/Analyst/Queue", 403)
        post(public, "/Admin/Users?handler=Save", investor_home, {"Input.Role": "Admin"}, 403)
        check(public, "/Account/Logout", 405)
        check(public, "/Account/Logout", 400, fields={})

        admin = client()
        login(admin, email("bootstrap"), home="/Admin")
        check(admin, "/Admin/Standards", contains="Recent rulings")
        check(admin, "/Analyst/Queue", 403)
        check(admin, "/Investor", 403)
        provision(admin, "analyst", "Sharia Analyst")
        provision(admin, "secondadmin", "Admin")
        analyst = client()
        login(analyst, email("analyst"), home="/Analyst/Queue")
        analyst_home = check(analyst, "/Analyst/Queue", contains="Integration analyst")
        check(analyst, "/Admin/Users", 403)
        check(analyst, "/Portfolios", 403)
        post(analyst, "/Admin/Users?handler=Suspend", analyst_home, {"id": 1}, 403)

        other_admin = client()
        login(other_admin, email("secondadmin"), home="/Admin")
        check(other_admin, "/Admin/Users", contains="Integration secondadmin")
        analyst_id = user_id(admin, "analyst")
        admin_form = check(admin, "/Admin/Users")
        post(admin, "/Admin/Users?handler=Suspend", admin_form, {"id": analyst_id}, 302, redirect="/Admin/Users")
        check(analyst, "/Analyst/Queue", 302, redirect=base + "/Account/Login")
        login(analyst, email("analyst"))

        second_id = user_id(admin, "secondadmin")
        edit = check(admin, "/Admin/Users?edit=" + second_id, contains="Edit account")
        post(admin, "/Admin/Users?handler=Save", edit, {"Input.Id": second_id, "Input.Name": "Former Admin",
              "Input.Email": email("secondadmin"), "Input.Role": "Investor", "Input.Status": "Active"},
             302, redirect="/Admin/Users")
        check(other_admin, "/Admin/Users", 302, redirect=base + "/Account/Login")
        login(other_admin, email("secondadmin"), home="/Investor")

        exercise_staff(public, admin, exercise_portfolios(public, other_admin, admin))

        another_session = client()
        login(another_session, email("investor"), home="/Investor")
        change = check(public, "/Account/ChangePassword")
        post(public, "/Account/ChangePassword", change, {"Input.Current": new_password, "Input.New": new_password + "_",
             "Input.Confirmation": new_password + "_"}, contains="current password is incorrect")
        post(public, "/Account/ChangePassword", change, {"Input.Current": password, "Input.New": new_password,
             "Input.Confirmation": new_password}, 302, redirect="/Account/Login")
        check(another_session, "/Investor", 302, redirect=base + "/Account/Login")
        login(public, email("investor"))
        login(public, email("investor"), new_password, home="/Investor")
        investor_home = check(public, "/Investor")
        post(public, "/Account/Logout", investor_home, {}, 302, redirect="/")
        check(public, "/Investor", 302, redirect=base + "/Account/Login")
        print(f"PASS {checks} HTTP checks for account lifecycle, workspace permissions, portfolios, alerts, reports and staff workflows")
    finally:
        server.terminate()
        server.wait(timeout=15)
