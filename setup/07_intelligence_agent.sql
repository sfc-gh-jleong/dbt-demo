-- =============================================================================
-- 07 · Snowflake Intelligence agent over the dbt semantic view   (optional topic "Semantic views")
-- =============================================================================
-- Run after the first production build (it needs DBT_DEMO.REPORTING.SEM_AGENCY_COMMISSIONS):
--   snow sql -f setup/07_intelligence_agent.sql -D warehouse=COMPUTE_WH
--
-- Governance carries through to AI: Cortex Analyst checks SELECT on the semantic view *and* on
-- the marts underneath it, so only roles that can read FINANCE + CORE get answers (try the agent
-- as DBT_DEMO_FINANCE_ANALYST, then as DBT_DEMO_SALES_ANALYST).
-- =============================================================================

USE ROLE DBT_DEMO_ADMIN;

CREATE OR REPLACE AGENT DBT_DEMO.AGENTS.AGENCY_COMMISSIONS_ANALYST
  COMMENT = 'dbt demo: commission + premium questions over the dbt-built semantic view'
  PROFILE = '{"display_name": "Agency Commissions Analyst", "color": "blue"}'
  FROM SPECIFICATION
  $$
  models:
    orchestration: auto

  instructions:
    response: >
      You help agency finance teams. Be concise. Show money in USD with thousands separators,
      and say which months or years a number covers.
    orchestration: >
      Use the commissions tool for any question about commission revenue, written premium,
      effective commission rates, carriers, agencies, producers or lines of business.
    sample_questions:
      - question: "What was total commission revenue by carrier last year?"
      - question: "Which 10 agencies wrote the most premium in the last 12 months?"
      - question: "How has our effective commission rate trended by month this year?"

  tools:
    - tool_spec:
        type: "cortex_analyst_text_to_sql"
        name: "commissions"
        description: "Commission revenue and written premium by month, agency, carrier, producer and line of business."
    - tool_spec:
        type: "data_to_chart"
        name: "data_to_chart"
        description: "Charts query results."

  tool_resources:
    commissions:
      semantic_view: "DBT_DEMO.REPORTING.SEM_AGENCY_COMMISSIONS"
      execution_environment:
        type: warehouse
        warehouse: "<% warehouse %>"
  $$;

GRANT USAGE ON AGENT DBT_DEMO.AGENTS.AGENCY_COMMISSIONS_ANALYST TO ROLE DBT_DEMO_FINANCE_ANALYST;
GRANT USAGE ON AGENT DBT_DEMO.AGENTS.AGENCY_COMMISSIONS_ANALYST TO ROLE DBT_DEMO_SALES_ANALYST;

-- Optional: list the agent in Snowflake Intelligence / CoWork for your users. There is one such
-- object per account, so check with its owner before changing it:
--   SHOW SNOWFLAKE INTELLIGENCES;
--   ALTER SNOWFLAKE INTELLIGENCE <name> ADD AGENT DBT_DEMO.AGENTS.AGENCY_COMMISSIONS_ANALYST;

-- Smoke test from SQL
SELECT TRY_PARSE_JSON(
  SNOWFLAKE.CORTEX.DATA_AGENT_RUN(
    'DBT_DEMO.AGENTS.AGENCY_COMMISSIONS_ANALYST',
    $${"messages": [{"role": "user", "content": [{"type": "text", "text": "What was total commission revenue by carrier tier last year?"}]}]}$$
  )
):content AS answer;
