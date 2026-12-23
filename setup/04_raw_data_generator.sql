-- =============================================================================
-- 04 · Synthetic insurance-agency source data                (Workshop Module 2)
-- =============================================================================
--   snow sql -f setup/04_raw_data_generator.sql -D warehouse=COMPUTE_WH
--
-- Builds 35 raw tables across 7 simulated source systems for a network of independent
-- insurance agencies: agencies -> branches -> producers -> clients -> policies, with the
-- carriers' commission statements that the agencies reconcile every month.
--
-- Planted data-quality issues (so tests and reconciliation models have something to find):
--   * ~1.5% duplicate clients re-keyed by a legacy AMS migration (email upper-cased)
--   * ~3% commission statement lines paid at the wrong rate (vs. the carrier schedule)
--   * ~1% statement lines with messy policy numbers (case/whitespace), ~0.3% unmatched
--   * lower-case currency codes on a few statement lines
--   * ~2% late-arriving policy transactions (_loaded_at weeks after the transaction)
--   * a handful of active producers whose home-state license has expired, plus a few
--     producer/state and producer/carrier pairs with business but no license / appointment
--   * ~0.4% of older transactions left off carrier statements ("Missing from statement")
-- Every table has _loaded_at (ingestion timestamp) used for source freshness + incrementals.
-- Re-running this script rebuilds all raw data from scratch.
-- =============================================================================

USE ROLE DBT_DEMO_ADMIN;
USE WAREHOUSE <% warehouse %>;
USE DATABASE DBT_DEMO;

-- -----------------------------------------------------------------------------
-- RAW_REF: reference data
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE RAW_REF.LINES_OF_BUSINESS AS
SELECT column1::varchar AS lob_code, column2::varchar AS lob_name, column3::varchar AS lob_category,
       column4::number(6,4) AS nb_base_commission_rate, column5::number(6,4) AS rn_base_commission_rate,
       column6::number(12,2) AS avg_annual_premium, TRUE AS is_active, CURRENT_TIMESTAMP() AS _loaded_at
FROM VALUES
  ('PAUTO', 'Personal Auto',           'Personal',   0.12, 0.10,  1800),
  ('HOME',  'Homeowners',              'Personal',   0.15, 0.12,  2200),
  ('UMB',   'Personal Umbrella',       'Personal',   0.15, 0.15,   450),
  ('FLOOD', 'Flood',                   'Personal',   0.15, 0.15,   900),
  ('LIFE',  'Term Life',               'Life',       0.60, 0.03,  1200),
  ('BOP',   'Business Owners Policy',  'Commercial', 0.15, 0.12,  4500),
  ('GL',    'General Liability',       'Commercial', 0.14, 0.12,  6000),
  ('WC',    'Workers Compensation',    'Commercial', 0.10, 0.08, 15000),
  ('CPROP', 'Commercial Property',     'Commercial', 0.15, 0.12, 12000),
  ('CAUTO', 'Commercial Auto',         'Commercial', 0.12, 0.10,  9000),
  ('PROF',  'Professional Liability',  'Commercial', 0.15, 0.13,  7000),
  ('CYBER', 'Cyber Liability',         'Commercial', 0.17, 0.15,  5000);

CREATE OR REPLACE TABLE RAW_REF.STATES AS
SELECT column1::varchar AS state_code, column2::varchar AS state_name, column3::varchar AS region,
       column4::boolean AS is_cat_exposed, CURRENT_TIMESTAMP() AS _loaded_at
FROM VALUES
  ('CA','California','West',TRUE), ('WA','Washington','West',FALSE), ('OR','Oregon','West',FALSE),
  ('AZ','Arizona','West',FALSE), ('CO','Colorado','West',TRUE), ('TX','Texas','South',TRUE),
  ('FL','Florida','South',TRUE), ('GA','Georgia','South',FALSE), ('NC','North Carolina','South',TRUE),
  ('TN','Tennessee','South',FALSE), ('IL','Illinois','Midwest',FALSE), ('OH','Ohio','Midwest',FALSE),
  ('MI','Michigan','Midwest',FALSE), ('MN','Minnesota','Midwest',FALSE), ('WI','Wisconsin','Midwest',FALSE),
  ('NY','New York','Northeast',TRUE), ('NJ','New Jersey','Northeast',TRUE), ('PA','Pennsylvania','Northeast',FALSE),
  ('MA','Massachusetts','Northeast',FALSE), ('CT','Connecticut','Northeast',FALSE);

CREATE OR REPLACE TABLE RAW_REF.COMMISSION_TYPES AS
SELECT column1::varchar AS commission_type_code, column2::varchar AS commission_type_name,
       column3::boolean AS is_override, column4::boolean AS is_chargeback, CURRENT_TIMESTAMP() AS _loaded_at
FROM VALUES
  ('NB',   'New business',         FALSE, FALSE),
  ('RN',   'Renewal',              FALSE, FALSE),
  ('ENDT', 'Endorsement',          FALSE, FALSE),
  ('CANC', 'Cancellation chargeback', FALSE, TRUE),
  ('OVR',  'Manager override',     TRUE,  FALSE);

CREATE OR REPLACE TABLE RAW_REF.CARRIER_TIERS AS
SELECT column1::varchar AS tier_code, column2::varchar AS tier_name,
       column3::number(14,2) AS min_annual_written_premium, column4::number(6,4) AS contingent_bonus_rate,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM VALUES
  ('PLAT', 'Platinum', 25000000, 0.0300),
  ('GOLD', 'Gold',     10000000, 0.0200),
  ('SILV', 'Silver',    5000000, 0.0100),
  ('BRNZ', 'Bronze',          0, 0.0000);

-- -----------------------------------------------------------------------------
-- RAW_CARRIER: carriers, products, commission schedules
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE RAW_CARRIER.CARRIERS AS
SELECT ROW_NUMBER() OVER (ORDER BY column1) AS carrier_id, column1::varchar AS carrier_name,
       column2::varchar AS am_best_rating, column3::varchar AS tier_code, column4::varchar AS hq_state,
       column5::varchar AS naic_code, TRUE AS is_active, CURRENT_TIMESTAMP() AS _loaded_at
FROM VALUES
  ('Acadia Mutual', 'A+', 'PLAT', 'MA', '10001'), ('Bayshore Casualty', 'A', 'GOLD', 'FL', '10002'),
  ('Cascade Indemnity', 'A', 'GOLD', 'WA', '10003'), ('Delta Specialty', 'A-', 'SILV', 'TX', '10004'),
  ('Evergreen Fire & Marine', 'A+', 'PLAT', 'OR', '10005'), ('Frontier National', 'A', 'GOLD', 'CO', '10006'),
  ('Granite State Insurance', 'A-', 'SILV', 'NY', '10007'), ('Harborview Assurance', 'A', 'GOLD', 'CA', '10008'),
  ('Ironwood Casualty', 'B++', 'BRNZ', 'OH', '10009'), ('Juniper Mutual', 'A', 'GOLD', 'MN', '10010'),
  ('Keystone General', 'A+', 'PLAT', 'PA', '10011'), ('Lakeshore Indemnity', 'A-', 'SILV', 'IL', '10012'),
  ('Meridian Underwriters', 'A', 'GOLD', 'GA', '10013'), ('Northstar Property', 'A-', 'SILV', 'MI', '10014'),
  ('Oakridge Specialty', 'B++', 'BRNZ', 'TN', '10015'), ('Pinnacle Commercial', 'A+', 'PLAT', 'NJ', '10016'),
  ('Quarry Hill Insurance', 'A-', 'SILV', 'CT', '10017'), ('Redwood Casualty', 'A', 'GOLD', 'CA', '10018'),
  ('Summit Life & Casualty', 'A+', 'PLAT', 'AZ', '10019'), ('Tidewater Mutual', 'A-', 'SILV', 'NC', '10020'),
  ('Union Shield', 'A', 'GOLD', 'WI', '10021'), ('Vanguard Surety', 'B++', 'BRNZ', 'TX', '10022'),
  ('Westbrook Assurance', 'A-', 'SILV', 'OR', '10023'), ('Yellowstone Indemnity', 'B++', 'BRNZ', 'CO', '10024'),
  ('Zenith Cyber Re', 'A', 'GOLD', 'NY', '10025');

