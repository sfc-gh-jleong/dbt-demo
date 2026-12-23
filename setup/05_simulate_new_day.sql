-- =============================================================================
-- 05 · simulate_new_day(): append one "business day" of source data   (Modules 2 + 5)
-- =============================================================================
--   snow sql -f setup/05_simulate_new_day.sql
--   CALL DBT_DEMO.DBT_PROJECTS.SIMULATE_NEW_DAY();          -- normal day
--   CALL DBT_DEMO.DBT_PROJECTS.SIMULATE_NEW_DAY(TRUE);      -- carrier feed sends a bad currency code
--
-- Each call stamps every new/changed row with the same _loaded_at, which is exactly what
-- the incremental models and `dbt source freshness` key on. What one call does:
--   * expires policies that reached their expiration date; ~84% of them renew (new term)
--   * writes 40 new-business policies (+ bound quotes, coverages, first invoice)
--   * mid-term endorsements and a few cancellations
--   * a carrier commission "download" for every transaction not yet on a statement
--   * new claims, claim payments, closures; customer payments; CRM leads + activities
--   * occasionally changes a commission rate or moves a producer (SCD2 snapshot fodder)
-- With INJECT_BAD_CURRENCY => TRUE one carrier's lines arrive with currency 'US$', which
-- fails the accepted_values test on stg_carrier__commission_statement_lines (Module 5 lab).
-- =============================================================================

USE ROLE DBT_DEMO_ADMIN;

CREATE OR REPLACE PROCEDURE DBT_DEMO.DBT_PROJECTS.SIMULATE_NEW_DAY(INJECT_BAD_CURRENCY BOOLEAN DEFAULT FALSE)
RETURNS VARCHAR
LANGUAGE SQL
COMMENT = 'dbt demo: appends one business day of synthetic source data to DBT_DEMO.RAW_*'
EXECUTE AS OWNER
AS
$$
DECLARE
  run_ts TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP();
  max_policy_id INT;
  max_orig INT;
  max_tx_id INT;
  max_cov_id INT;
  max_quote_id INT;
  max_stmt_id INT;
  max_line_id INT;
  max_claim_id INT;
  max_reserve_id INT;
  max_cpay_id INT;
  max_invoice_id INT;
  max_inv_line_id INT;
  max_payment_id INT;
  max_lead_id INT;
  max_opp_id INT;
  max_activity_id INT;
  n_renewed INT DEFAULT 0;
  n_expired INT DEFAULT 0;
  n_new INT DEFAULT 0;
  n_lines INT DEFAULT 0;
  n_claims INT DEFAULT 0;
