SET QUOTED_IDENTIFIER ON;
-- Mizan Phase 1: run once inside a newly created empty database.
-- Names follow sharia_logical_erd.drawio (phase4, 25 November 2026).
-- Datetimes are UTC by convention. No real authentication is implemented.
SET NOCOUNT ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;

CREATE TABLE dbo.[User] (
    user_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_User PRIMARY KEY,
    email nvarchar(254) NOT NULL CONSTRAINT UQ_User_Email UNIQUE,
    password_hash nvarchar(512) NOT NULL,
    role nvarchar(20) NOT NULL,
    account_status nvarchar(12) NOT NULL CONSTRAINT DF_User_Status DEFAULT N'Active',
    full_name nvarchar(100) NOT NULL,
    risk_level nvarchar(6) NULL,
    created_at datetime2(0) NOT NULL CONSTRAINT DF_User_Created DEFAULT SYSUTCDATETIME(),
    CONSTRAINT CK_User_Role CHECK (role IN (N'Investor', N'Sharia Analyst', N'Admin')),
    CONSTRAINT CK_User_Status CHECK (account_status IN (N'Active', N'Suspended')),
    CONSTRAINT CK_User_Risk CHECK (risk_level IS NULL OR (role = N'Investor' AND risk_level IN (N'Low', N'Medium', N'High'))),
    CONSTRAINT CK_User_Email CHECK (LEN(LTRIM(RTRIM(email))) > 0),
    CONSTRAINT CK_User_Name CHECK (LEN(LTRIM(RTRIM(full_name))) >= 2)
);

CREATE TABLE dbo.Sector (
    sector_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Sector PRIMARY KEY,
    name nvarchar(100) NOT NULL CONSTRAINT UQ_Sector_Name UNIQUE,
    active bit NOT NULL CONSTRAINT DF_Sector_Active DEFAULT 1,
    merged_into_sector_id int NULL,
    CONSTRAINT FK_Sector_Merge FOREIGN KEY (merged_into_sector_id) REFERENCES dbo.Sector(sector_id),
    CONSTRAINT CK_Sector_Merge CHECK (merged_into_sector_id IS NULL OR (merged_into_sector_id <> sector_id AND active = 0)),
    CONSTRAINT CK_Sector_Name CHECK (LEN(LTRIM(RTRIM(name))) > 0)
);

CREATE TABLE dbo.Company (
    company_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Company PRIMARY KEY,
    sector_id int NOT NULL,
    name nvarchar(150) NOT NULL CONSTRAINT UQ_Company_Name UNIQUE,
    active bit NOT NULL CONSTRAINT DF_Company_Active DEFAULT 1,
    merged_into_company_id int NULL,
    CONSTRAINT FK_Company_Sector FOREIGN KEY (sector_id) REFERENCES dbo.Sector(sector_id),
    CONSTRAINT FK_Company_Merge FOREIGN KEY (merged_into_company_id) REFERENCES dbo.Company(company_id),
    CONSTRAINT CK_Company_Merge CHECK (merged_into_company_id IS NULL OR (merged_into_company_id <> company_id AND active = 0)),
    CONSTRAINT CK_Company_Name CHECK (LEN(LTRIM(RTRIM(name))) > 0)
);

CREATE TABLE dbo.Stock (
    stock_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Stock PRIMARY KEY,
    company_id int NOT NULL,
    ticker nvarchar(16) NOT NULL CONSTRAINT UQ_Stock_Ticker UNIQUE,
    current_status nvarchar(20) NOT NULL CONSTRAINT DF_Stock_Status DEFAULT N'Under review',
    CONSTRAINT FK_Stock_Company FOREIGN KEY (company_id) REFERENCES dbo.Company(company_id),
    CONSTRAINT CK_Stock_Status CHECK (current_status IN (N'Compliant', N'Non-compliant', N'Under review')),
    CONSTRAINT CK_Stock_Ticker CHECK (LEN(LTRIM(RTRIM(ticker))) > 0)
);

CREATE TABLE dbo.Portfolio (
    portfolio_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Portfolio PRIMARY KEY,
    owner_user_id int NOT NULL,
    name nvarchar(100) NOT NULL,
    created_at datetime2(0) NOT NULL CONSTRAINT DF_Portfolio_Created DEFAULT SYSUTCDATETIME(),
    CONSTRAINT FK_Portfolio_Owner FOREIGN KEY (owner_user_id) REFERENCES dbo.[User](user_id),
    CONSTRAINT CK_Portfolio_Name CHECK (LEN(LTRIM(RTRIM(name))) > 0)
);