-- Each carrier writes roughly half of the lines of business (deterministic by hash).
CREATE OR REPLACE TABLE RAW_CARRIER.PRODUCTS AS
SELECT ROW_NUMBER() OVER (ORDER BY c.carrier_id, l.lob_code) AS product_id,
       c.carrier_id, l.lob_code,
       c.carrier_name || ' ' || l.lob_name AS product_name,
       (ABS(HASH(c.carrier_id, l.lob_code, 'admitted')) % 10) < 8 AS is_admitted,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM RAW_CARRIER.CARRIERS c
CROSS JOIN RAW_REF.LINES_OF_BUSINESS l
WHERE (ABS(HASH(c.carrier_id, l.lob_code)) % 100) < 50
   OR c.carrier_id = (ABS(HASH(l.lob_code)) % 25) + 1;   -- guarantee every LOB has a carrier

-- Two rate periods per product x business type; the July 2025 rate change gives the
-- snapshot and the commission-variance models a realistic history to work with.
CREATE OR REPLACE TABLE RAW_CARRIER.COMMISSION_SCHEDULES AS
WITH grid AS (
  SELECT p.carrier_id, p.lob_code, bt.business_type,
         CASE bt.business_type WHEN 'NB' THEN l.nb_base_commission_rate ELSE l.rn_base_commission_rate END
           + ((ABS(HASH(p.carrier_id, p.lob_code, bt.business_type)) % 5) - 2) * 0.0050 AS base_rate
  FROM RAW_CARRIER.PRODUCTS p
  JOIN RAW_REF.LINES_OF_BUSINESS l ON l.lob_code = p.lob_code
  CROSS JOIN (SELECT column1 AS business_type FROM VALUES ('NB'), ('RN')) bt
)
SELECT ROW_NUMBER() OVER (ORDER BY carrier_id, lob_code, business_type, effective_from) AS schedule_id, *
FROM (
  SELECT carrier_id, lob_code, NULL::varchar AS state_code, business_type,
         ROUND(base_rate, 4)::number(6,4) AS commission_rate,
         '2019-01-01'::date AS effective_from, '2025-06-30'::date AS effective_to,
         '2019-01-01 00:00:00'::timestamp_ntz AS _updated_at
  FROM grid
  UNION ALL
  SELECT carrier_id, lob_code, NULL, business_type,
         ROUND(base_rate + ((ABS(HASH(carrier_id, lob_code, business_type, 'chg')) % 3) - 1) * 0.0050, 4)::number(6,4),
         '2025-07-01'::date, NULL::date, '2025-06-15 00:00:00'::timestamp_ntz
  FROM grid
)
;
ALTER TABLE RAW_CARRIER.COMMISSION_SCHEDULES ADD COLUMN _loaded_at TIMESTAMP_LTZ;
UPDATE RAW_CARRIER.COMMISSION_SCHEDULES SET _loaded_at = CURRENT_TIMESTAMP();

-- -----------------------------------------------------------------------------
-- RAW_AMS: agencies, branches, producers
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TEMPORARY TABLE _state_list AS
SELECT state_code, ROW_NUMBER() OVER (ORDER BY state_code) - 1 AS idx FROM RAW_REF.STATES;

CREATE OR REPLACE TABLE RAW_AMS.AGENCIES AS
WITH g AS (SELECT SEQ4() AS i FROM TABLE(GENERATOR(ROWCOUNT => 50)))
SELECT i + 1 AS agency_id,
       'AG' || LPAD(i + 1, 4, '0') AS agency_code,
       GET(ARRAY_CONSTRUCT('Summit','Harbor','Keystone','Liberty','Pioneer','Cornerstone','Beacon','Heritage',
                           'Lighthouse','Northbridge','Silverline','Prairie','Granite','Riverbend','Oakmont',
                           'Bluewater','Ironclad','Crescent','Meadowbrook','Sterling','Trailhead','Anchor',
                           'Clearview','Foxhollow','Ridgeway'), i % 25)::varchar
         || ' ' ||
       GET(ARRAY_CONSTRUCT('Insurance Group','Risk Partners'), FLOOR(i / 25))::varchar AS agency_name,
       CASE WHEN i % 7 = 0 THEN 'Cluster' ELSE 'Independent' END AS agency_type,
       s.state_code AS hq_state,
       DATEADD(year, -(5 + (i * 7) % 60), '2024-01-01'::date) AS founded_date,
       'Active'::varchar AS agency_status,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM g JOIN _state_list s ON s.idx = (g.i * 7) % 20;

CREATE OR REPLACE TABLE RAW_AMS.BRANCHES AS
WITH g AS (SELECT SEQ4() AS i FROM TABLE(GENERATOR(ROWCOUNT => 150)))
SELECT i + 1 AS branch_id,
       (i % 50) + 1 AS agency_id,
       CASE WHEN i < 50 THEN a.hq_state ELSE s.state_code END AS state_code,
       GET(ARRAY_CONSTRUCT('Springfield','Riverside','Franklin','Greenville','Bristol','Clinton','Fairview',
                           'Salem','Madison','Georgetown','Arlington','Ashland','Dover','Oxford','Jackson',
                           'Burlington','Manchester','Milton','Newport','Auburn'), (i * 3) % 20)::varchar AS city,
       NULL AS branch_name_placeholder,
       DATEADD(month, -((i * 13) % 180), '2025-01-01'::date) AS opened_date,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM g
JOIN RAW_AMS.AGENCIES a ON a.agency_id = (g.i % 50) + 1
JOIN _state_list s ON s.idx = (g.i * 11) % 20;
ALTER TABLE RAW_AMS.BRANCHES DROP COLUMN branch_name_placeholder;
ALTER TABLE RAW_AMS.BRANCHES ADD COLUMN branch_name VARCHAR;
UPDATE RAW_AMS.BRANCHES b SET branch_name = a.agency_name || ' - ' || b.city
FROM RAW_AMS.AGENCIES a WHERE a.agency_id = b.agency_id;

-- Producers 1-50 are agency principals, 51-150 branch managers, 151-1000 producers / account managers.
CREATE OR REPLACE TEMPORARY TABLE _names AS
SELECT ARRAY_CONSTRUCT('James','Mary','Robert','Patricia','John','Jennifer','Michael','Linda','David','Elizabeth',
                       'William','Barbara','Richard','Susan','Joseph','Jessica','Thomas','Sarah','Charles','Karen',
                       'Christopher','Lisa','Daniel','Nancy','Matthew','Betty','Anthony','Sandra','Mark','Margaret',
                       'Donald','Ashley','Steven','Kimberly','Andrew','Emily','Paul','Donna','Joshua','Michelle',
                       'Kenneth','Carol','Kevin','Amanda','Brian','Melissa','George','Deborah') AS first_names,
       ARRAY_CONSTRUCT('Smith','Johnson','Williams','Brown','Jones','Garcia','Miller','Davis','Rodriguez','Martinez',
                       'Hernandez','Lopez','Gonzalez','Wilson','Anderson','Thomas','Taylor','Moore','Jackson','Martin',
                       'Lee','Perez','Thompson','White','Harris','Sanchez','Clark','Ramirez','Lewis','Robinson',
                       'Walker','Young','Allen','King','Wright','Scott','Torres','Nguyen','Hill','Flores',
                       'Green','Adams','Nelson','Baker','Hall','Rivera','Campbell','Mitchell') AS last_names;

CREATE OR REPLACE TABLE RAW_AMS.PRODUCERS AS
WITH g AS (SELECT SEQ4() AS i FROM TABLE(GENERATOR(ROWCOUNT => 1000)))
SELECT i + 1 AS producer_id,
       i + 1 AS employee_id,
       (i % 150) + 1 AS branch_id,
       'PR' || LPAD(i + 1, 5, '0') AS producer_code,
       GET(n.first_names, ABS(HASH(i, 'pf')) % 48)::varchar AS first_name,
       GET(n.last_names, ABS(HASH(i, 'pl')) % 48)::varchar AS last_name,
       CASE WHEN i < 50 THEN 'Principal'
            WHEN i < 150 THEN 'Branch Manager'
            WHEN ABS(HASH(i, 'type')) % 10 < 7 THEN 'Producer'
            ELSE 'Account Manager' END AS producer_type,
       CASE WHEN i < 50 THEN 0.6000
            WHEN i < 150 THEN 0.5000
            WHEN ABS(HASH(i, 'type')) % 10 < 7 THEN 0.4000 + (ABS(HASH(i, 'split')) % 4) * 0.0500
            ELSE 0.1500 END::number(6,4) AS commission_split_pct,
       DATEADD(day, -(365 + ABS(HASH(i, 'hire')) % 6500), CURRENT_DATE()) AS hire_date,
       CASE WHEN i >= 150 AND ABS(HASH(i, 'term')) % 100 < 4
            THEN DATEADD(day, -(ABS(HASH(i, 'termd')) % 300), CURRENT_DATE()) END AS termination_date,
       CASE WHEN i >= 150 AND ABS(HASH(i, 'term')) % 100 < 4 THEN 'Terminated' ELSE 'Active' END AS producer_status,
       DATEADD(day, -400, CURRENT_TIMESTAMP())::timestamp_ntz AS _updated_at,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM g CROSS JOIN _names n;

