{#-
    Semantic view over commissions and premium (optional topic "Semantic views from dbt").
    Built with the Snowflake-Labs/dbt_semantic_view package; Cortex Analyst and the
    "Agency Commissions Analyst" agent (setup/07_intelligence_agent.sql) query it.
    Descriptions and synonyms live in the body: YAML descriptions don't reach semantic views.
-#}
{#- The package doesn't apply dbt `grants`, so access is granted in a post-hook. Cortex Analyst also
    checks SELECT on the underlying marts, so only roles that can read FINANCE + CORE can use it. -#}
{{
    config(
        materialized='semantic_view',
        copy_grants=true,
        post_hook="grant select on semantic view {{ this }} to role DBT_DEMO_FINANCE_ANALYST"
    )
}}

TABLES(
  commissions AS {{ ref('fct_commission_revenue') }}
    PRIMARY KEY (statement_line_id)
    COMMENT = 'Commission paid by carriers to agencies, one row per statement line',
  premium AS {{ ref('fct_written_premium') }}
    PRIMARY KEY (written_premium_key)
    COMMENT = 'Written premium by month, agency, producer, carrier and line of business',
  agencies AS {{ ref('dim_agency') }}
    PRIMARY KEY (agency_id)
    COMMENT = 'Independent agencies in the network',
  carriers AS {{ ref('dim_carrier') }}
    PRIMARY KEY (carrier_id)
    COMMENT = 'Insurance carriers',
  producers AS {{ ref('dim_producer') }}
    PRIMARY KEY (producer_id)
    COMMENT = 'Producers (agents) who write the business',
  lines AS {{ ref('dim_line_of_business') }}
    PRIMARY KEY (lob_code)
    COMMENT = 'Lines of business'
)
RELATIONSHIPS(
  commissions_to_agency AS commissions(agency_id) REFERENCES agencies,
  commissions_to_carrier AS commissions(carrier_id) REFERENCES carriers,
  commissions_to_producer AS commissions(producer_id) REFERENCES producers,
  commissions_to_line AS commissions(lob_code) REFERENCES lines,
  premium_to_agency AS premium(agency_id) REFERENCES agencies,
  premium_to_carrier AS premium(carrier_id) REFERENCES carriers,
  premium_to_producer AS premium(producer_id) REFERENCES producers,
  premium_to_line AS premium(lob_code) REFERENCES lines
)
FACTS(
  commissions.commission_amount AS commissions.commission_amount COMMENT = 'Commission on the statement line (negative for chargebacks)',
  commissions.commissionable_premium AS commissions.written_premium COMMENT = 'Premium the carrier paid commission on',
  premium.written_premium_amount AS premium.written_premium COMMENT = 'Signed written premium'
)
DIMENSIONS(
  commissions.statement_month AS commissions.statement_period
    WITH SYNONYMS = ('commission month', 'statement period') COMMENT = 'Month the carrier statement covers',
  commissions.commission_type AS commissions.commission_type_code
    WITH SYNONYMS = ('commission type') COMMENT = 'NB = new business, RN = renewal, ENDT = endorsement, CANC = cancellation chargeback',
  commissions.match_status AS commissions.match_status COMMENT = 'Whether the statement line matched an AMS policy',
  premium.premium_month AS premium.transaction_month
    WITH SYNONYMS = ('written month', 'production month') COMMENT = 'Accounting month of the premium transaction',
  premium.business_type AS premium.business_type COMMENT = 'NB = new business, RN = renewal',
  agencies.agency_name AS agencies.agency_name WITH SYNONYMS = ('agency', 'office') COMMENT = 'Agency name',
  agencies.agency_region AS agencies.hq_region WITH SYNONYMS = ('region') COMMENT = 'Agency headquarters region',
  carriers.carrier_name AS carriers.carrier_name WITH SYNONYMS = ('carrier', 'insurer', 'company') COMMENT = 'Carrier name',
  carriers.carrier_tier AS carriers.tier_name COMMENT = 'Carrier tier (Platinum, Gold, Silver, Bronze)',
  producers.producer_name AS producers.producer_name WITH SYNONYMS = ('producer', 'agent') COMMENT = 'Producer name',
  producers.producer_type AS producers.producer_type COMMENT = 'Principal, Branch Manager, Producer or Account Manager',
  lines.line_of_business AS lines.lob_name WITH SYNONYMS = ('line', 'LOB', 'product line') COMMENT = 'Line of business',
  lines.lob_category AS lines.lob_category COMMENT = 'Personal, Commercial or Life'
)
METRICS(
  commissions.total_commission AS SUM(commissions.commission_amount)
    WITH SYNONYMS = ('commission revenue', 'commissions earned') COMMENT = 'Total commission revenue',
  commissions.commissionable_premium_total AS SUM(commissions.written_premium) COMMENT = 'Premium commission was paid on',
  commissions.statement_line_count AS COUNT(commissions.statement_line_id) COMMENT = 'Number of statement lines',
  premium.total_written_premium AS SUM(premium.written_premium)
    WITH SYNONYMS = ('written premium', 'premium', 'production') COMMENT = 'Total written premium',
  premium.policies_written AS SUM(premium.policies_written_count)
    WITH SYNONYMS = ('policies sold', 'new policies') COMMENT = 'Policies written (new business + renewals)',
  effective_commission_rate AS commissions.total_commission / NULLIF(commissions.commissionable_premium_total, 0)
    COMMENT = 'Commission as a share of commissionable premium'
)
COMMENT = 'Agency network commissions and written premium'
AI_SQL_GENERATION 'Amounts are in USD. "Last month" means the most recent complete calendar month. Commission months come from statement_month; premium months from premium_month.'
AI_VERIFIED_QUERIES (
  commission_by_carrier AS (
    QUESTION 'What was total commission revenue by carrier last year?'
    ONBOARDING_QUESTION TRUE
    SQL 'SELECT carriers.carrier_name, SUM(commissions.commission_amount) AS total_commission FROM commissions JOIN carriers ON commissions.carrier_id = carriers.carrier_id WHERE YEAR(commissions.statement_period) = YEAR(CURRENT_DATE()) - 1 GROUP BY 1 ORDER BY 2 DESC'
  ),
  premium_by_agency AS (
    QUESTION 'Which 10 agencies wrote the most premium in the last 12 months?'
    ONBOARDING_QUESTION TRUE
    SQL 'SELECT agencies.agency_name, SUM(premium.written_premium) AS written_premium FROM premium JOIN agencies ON premium.agency_id = agencies.agency_id WHERE premium.transaction_month >= DATEADD(month, -12, DATE_TRUNC(''month'', CURRENT_DATE())) GROUP BY 1 ORDER BY 2 DESC LIMIT 10'
  )
)