CREATE TABLE dbo.Portfolio_Holding (
    holding_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Portfolio_Holding PRIMARY KEY,
    portfolio_id int NOT NULL,
    stock_id int NOT NULL,
    quantity decimal(19,4) NOT NULL,
    avg_purchase_price decimal(19,4) NOT NULL,
    closed_at datetime2(0) NULL,
    CONSTRAINT FK_Holding_Portfolio FOREIGN KEY (portfolio_id) REFERENCES dbo.Portfolio(portfolio_id),
    CONSTRAINT FK_Holding_Stock FOREIGN KEY (stock_id) REFERENCES dbo.Stock(stock_id),
    CONSTRAINT UQ_Holding_Portfolio_Stock UNIQUE (portfolio_id, stock_id),
    -- This candidate key lets a transaction verify its portfolio and stock too.
    CONSTRAINT UQ_Holding_Context UNIQUE (holding_id, portfolio_id, stock_id),
    CONSTRAINT CK_Holding_Values CHECK (quantity >= 0 AND avg_purchase_price >= 0),
    CONSTRAINT CK_Holding_Closed CHECK ((quantity = 0 AND closed_at IS NOT NULL) OR (quantity > 0 AND closed_at IS NULL))
);

CREATE TABLE dbo.[Transaction] (
    transaction_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Transaction PRIMARY KEY,
    portfolio_id int NOT NULL,
    stock_id int NOT NULL,
    type varchar(4) NOT NULL,
    quantity decimal(19,4) NOT NULL,
    unit_price decimal(19,4) NOT NULL,
    transacted_at datetime2(0) NOT NULL,
    holding_id int NOT NULL,
    request_id uniqueidentifier NULL,
    CONSTRAINT FK_Transaction_Portfolio FOREIGN KEY (portfolio_id) REFERENCES dbo.Portfolio(portfolio_id),
    CONSTRAINT FK_Transaction_Stock FOREIGN KEY (stock_id) REFERENCES dbo.Stock(stock_id),
    CONSTRAINT FK_Transaction_Holding FOREIGN KEY (holding_id, portfolio_id, stock_id)
        REFERENCES dbo.Portfolio_Holding(holding_id, portfolio_id, stock_id),
    CONSTRAINT CK_Transaction_Type CHECK (type IN ('BUY', 'SELL')),
    CONSTRAINT CK_Transaction_Values CHECK (quantity > 0 AND unit_price > 0)
);

CREATE UNIQUE INDEX UX_Transaction_Request ON dbo.[Transaction](portfolio_id, request_id)
    WHERE request_id IS NOT NULL;

CREATE TABLE dbo.Price_Quote (
    price_quote_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Price_Quote PRIMARY KEY,
    stock_id int NOT NULL,
    price decimal(19,4) NOT NULL,
    as_of_timestamp datetime2(0) NOT NULL,
    source nvarchar(100) NOT NULL,
    CONSTRAINT FK_Price_Quote_Stock FOREIGN KEY (stock_id) REFERENCES dbo.Stock(stock_id),
    CONSTRAINT UQ_Price_Quote_Context UNIQUE (price_quote_id, stock_id),
    CONSTRAINT CK_Price_Quote_Price CHECK (price > 0),
    CONSTRAINT CK_Price_Quote_Source CHECK (LEN(LTRIM(RTRIM(source))) > 0)
);

CREATE TABLE dbo.Compliance_Standard (
    standard_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Compliance_Standard PRIMARY KEY,
    name nvarchar(80) NOT NULL,
    version nvarchar(30) NOT NULL,
    active bit NOT NULL CONSTRAINT DF_Standard_Active DEFAULT 0,
    CONSTRAINT UQ_Standard_Name_Version UNIQUE (name, version),
    CONSTRAINT CK_Standard_Name CHECK (LEN(LTRIM(RTRIM(name))) > 0 AND LEN(LTRIM(RTRIM(version))) > 0)
);

CREATE TABLE dbo.Metric_Definition (
    metric_definition_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Metric_Definition PRIMARY KEY,
    name nvarchar(140) NOT NULL CONSTRAINT UQ_Metric_Definition_Name UNIQUE,
    unit nvarchar(30) NOT NULL,
    CONSTRAINT CK_Metric_Definition_Text CHECK (LEN(LTRIM(RTRIM(name))) > 0 AND LEN(LTRIM(RTRIM(unit))) > 0)
);

