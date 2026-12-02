/*============================================================================
  omop_2  -  ETL: staged Synthea CSVs -> OMOP CDM 5.4
  ----------------------------------------------------------------------------
  Reads s_patients, s_encounters, s_conditions, s_meds, s_immun, s_procedures
  and s_observations from 04_stage_omop_2.sql.

  Rules
    - Empty strings become NULL before every date conversion
      (TRY_CONVERT(date, N'') returns 1900-01-01).
    - Visits are keyed on the Synthea encounter id, so child records cannot
      be duplicated by encounters with the same person, class and start time.
    - Every coded event goes to the CDM table of its standard concept's
      domain_id, as in the OHDSI ETL-Synthea.
    - DRUG_ERA (RxNorm ingredients) and CONDITION_ERA use the 30-day
      persistence window.
    - Measurement units are mapped to UCUM concepts (unit_concept_id).
    - text -> *_source_value, standard concept -> *_concept_id, unmapped -> 0
      (an unmapped event stays in the table of its source file).
  Re-runnable: deletes what it reloads, child tables first.
============================================================================*/
USE omop_2;
GO
SET NOCOUNT ON;

DELETE FROM CONDITION_ERA;        DELETE FROM DRUG_ERA;
DELETE FROM DRUG_EXPOSURE;        DELETE FROM CONDITION_OCCURRENCE;
DELETE FROM PROCEDURE_OCCURRENCE; DELETE FROM DEVICE_EXPOSURE;
DELETE FROM MEASUREMENT;          DELETE FROM OBSERVATION;
DELETE FROM VISIT_OCCURRENCE;     DELETE FROM OBSERVATION_PERIOD;
DELETE FROM DEATH;                DELETE FROM PERSON;
GO

/*--------------------------- crosswalk (unchanged) -------------------------*/
IF OBJECT_ID('dbo.code_to_standard') IS NOT NULL DROP TABLE dbo.code_to_standard;
;WITH maps AS (
   SELECT sc.vocabulary_id, sc.concept_code, sc.concept_id AS source_concept_id,
          COALESCE(cr.concept_id_2,
                   CASE WHEN sc.standard_concept='S' THEN sc.concept_id ELSE 0 END) AS target_concept_id,
          ROW_NUMBER() OVER (PARTITION BY sc.vocabulary_id, sc.concept_code
                             ORDER BY CASE WHEN cr.concept_id_2 IS NOT NULL THEN 0 ELSE 1 END,
                                      cr.concept_id_2) rn
   FROM CONCEPT sc
   LEFT JOIN CONCEPT_RELATIONSHIP cr
          ON cr.concept_id_1 = sc.concept_id
         AND cr.relationship_id = 'Maps to'
         AND cr.invalid_reason IS NULL
   WHERE sc.vocabulary_id IN ('SNOMED','RxNorm','CVX','LOINC')
)
SELECT vocabulary_id, concept_code, source_concept_id, target_concept_id
INTO dbo.code_to_standard
FROM maps WHERE rn = 1;
CREATE CLUSTERED INDEX ix_cts ON dbo.code_to_standard (vocabulary_id, concept_code);
GO

/*--------------------------- PERSON / DEATH --------------------------------*/
INSERT INTO PERSON
    (person_id, gender_concept_id, year_of_birth, month_of_birth, day_of_birth,
     birth_datetime, race_concept_id, ethnicity_concept_id,
     person_source_value, gender_source_value, race_source_value, ethnicity_source_value)
SELECT ROW_NUMBER() OVER (ORDER BY p.Id),
       CASE p.GENDER WHEN 'M' THEN 8507 WHEN 'F' THEN 8532 ELSE 0 END,
       YEAR(b.bd), MONTH(b.bd), DAY(b.bd), CAST(b.bd AS datetime),
       CASE LOWER(p.RACE)
            WHEN 'white' THEN 8527 WHEN 'black' THEN 8516 WHEN 'asian' THEN 8515
            WHEN 'native' THEN 8657 WHEN 'hawaiian' THEN 8557 ELSE 0 END,
       CASE LOWER(p.ETHNICITY) WHEN 'hispanic' THEN 38003563 WHEN 'nonhispanic' THEN 38003564 ELSE 0 END,
       p.Id, p.GENDER, p.RACE, p.ETHNICITY
FROM dbo.s_patients p
CROSS APPLY (SELECT TRY_CONVERT(date, NULLIF(LTRIM(RTRIM(p.BIRTHDATE)), N'')) AS bd) b;