-- -----------------------------------------------------------------------------
-- RAW_HR: employees, producer hierarchy, licenses
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE RAW_HR.PRODUCER_HIERARCHY AS
SELECT p.producer_id,
       CASE WHEN p.producer_id <= 50 THEN NULL
            WHEN p.producer_id <= 150 THEN b.agency_id          -- branch manager -> agency principal
            ELSE p.branch_id END AS manager_producer_id,        -- producer -> branch lead
       CASE WHEN p.producer_id <= 50 THEN NULL
            WHEN p.producer_id <= 150 OR p.branch_id <= 50 THEN 0.0200
            ELSE 0.0500 END::number(6,4) AS override_rate,
       p.hire_date AS effective_from,
       NULL::date AS effective_to,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM RAW_AMS.PRODUCERS p
JOIN RAW_AMS.BRANCHES b ON b.branch_id = p.branch_id
WHERE p.producer_id > 50;

CREATE OR REPLACE TABLE RAW_HR.EMPLOYEES AS
SELECT p.employee_id, p.first_name, p.last_name,
       LOWER(p.first_name || '.' || p.last_name || p.employee_id || '@agencynetwork.example') AS work_email,
       p.hire_date, p.termination_date,
       CASE p.producer_type WHEN 'Principal' THEN 'Agency Principal' WHEN 'Branch Manager' THEN 'Branch Manager'
            WHEN 'Producer' THEN 'Insurance Producer' ELSE 'Account Manager' END AS job_title,
       'Sales' AS department,
       h.manager_producer_id AS manager_employee_id,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM RAW_AMS.PRODUCERS p
LEFT JOIN RAW_HR.PRODUCER_HIERARCHY h ON h.producer_id = p.producer_id
UNION ALL
SELECT 1000 + SEQ4() + 1, GET(n.first_names, ABS(HASH(SEQ4(), 'ef')) % 48)::varchar,
       GET(n.last_names, ABS(HASH(SEQ4(), 'el')) % 48)::varchar,
       NULL, DATEADD(day, -(200 + ABS(HASH(SEQ4(), 'eh')) % 5000), CURRENT_DATE()), NULL,
       GET(ARRAY_CONSTRUCT('Customer Service Rep','Accounting Specialist','Commission Analyst','Operations Manager'), SEQ4() % 4)::varchar,
       GET(ARRAY_CONSTRUCT('Service','Finance','Finance','Operations'), SEQ4() % 4)::varchar,
       NULL, CURRENT_TIMESTAMP()
FROM TABLE(GENERATOR(ROWCOUNT => 200)) CROSS JOIN _names n;
UPDATE RAW_HR.EMPLOYEES SET work_email = LOWER(first_name || '.' || last_name || employee_id || '@agencynetwork.example')
WHERE work_email IS NULL;

-- Home-state license for every producer + 0-2 non-resident licenses.
CREATE OR REPLACE TABLE RAW_HR.PRODUCER_LICENSES AS
WITH home AS (
  SELECT p.producer_id, b.state_code, 'Resident' AS license_type, p.hire_date, p.producer_status, 0 AS k
  FROM RAW_AMS.PRODUCERS p JOIN RAW_AMS.BRANCHES b ON b.branch_id = p.branch_id
),
nonres AS (
  SELECT p.producer_id, s.state_code, 'Non-Resident', p.hire_date, p.producer_status, k.k
  FROM RAW_AMS.PRODUCERS p
  CROSS JOIN (SELECT column1 AS k FROM VALUES (1), (2)) k
  JOIN _state_list s ON s.idx = ABS(HASH(p.producer_id, k.k, 'nr')) % 20
  WHERE ABS(HASH(p.producer_id, k.k, 'has')) % 100 < 45
),
lic AS (SELECT * FROM home UNION ALL SELECT * FROM nonres)
SELECT ROW_NUMBER() OVER (ORDER BY producer_id, k) AS license_id,
       producer_id, state_code,
       state_code || '-' || LPAD(ABS(HASH(producer_id, state_code)) % 10000000, 7, '0') AS license_number,
       license_type,
       'Property & Casualty' AS line_of_authority,
       hire_date AS original_issue_date,
       -- planted: ~3% of active producers let their resident license lapse
       CASE WHEN k = 0 AND producer_status = 'Active' AND ABS(HASH(producer_id, 'lapse')) % 100 < 3
            THEN DATEADD(day, -(10 + ABS(HASH(producer_id, 'ld')) % 120), CURRENT_DATE())
            ELSE DATEADD(day, 30 + ABS(HASH(producer_id, k, 'exp')) % 700, CURRENT_DATE()) END AS expiration_date,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM lic
QUALIFY ROW_NUMBER() OVER (PARTITION BY producer_id, state_code ORDER BY k) = 1;

ALTER TABLE RAW_HR.PRODUCER_LICENSES ADD COLUMN license_status VARCHAR;
UPDATE RAW_HR.PRODUCER_LICENSES
SET license_status = CASE WHEN expiration_date < CURRENT_DATE() THEN 'Expired' ELSE 'Active' END;

-- Appointments: each producer is appointed with 6-10 carriers.
CREATE OR REPLACE TABLE RAW_CARRIER.CARRIER_APPOINTMENTS AS
SELECT ROW_NUMBER() OVER (ORDER BY p.producer_id, c.carrier_id) AS appointment_id,
       c.carrier_id, p.producer_id, b.state_code,
       CASE WHEN p.producer_status = 'Terminated' THEN 'Terminated' ELSE 'Appointed' END AS appointment_status,
       DATEADD(day, 30, p.hire_date) AS appointed_date,
       p.termination_date AS terminated_date,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM RAW_AMS.PRODUCERS p
JOIN RAW_AMS.BRANCHES b ON b.branch_id = p.branch_id
CROSS JOIN RAW_CARRIER.CARRIERS c
WHERE ABS(HASH(p.producer_id, c.carrier_id, 'appt')) % 100 < 32;

-- -----------------------------------------------------------------------------
-- RAW_AMS: clients, contacts, locations
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE RAW_AMS.CLIENTS AS
WITH g AS (SELECT SEQ4() AS i FROM TABLE(GENERATOR(ROWCOUNT => 100000))),
base AS (
  SELECT g.i + 1 AS client_id,
         CASE WHEN ABS(HASH(g.i, 'ct')) % 100 < 72 THEN 'Personal' ELSE 'Commercial' END AS client_type,
         GET(n.first_names, ABS(HASH(g.i, 'cf')) % 48)::varchar AS first_name,
         GET(n.last_names, ABS(HASH(g.i, 'cl')) % 48)::varchar AS last_name,
         151 + ABS(HASH(g.i, 'prod')) % 850 AS primary_producer_id,
         DATEADD(day, -(ABS(HASH(g.i, 'cr')) % 2900), CURRENT_DATE()) AS created_date,
         g.i
  FROM g CROSS JOIN _names n
)
SELECT b.client_id, b.client_type, b.first_name, b.last_name,
       CASE WHEN b.client_type = 'Commercial'
            THEN b.last_name || ' ' || GET(ARRAY_CONSTRUCT('Holdings','Plumbing','Dental Group','Logistics','Construction',
                 'Bakery','Auto Repair','Consulting','Landscaping','Manufacturing','Properties','Restaurant Group'),
                 ABS(HASH(b.i, 'biz')) % 12)::varchar END AS business_name,
       CASE WHEN b.client_type = 'Commercial'
            THEN GET(ARRAY_CONSTRUCT('23','62','48','54','23','31','81','54','56','33','53','72'), ABS(HASH(b.i, 'biz')) % 12)::varchar
       END AS naics_sector,
       CASE WHEN b.client_type = 'Personal'
            THEN DATEADD(day, -(6600 + ABS(HASH(b.i, 'dob')) % 20000), CURRENT_DATE()) END AS date_of_birth,
       LOWER(b.first_name || '.' || b.last_name || b.client_id || '@example.com') AS email,
       '(' || (200 + ABS(HASH(b.i, 'ph1')) % 700) || ') 555-' || LPAD(ABS(HASH(b.i, 'ph2')) % 10000, 4, '0') AS phone,
       b.primary_producer_id,
       br.state_code,
       'AMS360'::varchar AS source_system,
       b.created_date::timestamp_ntz AS created_at,
       b.created_date::timestamp_ntz AS _updated_at,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM base b
