#!/usr/bin/env python3
"""Check the running demo using only the Python standard library."""
import argparse
import re
from decimal import Decimal
from datetime import datetime
from concurrent.futures import ThreadPoolExecutor
from html import unescape
from html.parser import HTMLParser
from http.cookiejar import CookieJar
from urllib.error import HTTPError
from urllib.parse import urlencode, urlsplit
from urllib.request import HTTPCookieProcessor, Request, build_opener

ROUTES = [
    '/', '/Account/Login', '/Account/Register', '/Investor', '/Investor/Wallet', '/Investor/AddFunds',
    '/Investor/FundingReview?method=card', '/Investor/WalletHistory', '/Investor/UploadReceipt',
    '/Investor/UploadReceipt?state=unreadable', '/Investor/ReceiptDetails?state=original',
    '/Investor/ReceiptDetails?state=corrected', '/Investor/FundingReview?method=bank&state=original',
    '/Investor/FundingReview?method=bank&state=corrected', '/Stocks',
    '/Stocks/Details?ticker=NDFD', '/Portfolios', '/Portfolios/Details?id=1',
    '/Alerts', '/Reports', '/Analyst/Queue', '/Analyst/Result?ticker=CLOG',
    '/Analyst/Manual', '/Analyst/Activities', '/Analyst/Statements',
    '/Analyst/Statements/Add', '/Analyst/Standards', '/Admin', '/Admin/Users',
    '/Admin/Standards', '/Admin/Companies', '/Admin/Stocks',
]


class PageLinks(HTMLParser):
    def __init__(self):
        super().__init__()
        self.links = []
        self.link_text = {}
        self.current_link = None
        self.token = None

    def handle_starttag(self, tag, attributes):
        attributes = dict(attributes)
        if tag == 'a' and attributes.get('href', '').startswith('/'):
            self.current_link = attributes['href']
            self.links.append(self.current_link)
        if tag == 'input' and attributes.get('name') == '__RequestVerificationToken':
            self.token = attributes.get('value')

    def handle_data(self, data):
        if self.current_link:
            self.link_text[self.current_link] = self.link_text.get(self.current_link, '') + data

    def handle_endtag(self, tag):
        if tag == 'a':
            self.current_link = None


class DemoClient:
    def __init__(self, base):
        self.base = base.rstrip('/')
        self.cookies = CookieJar()
        self.opener = build_opener(HTTPCookieProcessor(self.cookies))
        self.checks = 0

    def request(self, path, data=None, expected=200):
        request = Request(self.base + path, None if data is None else urlencode(data).encode())
        try:
            response = self.opener.open(request)
        except HTTPError as error:
            response = error
        assert response.code in (expected if isinstance(expected, tuple) else (expected,)), f'{path}: expected {expected}, got {response.code}'
        self.checks += 1
        self.last_url = response.geturl()
        return response.read().decode()

    def post(self, path, fields, token_page=None, expected=200):
        parser = PageLinks()
        parser.feed(self.request(token_page or urlsplit(path).path))
        assert parser.token, f'No antiforgery token: {path}'
        fields = list(fields.items()) if isinstance(fields, dict) else list(fields)
        return self.request(path, fields + [('__RequestVerificationToken', parser.token)], expected=expected)