IF OBJECT_ID('dbo.map_person') IS NOT NULL DROP TABLE dbo.map_person;
SELECT p.Id AS guid, per.person_id
INTO dbo.map_person
FROM dbo.s_patients p JOIN PERSON per ON per.person_source_value = p.Id;
CREATE UNIQUE CLUSTERED INDEX ix_mp ON dbo.map_person(guid);

INSERT INTO DEATH (person_id, death_date, death_datetime, death_type_concept_id)
SELECT mp.person_id, d.dod, CAST(d.dod AS datetime), 32817
FROM dbo.s_patients p
JOIN dbo.map_person mp ON mp.guid = p.Id
CROSS APPLY (SELECT TRY_CONVERT(date, NULLIF(LTRIM(RTRIM(p.DEATHDATE)), N'')) AS dod) d
WHERE d.dod IS NOT NULL;
GO

/*--------------------------- VISIT -----------------------------------*/
IF OBJECT_ID('dbo.map_visit') IS NOT NULL DROP TABLE dbo.map_visit;
SELECT e.Id AS guid, ROW_NUMBER() OVER (ORDER BY e.Id) AS visit_occurrence_id, mp.person_id
INTO dbo.map_visit
FROM dbo.s_encounters e JOIN dbo.map_person mp ON mp.guid = e.PATIENT;
CREATE UNIQUE CLUSTERED INDEX ix_mv ON dbo.map_visit(guid);

INSERT INTO VISIT_OCCURRENCE
    (visit_occurrence_id, person_id, visit_concept_id, visit_start_date, visit_start_datetime,
     visit_end_date, visit_end_datetime, visit_type_concept_id, visit_source_value)
SELECT mv.visit_occurrence_id, mv.person_id,
       CASE LOWER(e.ENCOUNTERCLASS)
            WHEN 'inpatient'  THEN 9201 WHEN 'emergency' THEN 9203
            WHEN 'urgentcare' THEN 9203 WHEN 'ambulatory' THEN 9202
            WHEN 'outpatient' THEN 9202 WHEN 'wellness'   THEN 9202 ELSE 9202 END,
       CAST(t.s AS date), t.s, CAST(COALESCE(t.e, t.s) AS date), COALESCE(t.e, t.s),
       32817, e.ENCOUNTERCLASS
FROM dbo.s_encounters e
JOIN dbo.map_visit mv ON mv.guid = e.Id
CROSS APPLY (SELECT TRY_CONVERT(datetime2(0), NULLIF(LTRIM(RTRIM(REPLACE(e.START_,'Z',''))), N'')) AS s,
                    TRY_CONVERT(datetime2(0), NULLIF(LTRIM(RTRIM(REPLACE(e.STOP_, 'Z',''))), N'')) AS e) t;

INSERT INTO OBSERVATION_PERIOD
    (observation_period_id, person_id, observation_period_start_date,
     observation_period_end_date, period_type_concept_id)
SELECT ROW_NUMBER() OVER (ORDER BY person_id), person_id,
       MIN(visit_start_date), MAX(visit_end_date), 32817
FROM VISIT_OCCURRENCE GROUP BY person_id;
GO

/*--------------------------- one event table ---------------------*/
IF OBJECT_ID('dbo.etl_events') IS NOT NULL DROP TABLE dbo.etl_events;
CREATE TABLE dbo.etl_events (
    origin              VARCHAR(20)   NOT NULL,   -- table named after the source file
    person_id           INT           NOT NULL,
    visit_occurrence_id INT           NULL,
    start_date          DATE          NULL,
    end_date            DATE          NULL,
    source_code         NVARCHAR(50)  NULL,
    source_concept_id   INT           NOT NULL,
    target_concept_id   INT           NOT NULL,
    value_as_number     FLOAT         NULL,
    value_text          NVARCHAR(60)  NULL,
    unit_source_value   NVARCHAR(50)  NULL,
    target_domain       VARCHAR(20)   NULL
);

INSERT INTO dbo.etl_events (origin, person_id, visit_occurrence_id, start_date, end_date,
                            source_code, source_concept_id, target_concept_id)
SELECT 'Condition', mp.person_id, mv.visit_occurrence_id,
       TRY_CONVERT(date, NULLIF(LTRIM(RTRIM(c.START_)), N'')),
       TRY_CONVERT(date, NULLIF(LTRIM(RTRIM(c.STOP_)),  N'')),
       c.CODE, COALESCE(x.source_concept_id,0), COALESCE(x.target_concept_id,0)