JOIN RAW_AMS.PRODUCERS p ON p.producer_id = b.primary_producer_id
JOIN RAW_AMS.BRANCHES br ON br.branch_id = p.branch_id;

-- planted: legacy-migration duplicates (new key, upper-cased email)
INSERT INTO RAW_AMS.CLIENTS
SELECT 100000 + ROW_NUMBER() OVER (ORDER BY client_id), client_type, first_name, last_name, business_name, naics_sector,
       date_of_birth, UPPER(email), phone, primary_producer_id, state_code, 'LEGACY_AMS',
       DATEADD(day, 3, created_at), DATEADD(day, 3, created_at), CURRENT_TIMESTAMP()
FROM RAW_AMS.CLIENTS
WHERE ABS(HASH(client_id, 'dupe')) % 1000 < 15;

CREATE OR REPLACE TABLE RAW_AMS.CLIENT_CONTACTS AS
SELECT ROW_NUMBER() OVER (ORDER BY client_id, contact_type) AS contact_id, *
FROM (
  SELECT client_id, 'Email' AS contact_type, email AS contact_value, TRUE AS is_primary, CURRENT_TIMESTAMP() AS _loaded_at
  FROM RAW_AMS.CLIENTS
  UNION ALL
  SELECT client_id, 'Phone', phone, FALSE, CURRENT_TIMESTAMP() FROM RAW_AMS.CLIENTS
  UNION ALL
  SELECT client_id, 'Mobile', '(' || (200 + ABS(HASH(client_id, 'm1')) % 700) || ') 555-' || LPAD(ABS(HASH(client_id, 'm2')) % 10000, 4, '0'),
         FALSE, CURRENT_TIMESTAMP()
  FROM RAW_AMS.CLIENTS WHERE ABS(HASH(client_id, 'mob')) % 100 < 40
);

CREATE OR REPLACE TABLE RAW_AMS.LOCATIONS AS
SELECT ROW_NUMBER() OVER (ORDER BY client_id, location_type) AS location_id, *
FROM (
  SELECT c.client_id,
         CASE WHEN c.client_type = 'Commercial' THEN 'Business Premises' ELSE 'Primary Residence' END AS location_type,
         (100 + ABS(HASH(c.client_id, 'addr')) % 9800) || ' ' ||
           GET(ARRAY_CONSTRUCT('Main St','Oak Ave','Maple Dr','Cedar Ln','Elm St','Pine Rd','Lake Blvd','Hill St',
                               'Park Ave','River Rd'), ABS(HASH(c.client_id, 'st')) % 10)::varchar AS address_line_1,
         b.city, c.state_code,
         LPAD(10000 + ABS(HASH(c.client_id, 'zip')) % 89999, 5, '0') AS postal_code,
         CURRENT_TIMESTAMP() AS _loaded_at
  FROM RAW_AMS.CLIENTS c
  JOIN RAW_AMS.PRODUCERS p ON p.producer_id = c.primary_producer_id
  JOIN RAW_AMS.BRANCHES b ON b.branch_id = p.branch_id
  UNION ALL
  SELECT c.client_id, 'Additional Premises',
         (100 + ABS(HASH(c.client_id, 'addr2')) % 9800) || ' Commerce Way', 'Riverside', c.state_code,
         LPAD(10000 + ABS(HASH(c.client_id, 'zip2')) % 89999, 5, '0'), CURRENT_TIMESTAMP()
  FROM RAW_AMS.CLIENTS c
  WHERE c.client_type = 'Commercial' AND ABS(HASH(c.client_id, 'loc2')) % 100 < 30
);

-- -----------------------------------------------------------------------------
-- RAW_AMS: policies (original terms + renewal chains), transactions, coverages, quotes
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TEMPORARY TABLE _lob_products AS
SELECT p.lob_code, p.product_id, p.carrier_id,
       ROW_NUMBER() OVER (PARTITION BY p.lob_code ORDER BY p.product_id) AS rn,
       COUNT(*) OVER (PARTITION BY p.lob_code) AS cnt
FROM RAW_CARRIER.PRODUCTS p;

CREATE OR REPLACE TEMPORARY TABLE _orig AS
WITH g AS (
  SELECT SEQ4() + 1 AS orig_id,
         UNIFORM(1, 101500, RANDOM()) AS client_pick,
         UNIFORM(0::float, 1::float, RANDOM()) AS r_lob,
         UNIFORM(0::float, 1::float, RANDOM()) AS r_prod,
         UNIFORM(0::float, 1::float, RANDOM()) AS r_producer,
         UNIFORM(0::float, 1::float, RANDOM()) AS r_prem,
         UNIFORM(1, 1460, RANDOM()) AS days_back
  FROM TABLE(GENERATOR(ROWCOUNT => 80000))
),
c AS (
  SELECT g.*, cl.client_id, cl.client_type, cl.state_code, cl.primary_producer_id,
         CASE WHEN cl.client_type = 'Personal' THEN
                CASE WHEN r_lob < 0.45 THEN 'PAUTO' WHEN r_lob < 0.75 THEN 'HOME' WHEN r_lob < 0.85 THEN 'UMB'
                     WHEN r_lob < 0.90 THEN 'FLOOD' ELSE 'LIFE' END
              ELSE
                CASE WHEN r_lob < 0.25 THEN 'BOP' WHEN r_lob < 0.45 THEN 'GL' WHEN r_lob < 0.60 THEN 'WC'
                     WHEN r_lob < 0.72 THEN 'CPROP' WHEN r_lob < 0.85 THEN 'CAUTO' WHEN r_lob < 0.93 THEN 'PROF'
                     ELSE 'CYBER' END
         END AS lob_code
  FROM g JOIN RAW_AMS.CLIENTS cl ON cl.client_id = g.client_pick
)
SELECT c.orig_id, c.client_id, c.state_code,
       CASE WHEN c.r_producer < 0.9 THEN c.primary_producer_id ELSE 151 + ABS(HASH(c.orig_id, 'rp')) % 850 END AS producer_id,
       lp.carrier_id, lp.product_id, c.lob_code,
       IFF(c.lob_code = 'PAUTO', 6, 12) AS term_months,
       DATEADD(day, -c.days_back, CURRENT_DATE()) AS effective_date,
       ROUND(l.avg_annual_premium * (0.4 + 1.8 * c.r_prem) * IFF(c.lob_code = 'PAUTO', 0.5, 1), 2)::number(14,2) AS term_premium
FROM c
JOIN _lob_products lp ON lp.lob_code = c.lob_code AND lp.rn = 1 + FLOOR(c.r_prod * lp.cnt)
JOIN RAW_REF.LINES_OF_BUSINESS l ON l.lob_code = c.lob_code;

CREATE OR REPLACE TEMPORARY TABLE _terms AS
WITH RECURSIVE t (orig_id, term_seq, client_id, state_code, producer_id, carrier_id, product_id, lob_code,
                  term_months, effective_date, expiration_date, term_premium, will_cancel) AS (
  SELECT orig_id, 1, client_id, state_code, producer_id, carrier_id, product_id, lob_code, term_months,
         effective_date, DATEADD(month, term_months, effective_date), term_premium,
         UNIFORM(0::float, 1::float, RANDOM()) < 0.05
  FROM _orig
  UNION ALL
  SELECT orig_id, term_seq + 1, client_id, state_code, producer_id, carrier_id, product_id, lob_code, term_months,
         expiration_date, DATEADD(month, term_months, expiration_date),
         ROUND(term_premium * UNIFORM(0.97::float, 1.12::float, RANDOM()), 2)::number(14,2),
         UNIFORM(0::float, 1::float, RANDOM()) < 0.05
  FROM t
  WHERE expiration_date <= CURRENT_DATE()
    AND NOT will_cancel
    AND term_seq < 12
    AND UNIFORM(0::float, 1::float, RANDOM()) < 0.84
)
SELECT t.*,
       IFF(will_cancel,
           DATEADD(day, 15 + ABS(HASH(orig_id, term_seq, 'cx')) % GREATEST(DATEDIFF(day, effective_date, expiration_date) - 20, 1), effective_date),
           NULL) AS raw_cancel_date