CREATE TABLE dbo.Financial_Statement (
    statement_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Financial_Statement PRIMARY KEY,
    company_id int NOT NULL,
    version_no int NOT NULL,
    period_end date NOT NULL,
    corrected_from int NULL,
    submitted_by_user_id int NOT NULL,
    submitted_at datetime2(0) NOT NULL CONSTRAINT DF_Statement_Submitted DEFAULT SYSUTCDATETIME(),
    archived_at datetime2(0) NULL,
    CONSTRAINT FK_Statement_Company FOREIGN KEY (company_id) REFERENCES dbo.Company(company_id),
    CONSTRAINT FK_Statement_Correction FOREIGN KEY (corrected_from) REFERENCES dbo.Financial_Statement(statement_id),
    CONSTRAINT FK_Statement_Submitter FOREIGN KEY (submitted_by_user_id) REFERENCES dbo.[User](user_id),
    CONSTRAINT UQ_Statement_Company_Period_Version UNIQUE (company_id, period_end, version_no),
    CONSTRAINT CK_Statement_Version CHECK (version_no > 0),
    CONSTRAINT CK_Statement_Correction CHECK (corrected_from IS NULL OR corrected_from <> statement_id),
    CONSTRAINT CK_Statement_Archive CHECK (archived_at IS NULL OR archived_at >= submitted_at)
);

CREATE TABLE dbo.Financial_Metric (
    financial_metric_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Financial_Metric PRIMARY KEY,
    statement_id int NOT NULL,
    metric_definition_id int NOT NULL,
    measured_value decimal(19,4) NOT NULL,
    CONSTRAINT FK_Financial_Metric_Statement FOREIGN KEY (statement_id) REFERENCES dbo.Financial_Statement(statement_id),
    CONSTRAINT FK_Financial_Metric_Definition FOREIGN KEY (metric_definition_id) REFERENCES dbo.Metric_Definition(metric_definition_id),
    CONSTRAINT UQ_Financial_Metric UNIQUE (statement_id, metric_definition_id),
    CONSTRAINT CK_Financial_Metric_Value CHECK (measured_value >= 0)
);

CREATE TABLE dbo.Compliance_Rule (
    rule_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Compliance_Rule PRIMARY KEY,
    standard_id int NOT NULL,
    metric_definition_id int NOT NULL,
    threshold decimal(19,4) NOT NULL,
    operator varchar(2) NOT NULL,
    active bit NOT NULL CONSTRAINT DF_Rule_Active DEFAULT 1,
    created_by_user_id int NOT NULL,
    updated_at datetime2(0) NOT NULL CONSTRAINT DF_Rule_Updated DEFAULT SYSUTCDATETIME(),
    CONSTRAINT FK_Rule_Standard FOREIGN KEY (standard_id) REFERENCES dbo.Compliance_Standard(standard_id),
    CONSTRAINT FK_Rule_Metric FOREIGN KEY (metric_definition_id) REFERENCES dbo.Metric_Definition(metric_definition_id),
    CONSTRAINT FK_Rule_Creator FOREIGN KEY (created_by_user_id) REFERENCES dbo.[User](user_id),
    CONSTRAINT UQ_Rule_Standard UNIQUE (rule_id, standard_id),
    CONSTRAINT CK_Rule_Threshold CHECK (threshold >= 0),
    CONSTRAINT CK_Rule_Operator CHECK (operator IN ('<=', '>=', '<', '>', '='))
);

CREATE TABLE dbo.Compliance_Result (
    result_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Compliance_Result PRIMARY KEY,
    stock_id int NOT NULL,
    statement_id int NOT NULL,
    standard_id int NOT NULL,
    evaluated_at datetime2(0) NOT NULL CONSTRAINT DF_Result_Evaluated DEFAULT SYSUTCDATETIME(),
    automated_outcome nvarchar(20) NOT NULL,
    status nvarchar(20) NOT NULL,
    trigger_type varchar(6) NOT NULL,
    triggered_by_user_id int NULL,
    reason_summary nvarchar(1000) NOT NULL,
    price_quote_id int NOT NULL,
    CONSTRAINT FK_Result_Stock FOREIGN KEY (stock_id) REFERENCES dbo.Stock(stock_id),
    CONSTRAINT FK_Result_Statement FOREIGN KEY (statement_id) REFERENCES dbo.Financial_Statement(statement_id),
    CONSTRAINT FK_Result_Standard FOREIGN KEY (standard_id) REFERENCES dbo.Compliance_Standard(standard_id),
    CONSTRAINT FK_Result_Trigger_User FOREIGN KEY (triggered_by_user_id) REFERENCES dbo.[User](user_id),
    CONSTRAINT FK_Result_Quote FOREIGN KEY (price_quote_id, stock_id) REFERENCES dbo.Price_Quote(price_quote_id, stock_id),
    CONSTRAINT UQ_Result_Standard UNIQUE (result_id, standard_id),
    CONSTRAINT CK_Result_Outcome CHECK (automated_outcome IN (N'Compliant', N'Non-compliant', N'Under review')),
    CONSTRAINT CK_Result_Status CHECK (status IN (N'Compliant', N'Non-compliant', N'Under review')),
    CONSTRAINT CK_Result_Trigger CHECK ((trigger_type = 'AUTO' AND triggered_by_user_id IS NULL) OR (trigger_type = 'MANUAL' AND triggered_by_user_id IS NOT NULL))
);