FROM dbo.s_conditions c
JOIN dbo.map_person mp ON mp.guid = c.PATIENT
LEFT JOIN dbo.map_visit mv ON mv.guid = c.ENCOUNTER
LEFT JOIN dbo.code_to_standard x ON x.vocabulary_id='SNOMED' AND x.concept_code=c.CODE;

INSERT INTO dbo.etl_events (origin, person_id, visit_occurrence_id, start_date, end_date,
                            source_code, source_concept_id, target_concept_id)
SELECT 'Procedure', mp.person_id, mv.visit_occurrence_id,
       TRY_CONVERT(date, NULLIF(LTRIM(RTRIM(REPLACE(p.START_,'Z',''))), N'')),
       TRY_CONVERT(date, NULLIF(LTRIM(RTRIM(REPLACE(p.STOP_, 'Z',''))), N'')),
       p.CODE, COALESCE(x.source_concept_id,0), COALESCE(x.target_concept_id,0)
FROM dbo.s_procedures p
JOIN dbo.map_person mp ON mp.guid = p.PATIENT
LEFT JOIN dbo.map_visit mv ON mv.guid = p.ENCOUNTER
LEFT JOIN dbo.code_to_standard x ON x.vocabulary_id='SNOMED' AND x.concept_code=p.CODE;

INSERT INTO dbo.etl_events (origin, person_id, visit_occurrence_id, start_date, end_date,
                            source_code, source_concept_id, target_concept_id)
SELECT 'Drug', mp.person_id, mv.visit_occurrence_id,
       TRY_CONVERT(date, NULLIF(LTRIM(RTRIM(REPLACE(m.START_,'Z',''))), N'')),
       TRY_CONVERT(date, NULLIF(LTRIM(RTRIM(REPLACE(m.STOP_, 'Z',''))), N'')),
       m.CODE, COALESCE(x.source_concept_id,0), COALESCE(x.target_concept_id,0)
FROM dbo.s_meds m
JOIN dbo.map_person mp ON mp.guid = m.PATIENT
LEFT JOIN dbo.map_visit mv ON mv.guid = m.ENCOUNTER
LEFT JOIN dbo.code_to_standard x ON x.vocabulary_id='RxNorm' AND x.concept_code=m.CODE;

INSERT INTO dbo.etl_events (origin, person_id, visit_occurrence_id, start_date, end_date,
                            source_code, source_concept_id, target_concept_id)
SELECT 'Drug', mp.person_id, mv.visit_occurrence_id,
       TRY_CONVERT(date, NULLIF(LTRIM(RTRIM(REPLACE(i.DATE_,'Z',''))), N'')), NULL,
       i.CODE, COALESCE(x.source_concept_id,0), COALESCE(x.target_concept_id,0)
FROM dbo.s_immun i
JOIN dbo.map_person mp ON mp.guid = i.PATIENT
LEFT JOIN dbo.map_visit mv ON mv.guid = i.ENCOUNTER
LEFT JOIN dbo.code_to_standard x ON x.vocabulary_id='CVX' AND x.concept_code=i.CODE;

INSERT INTO dbo.etl_events (origin, person_id, visit_occurrence_id, start_date, end_date,
                            source_code, source_concept_id, target_concept_id,
                            value_as_number, value_text, unit_source_value)
SELECT CASE WHEN o.TYPE = 'numeric' THEN 'Measurement' ELSE 'Observation' END,
       mp.person_id, mv.visit_occurrence_id,
       TRY_CONVERT(date, NULLIF(LTRIM(RTRIM(REPLACE(o.DATE_,'Z',''))), N'')), NULL,
       o.CODE, COALESCE(x.source_concept_id,0), COALESCE(x.target_concept_id,0),
       CASE WHEN o.TYPE = 'numeric' THEN TRY_CAST(o.VALUE AS FLOAT) END,
       LEFT(NULLIF(o.VALUE, N''),60), LEFT(NULLIF(o.UNITS, N''),50)
FROM dbo.s_observations o
JOIN dbo.map_person mp ON mp.guid = o.PATIENT
LEFT JOIN dbo.map_visit mv ON mv.guid = o.ENCOUNTER
LEFT JOIN dbo.code_to_standard x ON x.vocabulary_id='LOINC' AND x.concept_code=o.CODE;

-- route by the domain of the standard concept; unmapped events keep their origin
UPDATE ev SET target_domain =
       CASE WHEN c.domain_id IN ('Condition','Procedure','Drug','Measurement','Observation','Device')
            THEN c.domain_id ELSE ev.origin END