FROM t;

CREATE OR REPLACE TABLE RAW_AMS.POLICIES AS
WITH t AS (
  SELECT ROW_NUMBER() OVER (ORDER BY orig_id, term_seq) AS policy_id, *,
         IFF(raw_cancel_date <= CURRENT_DATE(), raw_cancel_date, NULL) AS cancel_date
  FROM _terms
)
SELECT t.policy_id,
       'P' || LPAD(t.orig_id, 8, '0') || '-' || LPAD(t.term_seq, 2, '0') AS policy_number,
       t.client_id, t.producer_id, t.carrier_id, t.product_id, t.lob_code, t.state_code,
       t.term_seq AS term_number,
       LAG(t.policy_id) OVER (PARTITION BY t.orig_id ORDER BY t.term_seq) AS prior_policy_id,
       t.effective_date, t.expiration_date, t.term_months,
       t.term_premium AS written_premium,
       CASE WHEN t.cancel_date IS NOT NULL THEN 'Cancelled'
            WHEN t.expiration_date <= CURRENT_DATE() THEN 'Expired'
            ELSE 'Active' END AS policy_status,
       t.cancel_date,
       GET(ARRAY_CONSTRUCT('ANNUAL','ANNUAL','ANNUAL','ANNUAL','ANNUAL','ANNUAL','ANNUAL','ANNUAL','ANNUAL',
                           'SEMI','SEMI','SEMI','SEMI','SEMI','SEMI','QTR','QTR','QTR','MONTHLY','MONTHLY'),
           ABS(HASH(t.orig_id, t.term_seq, 'plan')) % 20)::varchar AS payment_plan_code,
       DATEADD(day, -IFF(t.term_seq = 1, 10, 30), t.effective_date)::timestamp_ntz AS created_at,
       COALESCE(t.cancel_date, IFF(t.expiration_date <= CURRENT_DATE(), t.expiration_date, t.effective_date))::timestamp_ntz AS _updated_at,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM t;

-- Producers are licensed and appointed where they actually write business. A handful of
-- producer/state and producer/carrier pairs are deliberately left out (compliance exceptions).
INSERT INTO RAW_HR.PRODUCER_LICENSES
  (license_id, producer_id, state_code, license_number, license_type, line_of_authority,
   original_issue_date, expiration_date, _loaded_at, license_status)
WITH needed AS (
  SELECT DISTINCT p.producer_id, p.state_code
  FROM RAW_AMS.POLICIES p
  LEFT JOIN RAW_HR.PRODUCER_LICENSES l ON l.producer_id = p.producer_id AND l.state_code = p.state_code
  WHERE l.license_id IS NULL
    AND ABS(HASH(p.producer_id, p.state_code, 'nolic')) % 1000 >= 5
)
SELECT (SELECT MAX(license_id) FROM RAW_HR.PRODUCER_LICENSES) + ROW_NUMBER() OVER (ORDER BY n.producer_id, n.state_code),
       n.producer_id, n.state_code,
       n.state_code || '-' || LPAD(ABS(HASH(n.producer_id, n.state_code)) % 10000000, 7, '0'),
       'Non-Resident', 'Property & Casualty', pr.hire_date,
       DATEADD(day, 30 + ABS(HASH(n.producer_id, n.state_code, 'exp')) % 700, CURRENT_DATE()),
       CURRENT_TIMESTAMP(), 'Active'
FROM needed n JOIN RAW_AMS.PRODUCERS pr ON pr.producer_id = n.producer_id;

INSERT INTO RAW_CARRIER.CARRIER_APPOINTMENTS
  (appointment_id, carrier_id, producer_id, state_code, appointment_status, appointed_date, terminated_date, _loaded_at)
WITH needed AS (
  SELECT DISTINCT p.producer_id, p.carrier_id
  FROM RAW_AMS.POLICIES p
  LEFT JOIN RAW_CARRIER.CARRIER_APPOINTMENTS a ON a.producer_id = p.producer_id AND a.carrier_id = p.carrier_id
  WHERE a.appointment_id IS NULL
    AND ABS(HASH(p.producer_id, p.carrier_id, 'noappt')) % 1000 >= 5
)
SELECT (SELECT MAX(appointment_id) FROM RAW_CARRIER.CARRIER_APPOINTMENTS) + ROW_NUMBER() OVER (ORDER BY n.producer_id, n.carrier_id),
       n.carrier_id, n.producer_id, b.state_code,
       IFF(pr.producer_status = 'Terminated', 'Terminated', 'Appointed'),
       DATEADD(day, 30, pr.hire_date), pr.termination_date, CURRENT_TIMESTAMP()
FROM needed n
JOIN RAW_AMS.PRODUCERS pr ON pr.producer_id = n.producer_id
JOIN RAW_AMS.BRANCHES b ON b.branch_id = pr.branch_id;

-- Transactions: NEW/RENEW at inception, ~25% mid-term endorsements, cancellations (pro-rata return).
CREATE OR REPLACE TABLE RAW_AMS.POLICY_TRANSACTIONS AS
WITH tx AS (
  SELECT policy_id, IFF(term_number = 1, 'NEW', 'RENEW') AS transaction_type,
         effective_date AS transaction_date, effective_date AS transaction_effective_date,
         written_premium AS premium_change
  FROM RAW_AMS.POLICIES
  UNION ALL
  SELECT policy_id, 'ENDORSE',
         DATEADD(day, 20 + ABS(HASH(policy_id, 'en')) % GREATEST(DATEDIFF(day, effective_date, expiration_date) - 40, 1), effective_date),
         DATEADD(day, 20 + ABS(HASH(policy_id, 'en')) % GREATEST(DATEDIFF(day, effective_date, expiration_date) - 40, 1), effective_date),
         ROUND(written_premium * ((ABS(HASH(policy_id, 'ea')) % 23) - 8) / 100.0, 2)
  FROM RAW_AMS.POLICIES
  WHERE ABS(HASH(policy_id, 'endorse')) % 100 < 25
  UNION ALL
  SELECT policy_id, 'CANCEL', cancel_date, cancel_date,
         -ROUND(written_premium * DATEDIFF(day, cancel_date, expiration_date) / NULLIF(DATEDIFF(day, effective_date, expiration_date), 0), 2)
  FROM RAW_AMS.POLICIES
  WHERE cancel_date IS NOT NULL
)
SELECT ROW_NUMBER() OVER (ORDER BY transaction_date, policy_id, transaction_type) AS transaction_id,
       policy_id, transaction_type, transaction_date, transaction_effective_date,
       premium_change::number(14,2) AS premium_change,
       transaction_date::timestamp_ntz AS entered_at,
       -- planted: ~2% late-arriving transactions
       LEAST(DATEADD(hour, IFF(ABS(HASH(policy_id, transaction_type, 'late')) % 100 < 2,
                               24 * (20 + ABS(HASH(policy_id, 'ld')) % 25), 2 + ABS(HASH(policy_id, 'lh')) % 40),
                     transaction_date::timestamp_ltz),
             CURRENT_TIMESTAMP()) AS _loaded_at
FROM tx
WHERE transaction_date <= CURRENT_DATE();

CREATE OR REPLACE TEMPORARY TABLE _coverage_catalog AS
SELECT column1::varchar AS lob_code, column2::varchar AS coverage_code, column3::varchar AS coverage_name,
       column4::float AS premium_share, column5::number(14,2) AS base_limit, column6::number(14,2) AS base_deductible
FROM VALUES
  ('PAUTO','BI','Bodily Injury Liability',0.40,250000,0), ('PAUTO','PD','Property Damage Liability',0.20,100000,0),
  ('PAUTO','COLL','Collision',0.25,0,500), ('PAUTO','COMP','Comprehensive',0.15,0,250),
  ('HOME','DWELL','Dwelling',0.60,400000,1000), ('HOME','CONT','Personal Property',0.20,200000,1000),
  ('HOME','LIAB','Personal Liability',0.20,300000,0),
  ('UMB','UMB','Umbrella Liability',1.00,1000000,0), ('FLOOD','FLD','Flood Building',1.00,250000,1250),
  ('LIFE','TERM','Term Life Benefit',1.00,500000,0),
  ('BOP','PROP','Business Property',0.55,500000,1000), ('BOP','LIAB','Business Liability',0.45,1000000,0),
  ('GL','OCC','Each Occurrence',0.70,1000000,0), ('GL','PCO','Products-Completed Operations',0.30,2000000,0),
  ('WC','WC','Workers Compensation',0.85,1000000,0), ('WC','EL','Employers Liability',0.15,500000,0),
  ('CPROP','BLDG','Building',0.65,2000000,5000), ('CPROP','BI','Business Income',0.35,500000,0),
  ('CAUTO','LIAB','Auto Liability',0.65,1000000,0), ('CAUTO','PHYS','Physical Damage',0.35,0,1000),
  ('PROF','EO','Errors & Omissions',1.00,1000000,10000),
  ('CYBER','1ST','First-Party Cyber',0.45,1000000,10000), ('CYBER','3RD','Third-Party Cyber',0.55,1000000,10000);