BEGIN
  BEGIN TRANSACTION;

  SELECT COALESCE(MAX(policy_id), 0), COALESCE(MAX(TRY_TO_NUMBER(SUBSTR(policy_number, 2, 8))), 0)
    INTO :max_policy_id, :max_orig FROM DBT_DEMO.RAW_AMS.POLICIES;
  SELECT COALESCE(MAX(transaction_id), 0) INTO :max_tx_id FROM DBT_DEMO.RAW_AMS.POLICY_TRANSACTIONS;
  SELECT COALESCE(MAX(coverage_id), 0) INTO :max_cov_id FROM DBT_DEMO.RAW_AMS.COVERAGES;
  SELECT COALESCE(MAX(quote_id), 0) INTO :max_quote_id FROM DBT_DEMO.RAW_AMS.QUOTES;

  -- 1. Renewals: policies that reached expiration. Insert renewal terms, then expire the prior term.
  INSERT INTO DBT_DEMO.RAW_AMS.POLICIES
    (policy_id, policy_number, client_id, producer_id, carrier_id, product_id, lob_code, state_code, term_number,
     prior_policy_id, effective_date, expiration_date, term_months, written_premium, policy_status, cancel_date,
     payment_plan_code, created_at, _updated_at, _loaded_at)
  SELECT :max_policy_id + ROW_NUMBER() OVER (ORDER BY p.policy_id),
         SUBSTR(p.policy_number, 1, 9) || '-' || LPAD(p.term_number + 1, 2, '0'),
         p.client_id, p.producer_id, p.carrier_id, p.product_id, p.lob_code, p.state_code, p.term_number + 1,
         p.policy_id, p.expiration_date, DATEADD(month, p.term_months, p.expiration_date), p.term_months,
         ROUND(p.written_premium * UNIFORM(0.97::float, 1.12::float, RANDOM()), 2),
         IFF(DATEADD(month, p.term_months, p.expiration_date) <= CURRENT_DATE(), 'Expired', 'Active'), NULL,
         p.payment_plan_code, :run_ts::timestamp_ntz, :run_ts::timestamp_ntz, :run_ts
  FROM DBT_DEMO.RAW_AMS.POLICIES p
  WHERE p.policy_status = 'Active' AND p.expiration_date <= CURRENT_DATE()
    AND ABS(HASH(p.policy_id, 'renew')) % 100 < 84;
  n_renewed := SQLROWCOUNT;

  UPDATE DBT_DEMO.RAW_AMS.POLICIES
  SET policy_status = 'Expired', _updated_at = :run_ts::timestamp_ntz, _loaded_at = :run_ts
  WHERE policy_status = 'Active' AND expiration_date <= CURRENT_DATE() AND _loaded_at < :run_ts;
  n_expired := SQLROWCOUNT;

  SELECT MAX(policy_id) INTO :max_policy_id FROM DBT_DEMO.RAW_AMS.POLICIES;

  -- 2. New business: 40 policies for randomly chosen existing clients.
  INSERT INTO DBT_DEMO.RAW_AMS.POLICIES
    (policy_id, policy_number, client_id, producer_id, carrier_id, product_id, lob_code, state_code, term_number,
     prior_policy_id, effective_date, expiration_date, term_months, written_premium, policy_status, cancel_date,
     payment_plan_code, created_at, _updated_at, _loaded_at)
  WITH c AS (
    SELECT client_id, client_type, state_code, primary_producer_id, UNIFORM(0::float, 1::float, RANDOM()) AS r
    FROM DBT_DEMO.RAW_AMS.CLIENTS SAMPLE (40 ROWS)
  ),
  l AS (
    SELECT c.*,
           CASE WHEN client_type = 'Personal' THEN IFF(r < 0.5, 'PAUTO', IFF(r < 0.8, 'HOME', 'UMB'))
                ELSE IFF(r < 0.4, 'BOP', IFF(r < 0.7, 'GL', 'CYBER')) END AS lob_code
    FROM c
  ),
  pr AS (
    SELECT lob_code, product_id, carrier_id,
           ROW_NUMBER() OVER (PARTITION BY lob_code ORDER BY product_id) AS rn,
           COUNT(*) OVER (PARTITION BY lob_code) AS cnt
    FROM DBT_DEMO.RAW_CARRIER.PRODUCTS
  )
  SELECT :max_policy_id + ROW_NUMBER() OVER (ORDER BY l.client_id),
         'P' || LPAD(:max_orig + ROW_NUMBER() OVER (ORDER BY l.client_id), 8, '0') || '-01',
         l.client_id, l.primary_producer_id, pr.carrier_id, pr.product_id, l.lob_code, l.state_code, 1, NULL,
         CURRENT_DATE(), DATEADD(month, IFF(l.lob_code = 'PAUTO', 6, 12), CURRENT_DATE()), IFF(l.lob_code = 'PAUTO', 6, 12),
         ROUND(lob.avg_annual_premium * (0.4 + 1.8 * UNIFORM(0::float, 1::float, RANDOM())) * IFF(l.lob_code = 'PAUTO', 0.5, 1), 2),
         'Active', NULL, 'ANNUAL', :run_ts::timestamp_ntz, :run_ts::timestamp_ntz, :run_ts
  FROM l
  JOIN pr ON pr.lob_code = l.lob_code AND pr.rn = 1 + (ABS(HASH(l.client_id, :run_ts)) % pr.cnt)
  JOIN DBT_DEMO.RAW_REF.LINES_OF_BUSINESS lob ON lob.lob_code = l.lob_code;
  n_new := SQLROWCOUNT;

  -- 3. Transactions for today's new + renewal terms, endorsements, cancellations.
  INSERT INTO DBT_DEMO.RAW_AMS.POLICY_TRANSACTIONS
    (transaction_id, policy_id, transaction_type, transaction_date, transaction_effective_date, premium_change, entered_at, _loaded_at)
  WITH tx AS (
    SELECT policy_id, IFF(term_number = 1, 'NEW', 'RENEW') AS transaction_type, effective_date AS eff,
           written_premium AS premium_change
    FROM DBT_DEMO.RAW_AMS.POLICIES WHERE _loaded_at = :run_ts AND created_at = :run_ts::timestamp_ntz
    UNION ALL
    SELECT policy_id, 'ENDORSE', CURRENT_DATE(), ROUND(written_premium * UNIFORM(-0.08::float, 0.15::float, RANDOM()), 2)
    FROM (SELECT * FROM DBT_DEMO.RAW_AMS.POLICIES WHERE policy_status = 'Active' AND _loaded_at < :run_ts) SAMPLE (100 ROWS)
  )
  SELECT :max_tx_id + ROW_NUMBER() OVER (ORDER BY policy_id, transaction_type), policy_id, transaction_type,
         CURRENT_DATE(), eff, premium_change, :run_ts::timestamp_ntz, :run_ts
  FROM tx;

  SELECT MAX(transaction_id) INTO :max_tx_id FROM DBT_DEMO.RAW_AMS.POLICY_TRANSACTIONS;

  -- cancellations (10 per day): status change + pro-rata return premium
  UPDATE DBT_DEMO.RAW_AMS.POLICIES p
  SET policy_status = 'Cancelled', cancel_date = CURRENT_DATE(), _updated_at = :run_ts::timestamp_ntz, _loaded_at = :run_ts
  FROM (SELECT policy_id FROM DBT_DEMO.RAW_AMS.POLICIES
        WHERE policy_status = 'Active' AND _loaded_at < :run_ts AND effective_date < CURRENT_DATE()
        ORDER BY RANDOM() LIMIT 10) pick
  WHERE p.policy_id = pick.policy_id;

  INSERT INTO DBT_DEMO.RAW_AMS.POLICY_TRANSACTIONS
    (transaction_id, policy_id, transaction_type, transaction_date, transaction_effective_date, premium_change, entered_at, _loaded_at)
  SELECT :max_tx_id + ROW_NUMBER() OVER (ORDER BY policy_id), policy_id, 'CANCEL', CURRENT_DATE(), CURRENT_DATE(),
         -ROUND(written_premium * DATEDIFF(day, CURRENT_DATE(), expiration_date) / NULLIF(DATEDIFF(day, effective_date, expiration_date), 0), 2),
         :run_ts::timestamp_ntz, :run_ts
  FROM DBT_DEMO.RAW_AMS.POLICIES
  WHERE policy_status = 'Cancelled' AND cancel_date = CURRENT_DATE() AND _loaded_at = :run_ts;

  -- 4. Coverages + bound quotes for today's new/renewal terms
  INSERT INTO DBT_DEMO.RAW_AMS.COVERAGES
    (coverage_id, policy_id, coverage_code, coverage_name, limit_amount, deductible_amount, coverage_premium, _loaded_at)
  WITH new_terms AS (
    SELECT policy_id, lob_code, written_premium FROM DBT_DEMO.RAW_AMS.POLICIES
    WHERE _loaded_at = :run_ts AND created_at = :run_ts::timestamp_ntz
  ),
  template AS (
    SELECT lob_code, MIN(policy_id) AS template_policy_id FROM DBT_DEMO.RAW_AMS.POLICIES WHERE term_number = 1 GROUP BY lob_code
  )
  SELECT :max_cov_id + ROW_NUMBER() OVER (ORDER BY n.policy_id, c.coverage_code), n.policy_id, c.coverage_code, c.coverage_name,
         c.limit_amount, c.deductible_amount,
         ROUND(n.written_premium * c.coverage_premium / NULLIF(tp.written_premium, 0), 2), :run_ts
  FROM new_terms n
  JOIN template t ON t.lob_code = n.lob_code
  JOIN DBT_DEMO.RAW_AMS.POLICIES tp ON tp.policy_id = t.template_policy_id
  JOIN DBT_DEMO.RAW_AMS.COVERAGES c ON c.policy_id = t.template_policy_id;

  INSERT INTO DBT_DEMO.RAW_AMS.QUOTES
    (quote_id, client_id, producer_id, carrier_id, lob_code, quoted_premium, quote_date, quote_status, bound_policy_id, created_at, _loaded_at)
  SELECT :max_quote_id + ROW_NUMBER() OVER (ORDER BY policy_id), client_id, producer_id, carrier_id, lob_code,
         written_premium, DATEADD(day, -7, CURRENT_DATE()), 'Bound', policy_id, :run_ts::timestamp_ntz, :run_ts
  FROM DBT_DEMO.RAW_AMS.POLICIES WHERE _loaded_at = :run_ts AND term_number = 1 AND created_at = :run_ts::timestamp_ntz
  UNION ALL
  SELECT :max_quote_id + 1000 + ROW_NUMBER() OVER (ORDER BY client_id), client_id, primary_producer_id,
         1 + ABS(HASH(client_id, :run_ts)) % 25, IFF(client_type = 'Personal', 'HOME', 'GL'),
         ROUND(UNIFORM(800::float, 9000::float, RANDOM()), 2), CURRENT_DATE(), 'Open', NULL, :run_ts::timestamp_ntz, :run_ts
  FROM DBT_DEMO.RAW_AMS.CLIENTS SAMPLE (60 ROWS);

  -- 5. Carrier commission download: every transaction not yet on a statement line.
  SELECT COALESCE(MAX(statement_id), 0) INTO :max_stmt_id FROM DBT_DEMO.RAW_CARRIER.COMMISSION_STATEMENTS;
  SELECT COALESCE(MAX(statement_line_id), 0) INTO :max_line_id FROM DBT_DEMO.RAW_CARRIER.COMMISSION_STATEMENT_LINES;

  INSERT INTO DBT_DEMO.RAW_CARRIER.COMMISSION_STATEMENTS
    (statement_id, carrier_id, agency_id, statement_period, statement_date, statement_reference, line_count, _loaded_at)
  WITH unpaid AS (
    SELECT tx.transaction_id, tx.transaction_type, tx.transaction_date, tx.premium_change,
           p.policy_number, p.carrier_id, p.lob_code, p.term_number, p.effective_date, b.agency_id
    FROM DBT_DEMO.RAW_AMS.POLICY_TRANSACTIONS tx
    JOIN DBT_DEMO.RAW_AMS.POLICIES p ON p.policy_id = tx.policy_id
    JOIN DBT_DEMO.RAW_AMS.PRODUCERS pr ON pr.producer_id = p.producer_id
    JOIN DBT_DEMO.RAW_AMS.BRANCHES b ON b.branch_id = pr.branch_id
    LEFT JOIN DBT_DEMO.RAW_CARRIER.COMMISSION_STATEMENT_LINES l
      ON l.carrier_transaction_ref = 'CT' || LPAD(tx.transaction_id, 10, '0')
    WHERE l.statement_line_id IS NULL
      AND tx.transaction_date >= DATEADD(day, -45, CURRENT_DATE())   -- carriers don't back-pay old omissions
  )
  SELECT :max_stmt_id + ROW_NUMBER() OVER (ORDER BY carrier_id, agency_id), carrier_id, agency_id,
         DATE_TRUNC('month', CURRENT_DATE()), CURRENT_DATE(),
         'STM-' || carrier_id || '-' || agency_id || '-' || TO_CHAR(CURRENT_DATE(), 'YYYYMMDD') || '-' || TO_CHAR(:run_ts, 'HH24MISS'),
         COUNT(*), :run_ts
  FROM unpaid
  GROUP BY carrier_id, agency_id;

  INSERT INTO DBT_DEMO.RAW_CARRIER.COMMISSION_STATEMENT_LINES
    (statement_line_id, statement_id, policy_number, carrier_transaction_ref, commission_type_code,
     transaction_effective_date, written_premium, commission_rate, commission_amount, currency_code, _loaded_at)
  WITH unpaid AS (
    SELECT tx.transaction_id, tx.transaction_type, tx.transaction_date, tx.premium_change,
           p.policy_number, p.carrier_id, p.lob_code, p.term_number, p.effective_date, b.agency_id
    FROM DBT_DEMO.RAW_AMS.POLICY_TRANSACTIONS tx
    JOIN DBT_DEMO.RAW_AMS.POLICIES p ON p.policy_id = tx.policy_id
    JOIN DBT_DEMO.RAW_AMS.PRODUCERS pr ON pr.producer_id = p.producer_id
    JOIN DBT_DEMO.RAW_AMS.BRANCHES b ON b.branch_id = pr.branch_id
    LEFT JOIN DBT_DEMO.RAW_CARRIER.COMMISSION_STATEMENT_LINES l
      ON l.carrier_transaction_ref = 'CT' || LPAD(tx.transaction_id, 10, '0')
    WHERE l.statement_line_id IS NULL
      AND tx.transaction_date >= DATEADD(day, -45, CURRENT_DATE())   -- carriers don't back-pay old omissions
  ),
  bad_carrier AS (SELECT MIN(carrier_id) AS carrier_id FROM unpaid)
  SELECT :max_line_id + ROW_NUMBER() OVER (ORDER BY u.transaction_id), st.statement_id, u.policy_number,
         'CT' || LPAD(u.transaction_id, 10, '0'),
         CASE u.transaction_type WHEN 'NEW' THEN 'NB' WHEN 'RENEW' THEN 'RN' WHEN 'ENDORSE' THEN 'ENDT' ELSE 'CANC' END,
         u.transaction_date, u.premium_change,
         cs.commission_rate + IFF(ABS(HASH(u.transaction_id, 'var')) % 1000 < 30, 0.0150, 0),
         ROUND(u.premium_change * (cs.commission_rate + IFF(ABS(HASH(u.transaction_id, 'var')) % 1000 < 30, 0.0150, 0)), 2),
         IFF(:inject_bad_currency AND u.carrier_id = bc.carrier_id, 'US$', 'USD'),
         :run_ts
  FROM unpaid u
  CROSS JOIN bad_carrier bc
  JOIN DBT_DEMO.RAW_CARRIER.COMMISSION_STATEMENTS st
    ON st.carrier_id = u.carrier_id AND st.agency_id = u.agency_id AND st._loaded_at = :run_ts
  JOIN DBT_DEMO.RAW_CARRIER.COMMISSION_SCHEDULES cs
    ON cs.carrier_id = u.carrier_id AND cs.lob_code = u.lob_code
   AND cs.business_type = IFF(u.term_number = 1, 'NB', 'RN')
   AND u.effective_date BETWEEN cs.effective_from AND COALESCE(cs.effective_to, '9999-12-31'::date);
  n_lines := SQLROWCOUNT;

  -- 6. Claims: new claims, payments on open claims, closures
  SELECT COALESCE(MAX(claim_id), 0) INTO :max_claim_id FROM DBT_DEMO.RAW_CLAIMS.CLAIMS;
  SELECT COALESCE(MAX(reserve_id), 0) INTO :max_reserve_id FROM DBT_DEMO.RAW_CLAIMS.CLAIM_RESERVES;
  SELECT COALESCE(MAX(claim_payment_id), 0) INTO :max_cpay_id FROM DBT_DEMO.RAW_CLAIMS.CLAIM_PAYMENTS;

  INSERT INTO DBT_DEMO.RAW_CLAIMS.CLAIMS
    (claim_id, claim_number, policy_id, loss_date, reported_date, loss_cause, adjuster_id, _loaded_at, claim_status, closed_date, _updated_at)
  SELECT :max_claim_id + ROW_NUMBER() OVER (ORDER BY p.policy_id),
         'CLM-' || LPAD(:max_claim_id + ROW_NUMBER() OVER (ORDER BY p.policy_id), 8, '0'),
         p.policy_id, DATEADD(day, -2, CURRENT_DATE()), CURRENT_DATE(),
         GET(ARRAY_CONSTRUCT('Collision','Water Damage','Theft','Wind/Hail','Fire','Liability'), ABS(HASH(p.policy_id, :run_ts)) % 6)::varchar,
         (p.carrier_id - 1) * 8 + 1 + ABS(HASH(p.policy_id, 'adj')) % 8,
         :run_ts, 'Open', NULL, :run_ts::timestamp_ntz
  FROM (SELECT * FROM DBT_DEMO.RAW_AMS.POLICIES WHERE policy_status = 'Active' AND lob_code <> 'LIFE') p SAMPLE (15 ROWS);
  n_claims := SQLROWCOUNT;

  INSERT INTO DBT_DEMO.RAW_CLAIMS.CLAIM_RESERVES (reserve_id, claim_id, reserve_date, reserve_type, reserve_amount, _loaded_at)
  SELECT :max_reserve_id + ROW_NUMBER() OVER (ORDER BY c.claim_id), c.claim_id, CURRENT_DATE(), 'Initial',
         ROUND(p.written_premium * UNIFORM(0.3::float, 2.5::float, RANDOM()), 2), :run_ts
  FROM DBT_DEMO.RAW_CLAIMS.CLAIMS c JOIN DBT_DEMO.RAW_AMS.POLICIES p ON p.policy_id = c.policy_id
  WHERE c._loaded_at = :run_ts;

  INSERT INTO DBT_DEMO.RAW_CLAIMS.CLAIM_PAYMENTS (claim_payment_id, claim_id, payment_date, payment_type, payment_amount, _loaded_at)
  SELECT :max_cpay_id + ROW_NUMBER() OVER (ORDER BY claim_id), claim_id, CURRENT_DATE(),
         IFF(UNIFORM(0, 9, RANDOM()) = 0, 'Expense', 'Indemnity'), ROUND(UNIFORM(250::float, 12000::float, RANDOM()), 2), :run_ts
  FROM (SELECT * FROM DBT_DEMO.RAW_CLAIMS.CLAIMS WHERE claim_status = 'Open' AND _loaded_at < :run_ts) SAMPLE (25 ROWS);

  UPDATE DBT_DEMO.RAW_CLAIMS.CLAIMS c
  SET claim_status = 'Closed', closed_date = CURRENT_DATE(), _updated_at = :run_ts::timestamp_ntz, _loaded_at = :run_ts
  FROM (SELECT claim_id FROM DBT_DEMO.RAW_CLAIMS.CLAIMS
        WHERE claim_status = 'Open' AND reported_date < DATEADD(day, -60, CURRENT_DATE())
        ORDER BY RANDOM() LIMIT 10) pick
  WHERE c.claim_id = pick.claim_id;

  -- 7. Billing: first invoice for new business, customer payments on open invoices
  SELECT COALESCE(MAX(invoice_id), 0) INTO :max_invoice_id FROM DBT_DEMO.RAW_BILLING.INVOICES;
  SELECT COALESCE(MAX(invoice_line_id), 0) INTO :max_inv_line_id FROM DBT_DEMO.RAW_BILLING.INVOICE_LINES;
  SELECT COALESCE(MAX(payment_id), 0) INTO :max_payment_id FROM DBT_DEMO.RAW_BILLING.PAYMENTS;

  INSERT INTO DBT_DEMO.RAW_BILLING.INVOICES
    (invoice_id, policy_id, client_id, payment_plan_code, installment_number, invoice_date, due_date, invoice_status, _loaded_at)
  SELECT :max_invoice_id + ROW_NUMBER() OVER (ORDER BY policy_id), policy_id, client_id, 'ANNUAL', 1,
         CURRENT_DATE(), DATEADD(day, 30, CURRENT_DATE()), 'Issued', :run_ts
  FROM DBT_DEMO.RAW_AMS.POLICIES WHERE _loaded_at = :run_ts AND created_at = :run_ts::timestamp_ntz;

  INSERT INTO DBT_DEMO.RAW_BILLING.INVOICE_LINES (invoice_line_id, invoice_id, line_type, line_amount, _loaded_at)
  SELECT :max_inv_line_id + ROW_NUMBER() OVER (ORDER BY i.invoice_id, x.line_type), i.invoice_id, x.line_type,
         ROUND(p.written_premium * x.factor, 2), :run_ts
  FROM DBT_DEMO.RAW_BILLING.INVOICES i
  JOIN DBT_DEMO.RAW_AMS.POLICIES p ON p.policy_id = i.policy_id
  CROSS JOIN (SELECT column1 AS line_type, column2 AS factor FROM VALUES ('Premium', 1.0), ('Premium Tax', 0.03)) x
  WHERE i._loaded_at = :run_ts;

  INSERT INTO DBT_DEMO.RAW_BILLING.PAYMENTS (payment_id, invoice_id, payment_date, payment_amount, payment_method, _loaded_at)
  WITH open_invoices AS (
    SELECT i.invoice_id, SUM(l.line_amount) AS total
    FROM DBT_DEMO.RAW_BILLING.INVOICES i
    JOIN DBT_DEMO.RAW_BILLING.INVOICE_LINES l ON l.invoice_id = i.invoice_id
    WHERE i.invoice_status = 'Issued'
      AND NOT EXISTS (SELECT 1 FROM DBT_DEMO.RAW_BILLING.PAYMENTS pm WHERE pm.invoice_id = i.invoice_id)
    GROUP BY i.invoice_id
  )
  SELECT :max_payment_id + ROW_NUMBER() OVER (ORDER BY invoice_id), invoice_id, CURRENT_DATE(), total, 'ACH', :run_ts
  FROM open_invoices SAMPLE (300 ROWS);

  -- 8. CRM: new leads + follow-up activities
  SELECT COALESCE(MAX(lead_id), 0) INTO :max_lead_id FROM DBT_DEMO.RAW_CRM.LEADS;
  SELECT COALESCE(MAX(opportunity_id), 0) INTO :max_opp_id FROM DBT_DEMO.RAW_CRM.OPPORTUNITIES;
  SELECT COALESCE(MAX(activity_id), 0) INTO :max_activity_id FROM DBT_DEMO.RAW_CRM.ACTIVITIES;

  INSERT INTO DBT_DEMO.RAW_CRM.LEADS
    (lead_id, campaign_id, first_name, last_name, lead_source, assigned_producer_id, created_at, lead_status, converted_client_id, _loaded_at, email)
  SELECT :max_lead_id + SEQ4() + 1, 1 + UNIFORM(0, 39, RANDOM()), 'Lead', 'Prospect' || (:max_lead_id + SEQ4() + 1), 'Website',
         151 + UNIFORM(0, 849, RANDOM()), :run_ts::timestamp_ntz, 'New', NULL, :run_ts,
         'lead' || (:max_lead_id + SEQ4() + 1) || '@example.com'
  FROM TABLE(GENERATOR(ROWCOUNT => 60));

  INSERT INTO DBT_DEMO.RAW_CRM.OPPORTUNITIES
    (opportunity_id, lead_id, client_id, producer_id, lob_code, stage, estimated_premium, created_at, closed_at, _loaded_at)
  SELECT :max_opp_id + ROW_NUMBER() OVER (ORDER BY lead_id), lead_id, NULL, assigned_producer_id, 'HOME', 'Prospecting',
         ROUND(UNIFORM(800::float, 6000::float, RANDOM()), 2), :run_ts::timestamp_ntz, NULL, :run_ts
  FROM (SELECT * FROM DBT_DEMO.RAW_CRM.LEADS WHERE _loaded_at = :run_ts) SAMPLE (20 ROWS);

  INSERT INTO DBT_DEMO.RAW_CRM.ACTIVITIES (activity_id, opportunity_id, producer_id, activity_type, activity_at, _loaded_at)
  SELECT :max_activity_id + ROW_NUMBER() OVER (ORDER BY opportunity_id), opportunity_id, producer_id, 'Call',
         :run_ts::timestamp_ntz, :run_ts
  FROM (SELECT * FROM DBT_DEMO.RAW_CRM.OPPORTUNITIES WHERE closed_at IS NULL) SAMPLE (50 ROWS);

  -- 9. Slowly changing dimensions for the snapshots
  IF (UNIFORM(0::float, 1::float, RANDOM()) < 0.5) THEN
    UPDATE DBT_DEMO.RAW_CARRIER.COMMISSION_SCHEDULES s
    SET commission_rate = s.commission_rate + 0.0050, _updated_at = :run_ts::timestamp_ntz, _loaded_at = :run_ts
    FROM (SELECT schedule_id FROM DBT_DEMO.RAW_CARRIER.COMMISSION_SCHEDULES
          WHERE effective_to IS NULL ORDER BY RANDOM() LIMIT 1) pick
    WHERE s.schedule_id = pick.schedule_id;
  END IF;

  IF (UNIFORM(0::float, 1::float, RANDOM()) < 0.5) THEN
    UPDATE DBT_DEMO.RAW_AMS.PRODUCERS p
    SET branch_id = 1 + MOD(p.branch_id + 49, 150), _updated_at = :run_ts::timestamp_ntz, _loaded_at = :run_ts
    FROM (SELECT producer_id FROM DBT_DEMO.RAW_AMS.PRODUCERS
          WHERE producer_id > 150 AND producer_status = 'Active' ORDER BY RANDOM() LIMIT 1) pick
    WHERE p.producer_id = pick.producer_id;
  END IF;

  COMMIT;

  RETURN 'Simulated business day at ' || :run_ts::varchar || ': ' || n_renewed || ' renewals, ' || n_expired || ' expirations, '
         || n_new || ' new policies, ' || n_lines || ' commission lines, ' || n_claims || ' new claims'
         || IFF(:inject_bad_currency, ' (bad currency injected)', '');
EXCEPTION
  WHEN OTHER THEN
    ROLLBACK;
    RAISE;
END;
$$;

-- The prod task graph (setup/06_tasks.sql) and developers can call it.
USE ROLE SECURITYADMIN;
GRANT USAGE ON PROCEDURE DBT_DEMO.DBT_PROJECTS.SIMULATE_NEW_DAY(BOOLEAN) TO ROLE DBT_DEMO_TRANSFORMER;
GRANT USAGE ON PROCEDURE DBT_DEMO.DBT_PROJECTS.SIMULATE_NEW_DAY(BOOLEAN) TO ROLE DBT_DEMO_DEVELOPER;