FROM dbo.etl_events ev
LEFT JOIN CONCEPT c ON c.concept_id = ev.target_concept_id AND ev.target_concept_id <> 0;

SELECT origin, target_domain, COUNT(*) AS n
FROM dbo.etl_events GROUP BY origin, target_domain ORDER BY origin, target_domain;
GO

/*--------------------------- UCUM unit map --------------------------
  UCUM codes are case-sensitive (mL vs ML); the database collation is not, so
  the map is matched with a case-sensitive collation and keeps one row per code. */
IF OBJECT_ID('dbo.unit_map') IS NOT NULL DROP TABLE dbo.unit_map;
SELECT u.unit_code, MIN(c.concept_id) AS concept_id
INTO dbo.unit_map
FROM (SELECT DISTINCT unit_source_value COLLATE Latin1_General_CS_AS AS unit_code
      FROM dbo.etl_events WHERE unit_source_value IS NOT NULL) u
JOIN CONCEPT c ON c.vocabulary_id = 'UCUM' AND c.standard_concept = 'S' AND c.invalid_reason IS NULL
              AND c.concept_code COLLATE Latin1_General_CS_AS = u.unit_code
GROUP BY u.unit_code;
GO

/*--------------------------- write each CDM table --------------------------*/
INSERT INTO CONDITION_OCCURRENCE
    (condition_occurrence_id, person_id, condition_concept_id, condition_start_date,
     condition_end_date, condition_type_concept_id, visit_occurrence_id,
     condition_source_value, condition_source_concept_id)
SELECT ROW_NUMBER() OVER (ORDER BY person_id, start_date, source_code), person_id, target_concept_id,
       start_date, end_date, 32817, visit_occurrence_id, source_code, source_concept_id
FROM dbo.etl_events WHERE target_domain = 'Condition' AND start_date IS NOT NULL;

INSERT INTO PROCEDURE_OCCURRENCE
    (procedure_occurrence_id, person_id, procedure_concept_id, procedure_date, procedure_end_date,
     procedure_type_concept_id, visit_occurrence_id, procedure_source_value, procedure_source_concept_id)
SELECT ROW_NUMBER() OVER (ORDER BY person_id, start_date, source_code), person_id, target_concept_id,
       start_date, end_date, 32817, visit_occurrence_id, source_code, source_concept_id
FROM dbo.etl_events WHERE target_domain = 'Procedure' AND start_date IS NOT NULL;

INSERT INTO DRUG_EXPOSURE
    (drug_exposure_id, person_id, drug_concept_id, drug_exposure_start_date,
     drug_exposure_end_date, drug_type_concept_id, visit_occurrence_id,
     drug_source_value, drug_source_concept_id)
SELECT ROW_NUMBER() OVER (ORDER BY person_id, start_date, source_code), person_id, target_concept_id,
       start_date, COALESCE(end_date, start_date), 32817, visit_occurrence_id, source_code, source_concept_id
FROM dbo.etl_events WHERE target_domain = 'Drug' AND start_date IS NOT NULL;

INSERT INTO DEVICE_EXPOSURE
    (device_exposure_id, person_id, device_concept_id, device_exposure_start_date,
     device_exposure_end_date, device_type_concept_id, visit_occurrence_id,
     device_source_value, device_source_concept_id)
SELECT ROW_NUMBER() OVER (ORDER BY person_id, start_date, source_code), person_id, target_concept_id,
       start_date, end_date, 32817, visit_occurrence_id, source_code, source_concept_id
FROM dbo.etl_events WHERE target_domain = 'Device' AND start_date IS NOT NULL;

INSERT INTO MEASUREMENT
    (measurement_id, person_id, measurement_concept_id, measurement_date,
     measurement_type_concept_id, value_as_number, unit_concept_id, visit_occurrence_id,
     measurement_source_value, measurement_source_concept_id, unit_source_value, value_source_value)
SELECT ROW_NUMBER() OVER (ORDER BY ev.person_id, ev.start_date, ev.source_code), ev.person_id, ev.target_concept_id,
       ev.start_date, 32817, ev.value_as_number, COALESCE(u.concept_id, 0), ev.visit_occurrence_id,
       ev.source_code, ev.source_concept_id, ev.unit_source_value, LEFT(ev.value_text, 50)   -- CDM: varchar(50)
FROM dbo.etl_events ev
LEFT JOIN dbo.unit_map u ON u.unit_code = ev.unit_source_value COLLATE Latin1_General_CS_AS
WHERE ev.target_domain = 'Measurement' AND ev.start_date IS NOT NULL;