CREATE OR REPLACE TABLE RAW_AMS.COVERAGES AS
SELECT ROW_NUMBER() OVER (ORDER BY p.policy_id, cc.coverage_code) AS coverage_id,
       p.policy_id, cc.coverage_code, cc.coverage_name,
       (cc.base_limit * (1 + (ABS(HASH(p.policy_id, cc.coverage_code)) % 4) * 0.5))::number(14,2) AS limit_amount,
       cc.base_deductible AS deductible_amount,
       ROUND(p.written_premium * cc.premium_share, 2)::number(14,2) AS coverage_premium,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM RAW_AMS.POLICIES p
JOIN _coverage_catalog cc ON cc.lob_code = p.lob_code;

-- Quotes: one bound quote per new-business policy + unbound quotes (lost / open).
CREATE OR REPLACE TABLE RAW_AMS.QUOTES AS
WITH bound AS (
  SELECT p.client_id, p.producer_id, p.carrier_id, p.lob_code,
         ROUND(p.written_premium * (1 + ((ABS(HASH(p.policy_id, 'qp')) % 11) - 5) / 100.0), 2) AS quoted_premium,
         DATEADD(day, -(3 + ABS(HASH(p.policy_id, 'qd')) % 28), p.effective_date) AS quote_date,
         'Bound' AS quote_status, p.policy_id AS bound_policy_id
  FROM RAW_AMS.POLICIES p WHERE p.term_number = 1
),
unbound AS (
  SELECT o.client_id, o.producer_id, lp.carrier_id, o.lob_code,
         ROUND(o.term_premium * (0.85 + UNIFORM(0::float, 0.5::float, RANDOM())), 2),
         DATEADD(day, -UNIFORM(1, 1460, RANDOM()), CURRENT_DATE()),
         'Lost', NULL
  FROM _orig o
  JOIN _lob_products lp ON lp.lob_code = o.lob_code AND lp.rn = 1 + (ABS(HASH(o.orig_id, 'uq')) % lp.cnt)
  CROSS JOIN (SELECT column1 AS k FROM VALUES (1), (2)) k
)
SELECT ROW_NUMBER() OVER (ORDER BY quote_date, client_id) AS quote_id,
       client_id, producer_id, carrier_id, lob_code, quoted_premium::number(14,2) AS quoted_premium, quote_date,
       IFF(quote_status = 'Lost' AND quote_date > DATEADD(day, -30, CURRENT_DATE()), 'Open', quote_status) AS quote_status,
       bound_policy_id,
       quote_date::timestamp_ntz AS created_at,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM (SELECT * FROM bound UNION ALL SELECT * FROM unbound);

-- -----------------------------------------------------------------------------
-- RAW_CARRIER: monthly commission statements (carrier x agency x month) + lines
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TEMPORARY TABLE _stmt_src AS
SELECT tx.transaction_id, tx.transaction_type, tx.transaction_date, tx.premium_change,
       p.policy_id, p.policy_number, p.carrier_id, p.lob_code, p.term_number, p.effective_date,
       b.agency_id,
       DATE_TRUNC('month', tx.transaction_date) AS statement_period,
       DATEADD(day, 9, DATEADD(month, 1, DATE_TRUNC('month', tx.transaction_date))) AS statement_date
FROM RAW_AMS.POLICY_TRANSACTIONS tx
JOIN RAW_AMS.POLICIES p ON p.policy_id = tx.policy_id
JOIN RAW_AMS.PRODUCERS pr ON pr.producer_id = p.producer_id
JOIN RAW_AMS.BRANCHES b ON b.branch_id = pr.branch_id;

DELETE FROM _stmt_src WHERE statement_date > CURRENT_DATE();
-- planted: carriers occasionally leave a transaction off the statement
DELETE FROM _stmt_src
WHERE ABS(HASH(transaction_id, 'omit')) % 1000 < 4 AND transaction_date < DATEADD(day, -60, CURRENT_DATE());

CREATE OR REPLACE TABLE RAW_CARRIER.COMMISSION_STATEMENTS AS
SELECT DENSE_RANK() OVER (ORDER BY statement_period, carrier_id, agency_id) AS statement_id,
       carrier_id, agency_id, statement_period, statement_date,
       'STM-' || carrier_id || '-' || agency_id || '-' || TO_CHAR(statement_period, 'YYYYMM') AS statement_reference,
       COUNT(*) AS line_count,
       statement_date::timestamp_ltz AS _loaded_at
FROM _stmt_src
GROUP BY carrier_id, agency_id, statement_period, statement_date;

CREATE OR REPLACE TABLE RAW_CARRIER.COMMISSION_STATEMENT_LINES AS
WITH src AS (
  SELECT s.*, st.statement_id,
         IFF(s.term_number = 1, 'NB', 'RN') AS business_type,
         cs.commission_rate AS schedule_rate,
         ABS(HASH(s.transaction_id, 'var')) % 1000 AS r_var,
         ABS(HASH(s.transaction_id, 'pn')) % 1000 AS r_pn
  FROM _stmt_src s
  JOIN RAW_CARRIER.COMMISSION_STATEMENTS st
    ON st.carrier_id = s.carrier_id AND st.agency_id = s.agency_id AND st.statement_period = s.statement_period
  JOIN RAW_CARRIER.COMMISSION_SCHEDULES cs
    ON cs.carrier_id = s.carrier_id AND cs.lob_code = s.lob_code
   AND cs.business_type = IFF(s.term_number = 1, 'NB', 'RN')
   AND s.effective_date BETWEEN cs.effective_from AND COALESCE(cs.effective_to, '9999-12-31'::date)
)
SELECT ROW_NUMBER() OVER (ORDER BY statement_id, transaction_id) AS statement_line_id,
       statement_id,
       -- planted: messy (~1%) and unmatchable (~0.3%) policy numbers
       CASE WHEN r_pn < 3 THEN 'X' || SUBSTR(policy_number, 2)
            WHEN r_pn < 13 THEN '  ' || LOWER(policy_number) || ' '
            ELSE policy_number END AS policy_number,
       'CT' || LPAD(transaction_id, 10, '0') AS carrier_transaction_ref,
       CASE transaction_type WHEN 'NEW' THEN 'NB' WHEN 'RENEW' THEN 'RN' WHEN 'ENDORSE' THEN 'ENDT' ELSE 'CANC' END
         AS commission_type_code,
       transaction_date AS transaction_effective_date,
       premium_change AS written_premium,
       -- planted: ~3% of lines paid at the wrong rate
       (schedule_rate + IFF(r_var < 30, IFF(r_var % 2 = 0, 0.0150, -0.0200), 0))::number(6,4) AS commission_rate,
       ROUND(premium_change * (schedule_rate + IFF(r_var < 30, IFF(r_var % 2 = 0, 0.0150, -0.0200), 0)), 2)::number(14,2)
         AS commission_amount,
       IFF(ABS(HASH(transaction_id, 'cur')) % 1000 < 4, 'usd', 'USD') AS currency_code,
       statement_date::timestamp_ltz AS _loaded_at
FROM src;

-- -----------------------------------------------------------------------------
-- RAW_CLAIMS
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE RAW_CLAIMS.ADJUSTERS AS
SELECT ROW_NUMBER() OVER (ORDER BY c.carrier_id, k.k) AS adjuster_id, c.carrier_id,
       GET(n.first_names, ABS(HASH(c.carrier_id, k.k, 'af')) % 48)::varchar || ' ' ||
       GET(n.last_names, ABS(HASH(c.carrier_id, k.k, 'al')) % 48)::varchar AS adjuster_name,
       GET(ARRAY_CONSTRUCT('West','South','Midwest','Northeast'), k.k % 4)::varchar AS region,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM RAW_CARRIER.CARRIERS c
CROSS JOIN (SELECT SEQ4() AS k FROM TABLE(GENERATOR(ROWCOUNT => 8))) k
CROSS JOIN _names n;