CREATE TABLE dbo.Rule_Evaluation (
    evaluation_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Rule_Evaluation PRIMARY KEY,
    result_id int NOT NULL,
    rule_id int NOT NULL,
    measured_value decimal(19,4) NOT NULL,
    passed bit NOT NULL,
    standard_id int NOT NULL,
    CONSTRAINT FK_Evaluation_Result_Standard FOREIGN KEY (result_id, standard_id) REFERENCES dbo.Compliance_Result(result_id, standard_id),
    CONSTRAINT FK_Evaluation_Rule_Standard FOREIGN KEY (rule_id, standard_id) REFERENCES dbo.Compliance_Rule(rule_id, standard_id),
    CONSTRAINT UQ_Evaluation_Result_Rule UNIQUE (result_id, rule_id),
    CONSTRAINT CK_Evaluation_Value CHECK (measured_value >= 0)
);

CREATE TABLE dbo.Ruling (
    ruling_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Ruling PRIMARY KEY,
    result_id int NOT NULL,
    analyst_user_id int NOT NULL,
    decision nvarchar(20) NOT NULL,
    justification nvarchar(2000) NOT NULL,
    decided_at datetime2(0) NOT NULL CONSTRAINT DF_Ruling_Decided DEFAULT SYSUTCDATETIME(),
    CONSTRAINT FK_Ruling_Result FOREIGN KEY (result_id) REFERENCES dbo.Compliance_Result(result_id),
    CONSTRAINT FK_Ruling_Analyst FOREIGN KEY (analyst_user_id) REFERENCES dbo.[User](user_id),
    CONSTRAINT CK_Ruling_Decision CHECK (decision IN (N'Compliant', N'Non-compliant', N'Under review')),
    CONSTRAINT CK_Ruling_Justification CHECK (LEN(LTRIM(RTRIM(justification))) >= 20)
);

CREATE TABLE dbo.Business_Activity (
    activity_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Business_Activity PRIMARY KEY,
    name nvarchar(150) NOT NULL CONSTRAINT UQ_Business_Activity_Name UNIQUE,
    description nvarchar(1000) NOT NULL,
    CONSTRAINT CK_Business_Activity_Name CHECK (LEN(LTRIM(RTRIM(name))) > 0)
);

CREATE TABLE dbo.Company_Activity (
    company_activity_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Company_Activity PRIMARY KEY,
    company_id int NOT NULL,
    activity_id int NOT NULL,
    standard_id int NOT NULL,
    revenue_share decimal(9,4) NOT NULL,
    classification nvarchar(12) NOT NULL,
    valid_from date NOT NULL,
    version_no int NOT NULL,
    CONSTRAINT FK_Activity_Company FOREIGN KEY (company_id) REFERENCES dbo.Company(company_id),
    CONSTRAINT FK_Activity_Definition FOREIGN KEY (activity_id) REFERENCES dbo.Business_Activity(activity_id),
    CONSTRAINT FK_Activity_Standard FOREIGN KEY (standard_id) REFERENCES dbo.Compliance_Standard(standard_id),
    CONSTRAINT UQ_Company_Activity_Version UNIQUE (company_id, activity_id, standard_id, version_no),
    CONSTRAINT CK_Activity_Share CHECK (revenue_share BETWEEN 0 AND 100),
    CONSTRAINT CK_Activity_Classification CHECK (classification IN (N'Permitted', N'Doubtful', N'Prohibited')),
    CONSTRAINT CK_Activity_Version CHECK (version_no > 0)
);