INSERT INTO OBSERVATION
    (observation_id, person_id, observation_concept_id, observation_date,
     observation_type_concept_id, value_as_number, value_as_string, unit_concept_id,
     visit_occurrence_id, observation_source_value, observation_source_concept_id, unit_source_value)
SELECT ROW_NUMBER() OVER (ORDER BY ev.person_id, ev.start_date, ev.source_code), ev.person_id, ev.target_concept_id,
       ev.start_date, 32817, ev.value_as_number, ev.value_text,
       CASE WHEN ev.unit_source_value IS NULL THEN NULL ELSE COALESCE(u.concept_id, 0) END,
       ev.visit_occurrence_id, ev.source_code, ev.source_concept_id, ev.unit_source_value
FROM dbo.etl_events ev
LEFT JOIN dbo.unit_map u ON u.unit_code = ev.unit_source_value COLLATE Latin1_General_CS_AS
WHERE ev.target_domain = 'Observation' AND ev.start_date IS NOT NULL;
GO

/*--------------------------- eras ------------------------------------*/
;WITH de AS (
    SELECT d.person_id, c.concept_id AS ingredient_concept_id,
           d.drug_exposure_start_date AS s, COALESCE(d.drug_exposure_end_date, d.drug_exposure_start_date) AS e
    FROM DRUG_EXPOSURE d
    JOIN CONCEPT_ANCESTOR ca ON ca.descendant_concept_id = d.drug_concept_id
    JOIN CONCEPT c ON c.concept_id = ca.ancestor_concept_id AND c.concept_class_id = 'Ingredient'
                  AND c.vocabulary_id IN ('RxNorm','RxNorm Extension') AND c.standard_concept = 'S'
    WHERE d.drug_concept_id <> 0
), o AS (
    SELECT *, MAX(DATEADD(day, 30, e)) OVER (PARTITION BY person_id, ingredient_concept_id
              ORDER BY s, e ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS prev_end
    FROM de
), g AS (
    SELECT *, SUM(CASE WHEN prev_end IS NULL OR s > prev_end THEN 1 ELSE 0 END)
              OVER (PARTITION BY person_id, ingredient_concept_id ORDER BY s, e ROWS UNBOUNDED PRECEDING) AS grp
    FROM o
), era AS (
    SELECT person_id, ingredient_concept_id, MIN(s) AS s, MAX(e) AS e, COUNT(*) AS n,
           SUM(DATEDIFF(day, s, e)) AS exposed_days
    FROM g GROUP BY person_id, ingredient_concept_id, grp
)
INSERT INTO DRUG_ERA (drug_era_id, person_id, drug_concept_id, drug_era_start_date,
                      drug_era_end_date, drug_exposure_count, gap_days)
SELECT ROW_NUMBER() OVER (ORDER BY person_id, ingredient_concept_id, s),
       person_id, ingredient_concept_id, s, e, n,
       CASE WHEN DATEDIFF(day, s, e) - exposed_days > 0 THEN DATEDIFF(day, s, e) - exposed_days ELSE 0 END
FROM era;
GO

;WITH ce AS (
    SELECT person_id, condition_concept_id, condition_start_date AS s,
           COALESCE(condition_end_date, condition_start_date) AS e
    FROM CONDITION_OCCURRENCE WHERE condition_concept_id <> 0
), o AS (
    SELECT *, MAX(DATEADD(day, 30, e)) OVER (PARTITION BY person_id, condition_concept_id
              ORDER BY s, e ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING) AS prev_end
    FROM ce
), g AS (
    SELECT *, SUM(CASE WHEN prev_end IS NULL OR s > prev_end THEN 1 ELSE 0 END)
              OVER (PARTITION BY person_id, condition_concept_id ORDER BY s, e ROWS UNBOUNDED PRECEDING) AS grp
    FROM o
)
INSERT INTO CONDITION_ERA (condition_era_id, person_id, condition_concept_id,
                           condition_era_start_date, condition_era_end_date, condition_occurrence_count)
SELECT ROW_NUMBER() OVER (ORDER BY person_id, condition_concept_id, MIN(s)),
       person_id, condition_concept_id, MIN(s), MAX(e), COUNT(*)
FROM g GROUP BY person_id, condition_concept_id, grp;
GO

UPDATE CDM_SOURCE SET cdm_etl_reference = '05_etl_omop_2.sql',
                      cdm_release_date = CAST(GETDATE() AS date);
GO
PRINT 'omop_2: ETL complete.';
GO