CREATE OR REPLACE TABLE RAW_CLAIMS.CLAIMS AS
WITH c AS (
  SELECT p.policy_id, p.carrier_id, p.lob_code, l.lob_category, p.written_premium,
         DATEADD(day, ABS(HASH(p.policy_id, 'loss')) % GREATEST(DATEDIFF(day, p.effective_date, LEAST(p.expiration_date, CURRENT_DATE())), 1),
                 p.effective_date) AS loss_date,
         ABS(HASH(p.policy_id, 'sev')) % 1000 AS r_sev
  FROM RAW_AMS.POLICIES p
  JOIN RAW_REF.LINES_OF_BUSINESS l ON l.lob_code = p.lob_code
  WHERE ABS(HASH(p.policy_id, 'claim')) % 1000 < 150 AND p.lob_code <> 'LIFE'
)
SELECT ROW_NUMBER() OVER (ORDER BY loss_date, policy_id) AS claim_id,
       'CLM-' || LPAD(ROW_NUMBER() OVER (ORDER BY loss_date, policy_id), 8, '0') AS claim_number,
       c.policy_id, c.loss_date,
       DATEADD(day, ABS(HASH(c.policy_id, 'rep')) % 21, c.loss_date) AS reported_date,
       CASE WHEN c.lob_category = 'Personal'
            THEN GET(ARRAY_CONSTRUCT('Collision','Water Damage','Theft','Wind/Hail','Fire','Liability'), ABS(HASH(c.policy_id, 'cause')) % 6)::varchar
            ELSE GET(ARRAY_CONSTRUCT('Bodily Injury','Property Damage','Workplace Injury','Business Interruption','Data Breach','Professional Error'), ABS(HASH(c.policy_id, 'cause')) % 6)::varchar
       END AS loss_cause,
       a.adjuster_id,
       ROUND(c.written_premium * (0.3 + c.r_sev / 1000.0 * 4.5), 2)::number(14,2) AS _ultimate_severity,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM c
JOIN RAW_CLAIMS.ADJUSTERS a ON a.carrier_id = c.carrier_id AND (a.adjuster_id % 8) = (ABS(HASH(c.policy_id, 'adj')) % 8)
WHERE c.loss_date <= CURRENT_DATE();

ALTER TABLE RAW_CLAIMS.CLAIMS ADD COLUMN claim_status VARCHAR;
ALTER TABLE RAW_CLAIMS.CLAIMS ADD COLUMN closed_date DATE;
ALTER TABLE RAW_CLAIMS.CLAIMS ADD COLUMN _updated_at TIMESTAMP_NTZ;
UPDATE RAW_CLAIMS.CLAIMS SET
  claim_status = CASE WHEN reported_date < DATEADD(day, -90, CURRENT_DATE()) AND ABS(HASH(claim_id, 'open')) % 100 < 88 THEN 'Closed'
                      ELSE 'Open' END,
  closed_date  = CASE WHEN reported_date < DATEADD(day, -90, CURRENT_DATE()) AND ABS(HASH(claim_id, 'open')) % 100 < 88
                      THEN LEAST(DATEADD(day, 30 + ABS(HASH(claim_id, 'cl')) % 180, reported_date), CURRENT_DATE()) END;
UPDATE RAW_CLAIMS.CLAIMS SET _updated_at = COALESCE(closed_date, reported_date)::timestamp_ntz;

CREATE OR REPLACE TABLE RAW_CLAIMS.CLAIM_RESERVES AS
SELECT ROW_NUMBER() OVER (ORDER BY claim_id, reserve_seq) AS reserve_id, claim_id, reserve_date, reserve_type,
       reserve_amount::number(14,2) AS reserve_amount, CURRENT_TIMESTAMP() AS _loaded_at
FROM (
  SELECT claim_id, 1 AS reserve_seq, reported_date AS reserve_date, 'Initial' AS reserve_type,
         ROUND(_ultimate_severity * 0.8, 2) AS reserve_amount
  FROM RAW_CLAIMS.CLAIMS
  UNION ALL
  SELECT claim_id, 2, LEAST(DATEADD(day, 45, reported_date), CURRENT_DATE()), 'Revision', ROUND(_ultimate_severity * 1.05, 2)
  FROM RAW_CLAIMS.CLAIMS WHERE ABS(HASH(claim_id, 'rev')) % 100 < 50
  UNION ALL
  SELECT claim_id, 3, closed_date, 'Closure', 0 FROM RAW_CLAIMS.CLAIMS WHERE claim_status = 'Closed'
);

CREATE OR REPLACE TABLE RAW_CLAIMS.CLAIM_PAYMENTS AS
SELECT ROW_NUMBER() OVER (ORDER BY claim_id, k) AS claim_payment_id, claim_id, payment_date, payment_type,
       amount::number(14,2) AS payment_amount, CURRENT_TIMESTAMP() AS _loaded_at
FROM (
  SELECT c.claim_id, k.k,
         LEAST(DATEADD(day, 10 + 25 * k.k, c.reported_date), COALESCE(c.closed_date, CURRENT_DATE())) AS payment_date,
         IFF(k.k = 3, 'Expense', 'Indemnity') AS payment_type,
         ROUND(c._ultimate_severity * IFF(k.k = 3, 0.08, 0.46), 2) AS amount
  FROM RAW_CLAIMS.CLAIMS c
  CROSS JOIN (SELECT column1 AS k FROM VALUES (1), (2), (3)) k
  WHERE c.claim_status = 'Closed'
     OR (k.k = 1 AND ABS(HASH(c.claim_id, 'partial')) % 100 < 40)
);
ALTER TABLE RAW_CLAIMS.CLAIMS DROP COLUMN _ultimate_severity;

-- -----------------------------------------------------------------------------
-- RAW_BILLING
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE RAW_BILLING.PAYMENT_PLANS AS
SELECT column1::varchar AS payment_plan_code, column2::varchar AS payment_plan_name,
       column3::int AS installment_count, column4::number(8,2) AS installment_fee, CURRENT_TIMESTAMP() AS _loaded_at
FROM VALUES ('ANNUAL','Paid in full',1,0), ('SEMI','Semi-annual',2,5), ('QTR','Quarterly',4,5), ('MONTHLY','Monthly EFT',12,3);

CREATE OR REPLACE TABLE RAW_BILLING.INVOICES AS
WITH inst AS (SELECT SEQ4() AS k FROM TABLE(GENERATOR(ROWCOUNT => 12)))
SELECT ROW_NUMBER() OVER (ORDER BY p.policy_id, i.k) AS invoice_id,
       p.policy_id, p.client_id, p.payment_plan_code,
       i.k + 1 AS installment_number,
       DATEADD(day, -15, DATEADD(month, i.k * (p.term_months / pp.installment_count), p.effective_date)) AS invoice_date,
       DATEADD(day, 15, DATEADD(month, i.k * (p.term_months / pp.installment_count), p.effective_date)) AS due_date,
       IFF(ABS(HASH(p.policy_id, i.k, 'void')) % 1000 < 8, 'Void', 'Issued') AS invoice_status,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM RAW_AMS.POLICIES p
JOIN RAW_BILLING.PAYMENT_PLANS pp ON pp.payment_plan_code = p.payment_plan_code
JOIN inst i ON i.k < LEAST(pp.installment_count, p.term_months)
WHERE DATEADD(day, -15, DATEADD(month, i.k * (p.term_months / pp.installment_count), p.effective_date)) <= CURRENT_DATE()
  AND (p.cancel_date IS NULL
       OR DATEADD(day, -15, DATEADD(month, i.k * (p.term_months / pp.installment_count), p.effective_date)) <= p.cancel_date);

CREATE OR REPLACE TABLE RAW_BILLING.INVOICE_LINES AS
SELECT ROW_NUMBER() OVER (ORDER BY invoice_id, line_type) AS invoice_line_id, invoice_id, line_type,
       amount::number(14,2) AS line_amount, CURRENT_TIMESTAMP() AS _loaded_at