CREATE TABLE dbo.Compliance_Result_Activity (
    result_activity_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Compliance_Result_Activity PRIMARY KEY,
    result_id int NOT NULL,
    company_activity_id int NOT NULL,
    CONSTRAINT FK_Result_Activity_Result FOREIGN KEY (result_id) REFERENCES dbo.Compliance_Result(result_id),
    CONSTRAINT FK_Result_Activity_Company_Activity FOREIGN KEY (company_activity_id) REFERENCES dbo.Company_Activity(company_activity_id),
    CONSTRAINT UQ_Result_Activity UNIQUE (result_id, company_activity_id)
);

CREATE TABLE dbo.Alert (
    alert_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Alert PRIMARY KEY,
    recipient_user_id int NOT NULL,
    result_id int NOT NULL,
    state varchar(9) NOT NULL CONSTRAINT DF_Alert_State DEFAULT 'open',
    created_at datetime2(0) NOT NULL CONSTRAINT DF_Alert_Created DEFAULT SYSUTCDATETIME(),
    previous_status nvarchar(20) NOT NULL,
    new_status nvarchar(20) NOT NULL,
    handled_at datetime2(0) NULL,
    dismissed_at datetime2(0) NULL,
    archived_at datetime2(0) NULL,
    portfolio_id int NOT NULL,
    CONSTRAINT FK_Alert_Recipient FOREIGN KEY (recipient_user_id) REFERENCES dbo.[User](user_id),
    CONSTRAINT FK_Alert_Result FOREIGN KEY (result_id) REFERENCES dbo.Compliance_Result(result_id),
    CONSTRAINT FK_Alert_Portfolio FOREIGN KEY (portfolio_id) REFERENCES dbo.Portfolio(portfolio_id),
    CONSTRAINT CK_Alert_State CHECK (state IN ('open', 'handled', 'dismissed')),
    CONSTRAINT CK_Alert_Previous CHECK (previous_status IN (N'Compliant', N'Non-compliant', N'Under review')),
    CONSTRAINT CK_Alert_New CHECK (new_status IN (N'Compliant', N'Non-compliant', N'Under review')),
    CONSTRAINT CK_Alert_Handled CHECK ((state = 'handled' AND handled_at IS NOT NULL) OR (state <> 'handled' AND handled_at IS NULL)),
    CONSTRAINT CK_Alert_Handled_Date CHECK (handled_at IS NULL OR handled_at >= created_at),
    CONSTRAINT CK_Alert_Archived_Date CHECK (archived_at IS NULL OR archived_at >= created_at),
    CONSTRAINT CK_Alert_Dismissed_Date CHECK (
        (state = 'dismissed' AND dismissed_at IS NOT NULL AND dismissed_at >= created_at
            AND (archived_at IS NULL OR archived_at >= dismissed_at))
        OR (state <> 'dismissed' AND dismissed_at IS NULL AND archived_at IS NULL))
);

CREATE INDEX IX_Alert_ArchiveDue ON dbo.Alert(state, archived_at, dismissed_at);

CREATE TABLE dbo.Report (
    report_id int IDENTITY(1,1) NOT NULL CONSTRAINT PK_Report PRIMARY KEY,
    requester_user_id int NOT NULL,
    report_type nvarchar(30) NOT NULL,
    filter_parameters nvarchar(2000) NOT NULL,
    generated_at datetime2(0) NOT NULL CONSTRAINT DF_Report_Generated DEFAULT SYSUTCDATETIME(),
    portfolio_id int NULL,
    stock_id int NULL,
    company_id int NULL,
    request_id uniqueidentifier NULL,
    CONSTRAINT FK_Report_Requester FOREIGN KEY (requester_user_id) REFERENCES dbo.[User](user_id),
    CONSTRAINT FK_Report_Portfolio FOREIGN KEY (portfolio_id) REFERENCES dbo.Portfolio(portfolio_id),
    CONSTRAINT FK_Report_Stock FOREIGN KEY (stock_id) REFERENCES dbo.Stock(stock_id),
    CONSTRAINT FK_Report_Company FOREIGN KEY (company_id) REFERENCES dbo.Company(company_id),
    CONSTRAINT CK_Report_Type CHECK (report_type IN (N'Compliance summary', N'Stock detail')),
    CONSTRAINT CK_Report_Exactly_One_Scope CHECK (
        (CASE WHEN portfolio_id IS NULL THEN 0 ELSE 1 END) +
        (CASE WHEN stock_id IS NULL THEN 0 ELSE 1 END) +
        (CASE WHEN company_id IS NULL THEN 0 ELSE 1 END) = 1)
);

CREATE UNIQUE INDEX UX_Report_Request ON dbo.Report(requester_user_id, request_id)
    WHERE request_id IS NOT NULL;

COMMIT TRANSACTION;