def main():
    args = argparse.ArgumentParser()
    args.add_argument('--base', default='http://localhost:5100')
    args.add_argument('--production', action='store_true')
    options = args.parse_args()
    client = DemoClient(options.base)
    if options.production:
        for route in ROUTES[:3]:
            html = client.request(route)
            assert 'Development-only preview' not in html
            assert '/Investor' not in html and '/Analyst' not in html and '/Admin' not in html
            if route == '/':
                landing = PageLinks()
                landing.feed(html)
                assert 'Sign in' in landing.link_text['/Account/Login']
                assert 'Sign up' in landing.link_text['/Account/Register']
        token = PageLinks()
        token.feed(client.request('/Account/Login'))
        for route in ROUTES[3:] + ['/sToCkS', '/Stocks/Details?ticker=GZCM&range=1Y', '/aDmIn', '/aDmIn/Users', '/iNvEsToR/wAlLeT', '/iNvEsToR/aDdFuNdS',
                                     '/iNvEsToR/fUnDiNgReViEw?method=card', '/iNvEsToR/uPlOaDrEcEiPt',
                                     '/iNvEsToR/rEcEiPtDeTaIlS?state=original', '/Investor/FundingStatus',
                                     '/Investor/FundingStatus?handler=Transition', '/iNvEsToR/fUnDiNgStAtUs',
                                     '/Investor/FundingReceipt?id=DEMO-1042', '/iNvEsToR/wAlLeThIsToRy',
                                     '/iNvEsToR/fUnDiNgReCeIpT?id=DEMO-1042']:
            client.request(route, expected=404)
            client.request(route, [('__RequestVerificationToken', token.token)], expected=404)
        print(f'PASS: {client.checks} production requests; preview links absent and workspace GET/POST blocked')
        return

    navigation = set()
    for route in ROUTES:
        html = client.request(route)
        assert '<main' in html and 'Development-only preview' in html, route
        parser = PageLinks()
        parser.feed(html)
        navigation.update(unescape(link) for link in parser.links)
    for link in sorted(navigation):
        client.request(link)
    # Verify rendered OHLC values, independent chart geometry and marker alignment.
    for ticker, quote in [('NDFD', 48.20), ('GZCM', 74.85)]:
        for period, expected_count in [('1D', 24), ('1M', 31), ('1Y', 12)]:
            html = client.request(f'/Stocks/Details?ticker={ticker}&range={period}')
            assert 'Demo OHLC' in html and 'Up candle:' in html and 'Buy: B' in html and 'Sell: S' in html
            assert re.search(r'aria-current="page"[^>]*>' + period + r'</a>', html)
            links = PageLinks()
            links.feed(html)
            for candidate in ('1D', '1M', '1Y'):
                assert f'/Stocks/Details?ticker={ticker}&range={candidate}' in links.links
            for candidate in ('NDFD', 'GZCM'):
                assert f'/Stocks/Details?ticker={candidate}&range={period}' in links.links
            candle_nodes = re.findall(r'<g class="demo-candle" ([^>]*)>(.*?)</g>', html, re.S)
            trade_nodes = re.findall(r'<g class="demo-trade" ([^>]*)>(.*?)</g>', html, re.S)
            assert len(candle_nodes) == expected_count and len(trade_nodes) >= 2
            attrs = lambda s: dict(re.findall(r'([\w-]+)="([^"]*)"', s))
            candles = [attrs(node[0]) for node in candle_nodes]
            dates = [datetime.fromisoformat(c['data-date']) for c in candles]
            assert all(a < b for a, b in zip(dates, dates[1:]))
            assert dates[-1].strftime('%Y-%m-%d %H:%M') == '2026-12-08 15:30'
            span = dates[-1] - dates[0]
            assert (span.days == 0 if period == '1D' else 20 <= span.days <= 31 if period == '1M' else 320 <= span.days <= 366)
            for c in candles:
                o, h, l, close = (float(c['data-' + k]) for k in ('open', 'high', 'low', 'close'))
                assert 0 < l <= min(o, close) <= max(o, close) <= h
            assert abs(float(candles[-1]['data-close']) - quote) < .001
            low = min(float(c['data-low']) for c in candles) - 1
            high = max(float(c['data-high']) for c in candles) + 1
            kinds = set()
            for attributes, body in trade_nodes:
                trade = attrs(attributes)
                index = int(trade['data-index'])
                assert 0 <= index < len(candles)
                kinds.add(trade['data-type'])
                price = float(trade['data-price'])
                assert price == float(candles[index]['data-close'])
                circle = attrs(re.search(r'<circle ([^>]*)', body).group(1))
                wick = attrs(re.search(r'<line ([^>]*)', candle_nodes[index][1]).group(1))
                assert abs(float(circle['cx']) - float(wick['x1'])) < .02
                assert abs(float(circle['cy']) - (20 + (high - price) / (high - low) * 210)) < .03
                assert ('>B</text>' if trade['data-type'] == 'Buy' else '>S</text>') in body
            assert kinds == {'Buy', 'Sell'}
    default_chart = client.request('/Stocks/Details?ticker=NDFD')
    assert re.search(r'aria-current="page"[^>]*>1M</a>', default_chart)
    client.request('/Stocks/Details?ticker=NDFD&range=invalid', expected=400)
    client.request('/Stocks/Details?ticker=NDFD&range=', expected=400)
    client.request('/Stocks/Details?ticker=UNKNOWN', expected=404)
    assert 'Cairo Logistics' in client.request('/Stocks/Details?ticker=CLOG')
    # Admin Analytics is the development entry point and all workspaces link back.
    welcome = PageLinks()
    welcome.feed(client.request('/'))
    assert 'Sign in' in welcome.link_text['/Account/Login']
    assert 'Sign up' in welcome.link_text['/Account/Register']
    assert 'Admin' in welcome.link_text['/Admin']
    dashboard_html = client.request('/Admin')
    assert 'fictional' in dashboard_html.lower() and 'illustrative' in dashboard_html.lower()
    for label, value in [('Registered users · sample', '5'), ('Active companies · sample', '8'), ('Listed stocks · sample', '8'), ('Stale price quotes · illustrative', '2')]:
        assert label + '</small><strong>' + value + '</strong>' in dashboard_html, label
    admin_dashboard = PageLinks()
    admin_dashboard.feed(dashboard_html)
    admin_destinations = ['/Admin/Users', '/Admin/Companies', '/Admin/Stocks', '/Admin/Standards']
    for destination in admin_destinations:
        assert destination in admin_dashboard.links, destination
        destination_page = PageLinks()
        destination_page.feed(client.request(destination))
        assert '/Admin' in destination_page.links, destination
        assert 'Analytics' in destination_page.link_text['/Admin'], destination
        client.request('/Admin')
    for role_route, role_destination in [('/Investor', '/Stocks'), ('/Analyst/Queue', '/Analyst/Standards')]:
        role_page = PageLinks()
        role_page.feed(client.request(role_route))
        assert role_destination in role_page.links
    # Analyst navigation and the two response-only confirmation flows.
    analyst_routes = ['/Analyst/Queue', '/Analyst/Manual', '/Analyst/Activities',
                      '/Analyst/Statements', '/Analyst/Standards']
    for route in analyst_routes + ['/Analyst/Result?ticker=CLOG', '/Analyst/Statements/Add']:
        page = PageLinks()
        page.feed(client.request(route))
        for destination in analyst_routes:
            assert destination in page.links, (route, destination)
        assert 'Log out' in page.link_text['/Account/Login']
    queue = PageLinks()
    queue.feed(client.request('/Analyst/Queue'))
    assert '/Analyst/Result?ticker=CLOG' in queue.links
    result_url = '/Analyst/Result?ticker=CLOG'
    ruling = {'Ticker': 'CLOG', 'Decision': 'confirm', 'Justification': 'The sample ratio exceeds the threshold, so this fictional ruling is confirmed.'}
    invalid_ruling = client.post(result_url, ruling | {'Decision': 'forged'})
    assert 'Choose one of the listed rulings.' in invalid_ruling and 'Demo ruling preview:' not in invalid_ruling
    submitted_ruling = client.post(result_url, ruling)
    assert 'role="status"' in submitted_ruling and 'Demo ruling preview:' in submitted_ruling and 'Nothing was saved' in submitted_ruling
    result_links = PageLinks()
    result_links.feed(submitted_ruling)
    assert '/Analyst/Queue' in result_links.links
    assert 'Return to review queue' in result_links.link_text['/Analyst/Queue']
    assert 'Ruling preview submitted' in submitted_ruling
    client.request('/Analyst/Queue')
    statements = PageLinks()
    statements.feed(client.request('/Analyst/Statements'))
    assert '/Analyst/Statements/Add' in statements.links
    statement = {'Input.Company': 'CLOG', 'Input.PeriodEnd': '2026-09-30', 'Input.Debt': '100', 'Input.Deposits': '10', 'Input.Revenue': '1000', 'Input.NonCompliantIncome': '20', 'Input.Assets': '2000', 'Input.LiquidAssets': '500'}
    add_url = '/Analyst/Statements/Add'
    invalid_statement = client.post(add_url, statement | {'Input.NonCompliantIncome': '1001'})
    assert 'income cannot exceed total revenue' in invalid_statement and 'Simulation only:' not in invalid_statement
    submitted_statement = client.post(add_url, statement)
    assert 'role="status"' in submitted_statement and 'Simulation only:' in submitted_statement and 'No statement was saved' in submitted_statement
    statement_links = PageLinks()
    statement_links.feed(submitted_statement)
    assert '/Analyst/Statements' in statement_links.links
    assert 'Return to financial statements' in statement_links.link_text['/Analyst/Statements']
    assert 'Statement preview submitted' in submitted_statement
    client.request('/Analyst/Statements')
    client.request('/Account/Login')
    dashboard = PageLinks()
    dashboard_html = client.request('/Investor')
    dashboard.feed(dashboard_html)
    assert '/Investor/Wallet' in dashboard.links
    assert dashboard.link_text['/Investor/Wallet'].strip() == 'Open Wallet'
    for destination in ('/Portfolios', '/Alerts', '/Reports', '/Stocks/Details?ticker=NDFD', '/Stocks/Details?ticker=GZCM'):
        assert destination in dashboard.links, destination
    assert 'Illustrative trend shape only' in dashboard_html and 'not a saved watchlist' in dashboard_html
    portfolio_html = client.request('/Portfolios')
    portfolio_rows = re.findall(r'<tr><td><a href="/Portfolios/Details\?id=\d+">.*?</a></td><td class="number">(\d+)</td><td class="number">([\d,.]+)</td>', portfolio_html)
    assert len(portfolio_rows) == 3
    total = sum(Decimal(value.replace(',', '')) for _, value in portfolio_rows)
    holdings = sum(int(count) for count, _ in portfolio_rows)
    assert f'EGP {total:,.2f}' in dashboard_html
    assert f'{holdings} / {holdings}' in dashboard_html
    assert '+EGP 34,491.00' in unescape(dashboard_html)
    screening = re.search(r'<ul class="investor-screening">(.*?)</ul>', dashboard_html, re.S).group(1)
    status_counts = [int(count) for count in re.findall(r'<strong>(\d+)</strong>', screening)]
    assert len(status_counts) == 3 and sum(status_counts) == holdings
    wallet_html = client.request('/Investor/Wallet')
    assert 'Available demo credits' in wallet_html and '1,200' in wallet_html
    assert 'Pending credits' in wallet_html and '500' in wallet_html
    wallet = PageLinks()
    wallet.feed(wallet_html)
    assert '/Investor' in wallet.links
    assert 'Back to dashboard' in wallet.link_text['/Investor']
    client.request('/Investor')
    assert 'Add Funds' in wallet.link_text['/Investor/AddFunds']
    assert 'History' in wallet.link_text['/Investor/WalletHistory']
    empty = client.request('/Investor/WalletHistory')
    assert 'DEMO-1042' not in empty and ('no ' in empty.lower() or 'empty' in empty.lower())
    client.request('/Investor/FundingReceipt?id=DEMO-1042', expected=404)
    add_funds = PageLinks()
    add_funds.feed(client.request('/Investor/AddFunds'))
    assert 'Back to wallet' in add_funds.link_text['/Investor/Wallet']
    assert 'Cancel' in add_funds.link_text['/Investor/Wallet']
    assert '/Investor/FundingReview?method=card' in add_funds.links
    assert '/Investor/UploadReceipt' in add_funds.links
    card_html = client.request('/Investor/FundingReview?method=card')
    assert 'Demo card' in card_html and '500' in card_html
    card = PageLinks()
    card.feed(card_html)
    assert 'Back' in card.link_text['/Investor/AddFunds']
    assert 'Cancel' in card.link_text['/Investor/Wallet']

    upload_html = client.request('/Investor/UploadReceipt')
    assert 'file' in upload_html.lower() and 'simulat' in upload_html.lower()
    assert 'type="file"' not in upload_html.lower()
    upload = PageLinks()
    upload.feed(upload_html)
    assert '/Investor/ReceiptDetails?state=original' in upload.links
    assert '/Investor/UploadReceipt?state=unreadable' in upload.links
    assert 'Back' in upload.link_text['/Investor/AddFunds']
    assert 'Cancel' in upload.link_text['/Investor/Wallet']
    unreadable_html = client.request('/Investor/UploadReceipt?state=unreadable')
    assert 'unreadable' in unreadable_html.lower()
    unreadable = PageLinks()
    unreadable.feed(unreadable_html)
    assert 'Retry' in unreadable.link_text['/Investor/UploadReceipt']
    assert 'Cancel' in unreadable.link_text['/Investor/Wallet']
    for state in ('original', 'corrected'):
        details_path = '/Investor/ReceiptDetails?state=' + state
        details_html = client.request(details_path)
        assert '500' in details_html and '8 Dec 2026' in details_html and 'DEMO-1042' in details_html
        details = PageLinks()
        details.feed(details_html)
        review_path = '/Investor/FundingReview?method=bank&state=' + state
        assert review_path in details.links
        assert 'Retry' in details.link_text['/Investor/UploadReceipt']
        assert 'Cancel' in details.link_text['/Investor/Wallet']
        if state == 'original':
            assert '/Investor/ReceiptDetails?state=corrected' in details.links
        else:
            assert 'correction' in details_html.lower() and 'applied' in details_html.lower()
        review_html = client.request(review_path)
        assert '500' in review_html and '8 Dec 2026' in review_html and 'DEMO-1042' in review_html
        if state == 'corrected':
            assert 'correction' in review_html.lower() and 'applied' in review_html.lower()
        review = PageLinks()
        review.feed(review_html)
        assert 'Back' in review.link_text[details_path]
        assert 'Cancel' in review.link_text['/Investor/Wallet']
    after = client.request('/Investor/Wallet')
    assert 'Available demo credits' in after and '1,200' in after
    assert 'Pending credits' in after and '500' in after
    for route in ('/Investor/FundingReview', '/Investor/FundingReview?method=invalid',
                  '/Investor/FundingReview?method=bank', '/Investor/FundingReview?method=bank&state=invalid',
                  '/Investor/FundingReview?method=bank&state=', '/Investor/FundingReview?method=card&state=corrected',
                  '/Investor/UploadReceipt?state=invalid', '/Investor/UploadReceipt?state=', '/Investor/ReceiptDetails',
                  '/Investor/ReceiptDetails?state=invalid', '/Investor/ReceiptDetails?state='):
        client.request(route, expected=404)
    # Each independent browser session has exactly one server-controlled demo transaction.
    for method in ('card', 'bank'):
        for outcome in ('Confirmed', 'Failed'):
            funding = DemoClient(options.base)
            review_path = '/Investor/FundingReview?method=' + method
            fields = {'method': method}
            if method == 'bank':
                fields['state'] = 'corrected'
                review_path += '&state=corrected'
            funding.request('/Investor/FundingStatus', expected=404)
            funding.request('/Investor/FundingReview', fields, expected=400)
            review = PageLinks()
            review.feed(funding.request(review_path))
            funding.request('/Investor/FundingStatus?handler=Transition', [('outcome', 'Confirmed'), ('__RequestVerificationToken', review.token)], expected=(400, 404, 409))
            funding.request('/Investor/FundingReview', [('method', 'invalid'), ('__RequestVerificationToken', review.token)], expected=(400, 404))
            for invalid_state in ('', 'forged'):
                funding.request('/Investor/FundingReview', [('method', 'bank'), ('state', invalid_state), ('__RequestVerificationToken', review.token)], expected=400)
            status = funding.post('/Investor/FundingReview', fields, review_path)
            assert 'Pending' in status and urlsplit(funding.last_url).path == '/Investor/FundingStatus'
            status_links = PageLinks()
            status_links.feed(status)
            assert 'History' in status_links.link_text['/Investor/WalletHistory']
            history = funding.request('/Investor/WalletHistory')
            assert history.count('/Investor/FundingReceipt?id=DEMO-1042') == 1 and 'Pending' in history
            history_links = PageLinks()
            history_links.feed(history)
            receipt_path = '/Investor/FundingReceipt?id=DEMO-1042'
            assert receipt_path in history_links.links
            assert '/Investor/Wallet' in history_links.links
            receipt = funding.request(receipt_path)
            assert all(value in receipt for value in ('DEMO-1042', '8 Dec 2026', '500', 'Pending'))
            assert ('card' if method == 'card' else 'bank') in receipt.lower()
            for bad in ('/Investor/FundingReceipt', '/Investor/FundingReceipt?id=invalid'):
                funding.request(bad, expected=404)
            funding.post('/Investor/FundingStatus?handler=Transition', {'outcome': 'invalid'}, '/Investor/FundingStatus', expected=(400, 404, 409))
            pending = funding.request('/Investor/Wallet')
            assert '1,200' in pending and '500' in pending
            funding.post('/Investor/FundingReview', fields, review_path)
            status = funding.post('/Investor/FundingStatus?handler=Transition', {'outcome': outcome}, '/Investor/FundingStatus')
            assert outcome in status and urlsplit(funding.last_url).path == '/Investor/FundingStatus'
            status = funding.request('/Investor/FundingStatus')
            assert outcome in status
            funding.post('/Investor/FundingReview', fields, review_path)
            other_method = {'method': 'bank', 'state': 'original'} if method == 'card' else {'method': 'card'}
            unchanged = funding.post('/Investor/FundingReview', other_method, review_path)
            assert outcome in unchanged and ('Demo card' if method == 'card' else 'Demo bank transfer') in unchanged
            opposite = 'Failed' if outcome == 'Confirmed' else 'Confirmed'
            funding.post('/Investor/FundingStatus?handler=Transition', {'outcome': opposite}, review_path, expected=(400, 409))
            funding.post('/Investor/FundingStatus?handler=Transition', {'outcome': outcome}, review_path, expected=(400, 409))
            assert outcome in funding.request('/Investor/FundingStatus')
            for _ in range(2):
                history = funding.request('/Investor/WalletHistory')
                assert history.count('/Investor/FundingReceipt?id=DEMO-1042') == 1 and outcome in history
                receipt = funding.request('/Investor/FundingReceipt?id=DEMO-1042')
                assert all(value in receipt for value in ('DEMO-1042', '8 Dec 2026', '500', outcome))
                assert ('card' if method == 'card' else 'bank') in receipt.lower()
                receipt_links = PageLinks()
                receipt_links.feed(receipt)
                assert '/Investor/WalletHistory' in receipt_links.links and '/Investor/Wallet' in receipt_links.links
            assert 'DEMO-1042' not in client.request('/Investor/WalletHistory')
            client.request('/Investor/FundingReceipt?id=DEMO-1042', expected=404)
            reentry = PageLinks()
            reentry.feed(funding.request('/Investor'))
            assert reentry.link_text['/Investor/Wallet'].strip() == 'Open Wallet'
            balance = funding.request('/Investor/Wallet')
            assert ('1,700' if outcome == 'Confirmed' else '1,200') in balance
            assert 'Pending credits</small><strong>0</strong>' in balance
            client.checks += funding.checks
    # The same fixture reference resolves only the requesting session's transaction.
    card_session, bank_session = DemoClient(options.base), DemoClient(options.base)
    card_session.post('/Investor/FundingReview', {'method': 'card'}, '/Investor/FundingReview?method=card')
    card_session.post('/Investor/FundingStatus?handler=Transition', {'outcome': 'Confirmed'}, '/Investor/FundingStatus')
    bank_session.post('/Investor/FundingReview', {'method': 'bank', 'state': 'original'}, '/Investor/FundingReview?method=bank&state=original')
    for session, method, outcome, balance in ((card_session, 'card', 'Confirmed', '1,700'), (bank_session, 'bank', 'Pending', '1,200')):
        for path in ('/Investor/WalletHistory', '/Investor/FundingReceipt?id=DEMO-1042'):
            html = session.request(path)
            assert method in html.lower() and outcome in html
        assert balance in session.request('/Investor/Wallet')
        client.checks += session.checks
    # Competing terminal outcomes for an established session cannot both succeed.
    race = DemoClient(options.base)
    race.post('/Investor/FundingReview', {'method': 'card'}, '/Investor/FundingReview?method=card')
    token = PageLinks()
    token.feed(race.request('/Investor/FundingStatus'))
    cookie_header = '; '.join(cookie.name + '=' + cookie.value for cookie in race.cookies)
    def compete(outcome):
        request = Request(race.base + '/Investor/FundingStatus?handler=Transition',
                          urlencode({'outcome': outcome, '__RequestVerificationToken': token.token}).encode(),
                          headers={'Cookie': cookie_header})
        try:
            return build_opener().open(request).code
        except HTTPError as error:
            return error.code
    with ThreadPoolExecutor(max_workers=2) as pool:
        results = list(pool.map(compete, ('Confirmed', 'Failed')))
    assert sorted(results) == [200, 409], results
    final_status = race.request('/Investor/FundingStatus')
    final_balance = race.request('/Investor/Wallet')
    assert ('Confirmed' in final_status and '1,700' in final_balance) or ('Failed' in final_status and '1,200' in final_balance)
    client.checks += race.checks + 2
    for route in ['/Stocks/Details?ticker=UNKNOWN', '/Portfolios/Details?id=999']:
        client.request(route, expected=404)
    client.request('/Reports', {}, expected=400)

    valid_report = {'Type': 'Compliance summary', 'Scope': 'Portfolio', 'Target': '1', 'Include': 'Rules and activities'}
    for scope, target in [('Portfolio', '1'), ('Stock', 'NDFD'), ('Company', 'CLOG')]:
        html = client.post('/Reports', valid_report | {'Scope': scope, 'Target': target})
        assert 'Demo report preview:' in html
    html = client.post('/Reports', valid_report | {'Target': 'NDFD'})
    assert 'Choose exactly one valid scope' in html
    html = client.post('/Reports', list(valid_report.items()) + [('Scope', 'Stock')])
    assert 'Choose exactly one valid scope' in html
    for state in ['Open', 'Handled', 'Dismissed']:
        client.request('/Alerts?state=' + state)
    for action in ['Handled', 'Dismissed']:
        assert 'Demo preview:' in client.post('/Alerts', {'id': '1', 'action': action})
    assert 'Enter your email address.' in client.post('/Account/Login', {})
    invalid_registration = client.post('/Account/Register', {'Input.FullName': 'Demo Investor', 'Input.Email': 'demo@example.com', 'Input.Password': 'samplepass1', 'Input.Confirmation': 'different'})
    assert 'The passwords do not match.' in invalid_registration
    registration = client.post('/Account/Register', {'Input.FullName': 'Demo Investor', 'Input.Email': 'demo@example.com', 'Input.Password': 'samplepass1', 'Input.Confirmation': 'samplepass1', 'Input.RiskLevel': ''})
    assert 'Investor registration preview validated.' in registration
    assert 'value="samplepass1"' not in registration
    assert 'Demo preview:' in client.post('/Analyst/Standards?handler=Rule', {'Metric': 'Course ratio', 'Operator': 'at most', 'Threshold': '30'})
    invalid_rule = client.post('/Analyst/Standards?handler=Rule', {'Metric': 'Course ratio', 'Operator': 'invalid', 'Threshold': '101'})
    assert 'data-open="true"' in invalid_rule and 'Choose a valid comparison' in invalid_rule
    admin_standards = client.request('/Admin/Standards')
    assert 'Recent rulings' in admin_standards
    assert '<form' not in admin_standards and '<button' not in admin_standards
    assert 'No users match' in client.request('/Admin/Users?Search=zzzznomatch')
    # Exercise every feature's request boundary, including forged selections.
    assert 'No portfolio was created.' in client.post('/Portfolios?handler=Create', {'Name': 'Study portfolio'}, '/Portfolios?create=true')
    trade = {'Input.Ticker': 'NDFD', 'Input.Type': 'Buy', 'Input.Quantity': '1', 'Input.UnitPrice': '48.20', 'Input.Date': '2026-12-09'}
    trade_page = '/Portfolios/Details?id=1'
    assert 'No transaction was saved' in client.post(trade_page, trade, trade_page)
    assert 'cannot sell more shares' in client.post(trade_page, trade | {'Input.Type': 'Sell', 'Input.Quantity': '10000'}, trade_page)
    assert 'Unit price must be at least' in client.post(trade_page, trade | {'Input.UnitPrice': '-1'}, trade_page)
    assert 'on or before the demo date' in client.post(trade_page, trade | {'Input.Date': '2026-12-10'}, trade_page)
    ruling = {'Ticker': 'CLOG', 'Decision': 'confirm', 'Justification': 'The sample liquid assets ratio exceeds the threshold, so the fictional outcome is confirmed.'}
    assert 'Demo ruling preview:' in client.post('/Analyst/Result?ticker=CLOG', ruling)
    assert 'Choose one of the listed rulings.' in client.post('/Analyst/Result?ticker=CLOG', ruling | {'Decision': 'forged'})
    run = {'Ticker': 'CLOG', 'StandardId': 'aaoifi-2024', 'StatementId': 'clog-2025-v1'}
    assert 'Simulated screening outcome:' in client.post('/Analyst/Manual', run)
    assert 'belonging to the selected stock' in client.post('/Analyst/Manual', run | {'StatementId': 'gzcm-2025-v1'})
    activity = {'Input.Company': 'NDFD', 'Input.Description': 'Fictional activity', 'Input.Share': '2', 'Input.Classification': 'Permitted', 'Input.ValidFrom': '2026-01-01'}
    assert 'Simulation only:' in client.post('/Analyst/Activities', activity, '/Analyst/Activities?ShowAdd=true')
    assert 'Revenue share must be between' in client.post('/Analyst/Activities', activity | {'Input.Share': '101'}, '/Analyst/Activities?ShowAdd=true')
    statement = {'Input.Company': 'CLOG', 'Input.PeriodEnd': '2026-09-30', 'Input.Debt': '100', 'Input.Deposits': '10', 'Input.Revenue': '1000', 'Input.NonCompliantIncome': '20', 'Input.Assets': '2000', 'Input.LiquidAssets': '500'}
    assert 'Simulation only:' in client.post('/Analyst/Statements/Add', statement)
    assert 'income cannot exceed total revenue' in client.post('/Analyst/Statements/Add', statement | {'Input.NonCompliantIncome': '1001'})
    assert 'Liquid assets cannot exceed total assets' in client.post('/Analyst/Statements/Add', statement | {'Input.LiquidAssets': '2001'})
    assert 'same company and period end' in client.post('/Analyst/Statements/Add', statement | {'Input.CorrectsId': 'ndfd-2025-v2'})
    invite = {'Input.Name': 'Demo Student', 'Input.Email': 'student@example.com', 'Input.Role': 'Investor'}
    assert 'No email was sent or account created' in client.post('/Admin/Users?handler=Save', invite)
    assert 'Select a listed role.' in client.post('/Admin/Users?handler=Save', invite | {'Input.Role': 'forged'})
    assert 'Simulated suspension' in client.post('/Admin/Users?handler=Suspend', {'id': '1'})
    assert 'Simulated company shown' in client.post('/Admin/Companies?handler=Add', {'Company.Name': 'Fictional Foods', 'Company.Sector': 'Food and beverage'}, '/Admin/Companies?form=add')
    assert 'Choose two different sectors.' in client.post('/Admin/Companies?handler=Merge', {'Merge.Source': 'Textiles', 'Merge.Target': 'Textiles'}, '/Admin/Companies?form=merge')
    assert 'Simulated merge' in client.post('/Admin/Companies?handler=Merge', {'Merge.Source': 'Textiles', 'Merge.Target': 'Transport'}, '/Admin/Companies?form=merge')
    quote = {'Quote.Ticker': 'NDFD', 'Quote.Price': '49.25', 'Quote.AsOf': '2026-12-09T15:30', 'Quote.Source': 'Exchange feed'}
    assert 'Simulated NDFD quote' in client.post('/Admin/Stocks?handler=Price', quote)
    assert 'Use at most two decimal places.' in client.post('/Admin/Stocks?handler=Price', quote | {'Quote.Price': '49.251'})
    assert 'Select a known listing.' in client.post('/Admin/Stocks?handler=Price', quote | {'Quote.Ticker': 'forged'})
    assert 'Simulated listing shown' in client.post('/Admin/Stocks?handler=Add', {'Listing.Ticker': 'DEMO', 'Listing.Company': 'Nile Delta Foods'})
    print(f'PASS: {client.checks} requests; page routes and linked navigation, wallet balances, every feature POST, invalid/forged inputs, read-only Admin standards')



if __name__ == '__main__':
    main()