FROM (
  SELECT i.invoice_id, 'Premium' AS line_type,
         ROUND(p.written_premium / LEAST(pp.installment_count, p.term_months), 2) AS amount
  FROM RAW_BILLING.INVOICES i
  JOIN RAW_AMS.POLICIES p ON p.policy_id = i.policy_id
  JOIN RAW_BILLING.PAYMENT_PLANS pp ON pp.payment_plan_code = i.payment_plan_code
  UNION ALL
  SELECT i.invoice_id, 'Installment Fee', pp.installment_fee
  FROM RAW_BILLING.INVOICES i
  JOIN RAW_BILLING.PAYMENT_PLANS pp ON pp.payment_plan_code = i.payment_plan_code
  WHERE pp.installment_fee > 0
  UNION ALL
  SELECT i.invoice_id, 'Premium Tax', ROUND(p.written_premium / LEAST(pp.installment_count, p.term_months) * 0.03, 2)
  FROM RAW_BILLING.INVOICES i
  JOIN RAW_AMS.POLICIES p ON p.policy_id = i.policy_id
  JOIN RAW_BILLING.PAYMENT_PLANS pp ON pp.payment_plan_code = i.payment_plan_code
);

CREATE OR REPLACE TABLE RAW_BILLING.PAYMENTS AS
WITH totals AS (
  SELECT i.invoice_id, i.invoice_date, i.due_date, SUM(l.line_amount) AS invoice_total
  FROM RAW_BILLING.INVOICES i
  JOIN RAW_BILLING.INVOICE_LINES l ON l.invoice_id = i.invoice_id
  WHERE i.invoice_status = 'Issued'
  GROUP BY 1, 2, 3
)
SELECT ROW_NUMBER() OVER (ORDER BY payment_date, invoice_id) AS payment_id, invoice_id, payment_date,
       payment_amount::number(14,2) AS payment_amount, payment_method, CURRENT_TIMESTAMP() AS _loaded_at
FROM (
  SELECT invoice_id,
         DATEADD(day, ABS(HASH(invoice_id, 'pd')) % IFF(ABS(HASH(invoice_id, 'late')) % 100 < 10, 75, 30), invoice_date) AS payment_date,
         IFF(ABS(HASH(invoice_id, 'part')) % 100 < 3, ROUND(invoice_total * 0.5, 2), invoice_total) AS payment_amount,
         GET(ARRAY_CONSTRUCT('ACH','ACH','Credit Card','Check','Agency Sweep'), ABS(HASH(invoice_id, 'pm')) % 5)::varchar AS payment_method
  FROM totals
  WHERE ABS(HASH(invoice_id, 'paid')) % 100 < IFF(due_date < CURRENT_DATE(), 94, 50)
)
WHERE payment_date <= CURRENT_DATE();

-- -----------------------------------------------------------------------------
-- RAW_CRM
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE RAW_CRM.CAMPAIGNS AS
WITH g AS (SELECT SEQ4() AS i FROM TABLE(GENERATOR(ROWCOUNT => 40)))
SELECT i + 1 AS campaign_id,
       GET(ARRAY_CONSTRUCT('Spring Home Bundle','Small Business Week','Cyber Awareness','Auto Switch & Save',
                           'Renewal Review','Contractor Program','Umbrella Upsell','Flood Season Prep'), i % 8)::varchar
         || ' ' || (2023 + FLOOR(i / 10)) AS campaign_name,
       GET(ARRAY_CONSTRUCT('Email','Paid Search','Referral','Events','Social','Direct Mail'), i % 6)::varchar AS channel,
       DATEADD(day, (i * 36) % 1400, DATEADD(day, -1460, CURRENT_DATE())) AS start_date,
       DATEADD(day, 60 + (i * 36) % 1400, DATEADD(day, -1460, CURRENT_DATE())) AS end_date,
       (5000 + (ABS(HASH(i, 'bud')) % 20) * 2500)::number(12,2) AS budget_amount,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM g;

CREATE OR REPLACE TABLE RAW_CRM.LEADS AS
WITH g AS (SELECT SEQ4() AS i FROM TABLE(GENERATOR(ROWCOUNT => 60000)))
SELECT g.i + 1 AS lead_id,
       IFF(ABS(HASH(g.i, 'camp')) % 100 < 80, 1 + ABS(HASH(g.i, 'cid')) % 40, NULL) AS campaign_id,
       GET(n.first_names, ABS(HASH(g.i, 'lf')) % 48)::varchar AS first_name,
       GET(n.last_names, ABS(HASH(g.i, 'll')) % 48)::varchar AS last_name,
       GET(ARRAY_CONSTRUCT('Website','Referral','Campaign','Walk-in','Cross-sell'), ABS(HASH(g.i, 'src')) % 5)::varchar AS lead_source,
       151 + ABS(HASH(g.i, 'lp')) % 850 AS assigned_producer_id,
       DATEADD(minute, -UNIFORM(60, 1460 * 1440, RANDOM()), CURRENT_TIMESTAMP())::timestamp_ntz AS created_at,
       CASE WHEN ABS(HASH(g.i, 'ls')) % 100 < 25 THEN 'Converted'
            WHEN ABS(HASH(g.i, 'ls')) % 100 < 60 THEN 'Disqualified'
            WHEN ABS(HASH(g.i, 'ls')) % 100 < 85 THEN 'Working'
            ELSE 'New' END AS lead_status,
       IFF(ABS(HASH(g.i, 'ls')) % 100 < 25, 1 + ABS(HASH(g.i, 'conv')) % 100000, NULL) AS converted_client_id,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM g CROSS JOIN _names n;
ALTER TABLE RAW_CRM.LEADS ADD COLUMN email VARCHAR;
UPDATE RAW_CRM.LEADS SET email = LOWER(first_name || '.' || last_name || '.lead' || lead_id || '@example.com');

CREATE OR REPLACE TABLE RAW_CRM.OPPORTUNITIES AS
WITH o AS (
  SELECT l.lead_id, l.converted_client_id AS client_id, l.assigned_producer_id AS producer_id, l.created_at,
         ABS(HASH(l.lead_id, 'opp')) AS h
  FROM RAW_CRM.LEADS l WHERE l.lead_status IN ('Converted', 'Working')
  UNION ALL
  SELECT NULL, c.client_id, c.primary_producer_id,
         DATEADD(day, ABS(HASH(c.client_id, 'xs')) % 900, c.created_at), ABS(HASH(c.client_id, 'xsh'))
  FROM RAW_AMS.CLIENTS c WHERE ABS(HASH(c.client_id, 'xsell')) % 100 < 8
)
SELECT ROW_NUMBER() OVER (ORDER BY created_at, h) AS opportunity_id,
       lead_id, client_id, producer_id,
       GET(ARRAY_CONSTRUCT('PAUTO','HOME','UMB','BOP','GL','WC','CPROP','CAUTO','PROF','CYBER'), h % 10)::varchar AS lob_code,
       CASE WHEN created_at > DATEADD(day, -45, CURRENT_TIMESTAMP()) THEN
                 GET(ARRAY_CONSTRUCT('Prospecting','Quoted','Negotiation'), h % 3)::varchar
            WHEN h % 100 < 42 THEN 'Closed Won' ELSE 'Closed Lost' END AS stage,
       (500 + (h % 200) * 75)::number(12,2) AS estimated_premium,
       LEAST(created_at, CURRENT_TIMESTAMP()::timestamp_ntz) AS created_at,
       CASE WHEN created_at <= DATEADD(day, -45, CURRENT_TIMESTAMP())
            THEN DATEADD(day, 7 + h % 40, created_at) END AS closed_at,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM o
WHERE created_at <= CURRENT_TIMESTAMP();

CREATE OR REPLACE TABLE RAW_CRM.ACTIVITIES AS
SELECT ROW_NUMBER() OVER (ORDER BY o.opportunity_id, k.k) AS activity_id,
       o.opportunity_id, o.producer_id,
       GET(ARRAY_CONSTRUCT('Call','Email','Meeting','Quote Sent'), (o.opportunity_id + k.k) % 4)::varchar AS activity_type,
       LEAST(DATEADD(day, k.k * 3, o.created_at), CURRENT_TIMESTAMP()::timestamp_ntz) AS activity_at,
       CURRENT_TIMESTAMP() AS _loaded_at
FROM RAW_CRM.OPPORTUNITIES o
CROSS JOIN (SELECT SEQ4() AS k FROM TABLE(GENERATOR(ROWCOUNT => 4))) k
WHERE k.k < 1 + ABS(HASH(o.opportunity_id, 'act')) % 4;

-- -----------------------------------------------------------------------------
-- Row counts
-- -----------------------------------------------------------------------------
SELECT table_schema, table_name, row_count
FROM DBT_DEMO.INFORMATION_SCHEMA.TABLES
WHERE table_schema LIKE 'RAW\\_%' ESCAPE '\\'
ORDER BY table_schema, table_name;
