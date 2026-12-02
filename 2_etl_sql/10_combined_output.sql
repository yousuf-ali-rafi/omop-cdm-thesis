/**********************************************************************************************
  FINAL DEFENSE - 17 June 2026
  COMBINED CROSS-DATABASE OMOP CDM 5.4 OUTPUT  (omop_1 + omop_2 + omop_3)
  ============================================================================================
  Purpose : One script that runs MANY analytical queries across ALL THREE OMOP CDM databases
            and labels EVERY result row with the database it came from, so during the defense
            it is always visible which source the number is coming from.

  Style   : modelled on the OHDSI ETL-Synthea v5.4 sql_server scripts
            (https://github.com/OHDSI/ETL-Synthea/tree/main/inst/sql/sql_server/cdm_version/v540)
            - one clearly-commented section per result, PRINT progress markers, standard
            concept_id resolved through each database's own CONCEPT table.

  The three databases (each = the SAME OMOP CDM 5.4 schema + OHDSI vocabulary, one per source):
      omop_1 . Healthcare EHR (structured CSV export)
      omop_2 . Synthea (synthetic patient generator)
      omop_3 . Gov Health   (Lithuanian open-data kidney-biopsy registry)

  KEY OMOP CODES shown throughout (code AND human name, side by side):
      Gender : MALE = 8507 , FEMALE = 8532 , unknown/unmapped = 0
      Visit  : Inpatient = 9201 , Outpatient = 9202 , Emergency = 9203
      A *_concept_id of 0 = OMOP "No matching concept" (kept, never discarded).

  PREREQUISITES
      * All three databases live on the SAME SQL Server instance (three-part names db.dbo.table).
      * Each database has the OHDSI vocabulary loaded (CONCEPT etc.).
      * Run the whole file; each section returns its own result grid.
  SQL Server 2017+ (uses STRING-free standard aggregates; CONCAT, IIF).
**********************************************************************************************/
SET NOCOUNT ON;
GO

/*============================================================================================
  SECTION 1 - DATABASE INVENTORY: row counts of the main CDM tables, per database
  (Proves what is loaded where; the source_database column is the "where from" label.)
============================================================================================*/
PRINT '=== SECTION 1: table row-count inventory per database ===';
SELECT src AS source_database, cdm_table, n_rows FROM (
   SELECT 'omop_1 . Healthcare EHR' src, 'PERSON' cdm_table, COUNT(*) n_rows FROM omop_1.dbo.PERSON
   UNION ALL SELECT 'omop_1 . Healthcare EHR','VISIT_OCCURRENCE',     COUNT(*) FROM omop_1.dbo.VISIT_OCCURRENCE
   UNION ALL SELECT 'omop_1 . Healthcare EHR','CONDITION_OCCURRENCE', COUNT(*) FROM omop_1.dbo.CONDITION_OCCURRENCE
   UNION ALL SELECT 'omop_1 . Healthcare EHR','DRUG_EXPOSURE',        COUNT(*) FROM omop_1.dbo.DRUG_EXPOSURE
   UNION ALL SELECT 'omop_1 . Healthcare EHR','DEATH',                COUNT(*) FROM omop_1.dbo.DEATH
   UNION ALL SELECT 'omop_2 . Synthea','PERSON',               COUNT(*) FROM omop_2.dbo.PERSON
   UNION ALL SELECT 'omop_2 . Synthea','VISIT_OCCURRENCE',      COUNT(*) FROM omop_2.dbo.VISIT_OCCURRENCE
   UNION ALL SELECT 'omop_2 . Synthea','CONDITION_OCCURRENCE',  COUNT(*) FROM omop_2.dbo.CONDITION_OCCURRENCE
   UNION ALL SELECT 'omop_2 . Synthea','DRUG_EXPOSURE',         COUNT(*) FROM omop_2.dbo.DRUG_EXPOSURE
   UNION ALL SELECT 'omop_2 . Synthea','PROCEDURE_OCCURRENCE',  COUNT(*) FROM omop_2.dbo.PROCEDURE_OCCURRENCE
   UNION ALL SELECT 'omop_2 . Synthea','MEASUREMENT',           COUNT(*) FROM omop_2.dbo.MEASUREMENT
   UNION ALL SELECT 'omop_2 . Synthea','OBSERVATION',           COUNT(*) FROM omop_2.dbo.OBSERVATION
   UNION ALL SELECT 'omop_2 . Synthea','DEATH',                 COUNT(*) FROM omop_2.dbo.DEATH
   UNION ALL SELECT 'omop_3 . Gov Health','PERSON',               COUNT(*) FROM omop_3.dbo.PERSON
   UNION ALL SELECT 'omop_3 . Gov Health','VISIT_OCCURRENCE',      COUNT(*) FROM omop_3.dbo.VISIT_OCCURRENCE
   UNION ALL SELECT 'omop_3 . Gov Health','CONDITION_OCCURRENCE',  COUNT(*) FROM omop_3.dbo.CONDITION_OCCURRENCE
   UNION ALL SELECT 'omop_3 . Gov Health','PROCEDURE_OCCURRENCE',  COUNT(*) FROM omop_3.dbo.PROCEDURE_OCCURRENCE
   UNION ALL SELECT 'omop_3 . Gov Health','OBSERVATION',           COUNT(*) FROM omop_3.dbo.OBSERVATION
   UNION ALL SELECT 'omop_3 . Gov Health','DEATH',                 COUNT(*) FROM omop_3.dbo.DEATH
) t
ORDER BY source_database, cdm_table;
GO

/*============================================================================================
  SECTION 2 - HOW MANY PERSONS, per database and combined grand total
============================================================================================*/
PRINT '=== SECTION 2: person counts ===';
SELECT 'omop_1 . Healthcare EHR' AS source_database, COUNT(*) AS persons FROM omop_1.dbo.PERSON
UNION ALL SELECT 'omop_2 . Synthea',     COUNT(*) FROM omop_2.dbo.PERSON
UNION ALL SELECT 'omop_3 . Gov Health',  COUNT(*) FROM omop_3.dbo.PERSON
UNION ALL SELECT 'ALL THREE (combined total)',
       (SELECT COUNT(*) FROM omop_1.dbo.PERSON)
     + (SELECT COUNT(*) FROM omop_2.dbo.PERSON)
     + (SELECT COUNT(*) FROM omop_3.dbo.PERSON);
GO

/*============================================================================================
  SECTION 3 - HOW MANY MALE / FEMALE  (gender CODE 8507/8532 AND name, per database)
  The gender_code column shows the exact OMOP concept_id; gender_name is the label via CONCEPT.
============================================================================================*/
PRINT '=== SECTION 3: male / female per database (code + name) ===';
SELECT 'omop_1 . Healthcare EHR' AS source_database, p.gender_concept_id AS gender_code,
       g.concept_name AS gender_name, COUNT(*) AS persons
FROM omop_1.dbo.PERSON p LEFT JOIN omop_1.dbo.CONCEPT g ON g.concept_id = p.gender_concept_id
GROUP BY p.gender_concept_id, g.concept_name
UNION ALL
SELECT 'omop_2 . Synthea', p.gender_concept_id, g.concept_name, COUNT(*)
FROM omop_2.dbo.PERSON p LEFT JOIN omop_2.dbo.CONCEPT g ON g.concept_id = p.gender_concept_id
GROUP BY p.gender_concept_id, g.concept_name
UNION ALL
SELECT 'omop_3 . Gov Health', p.gender_concept_id, g.concept_name, COUNT(*)
FROM omop_3.dbo.PERSON p LEFT JOIN omop_3.dbo.CONCEPT g ON g.concept_id = p.gender_concept_id
GROUP BY p.gender_concept_id, g.concept_name
ORDER BY source_database, persons DESC;
GO

/*============================================================================================
  SECTION 4 - MALE / FEMALE COMBINED across all three databases (code + name)
============================================================================================*/
PRINT '=== SECTION 4: male / female combined (all databases) ===';
SELECT gender_code, gender_name, SUM(persons) AS persons_all_databases
FROM (
   SELECT p.gender_concept_id gender_code, g.concept_name gender_name, COUNT(*) persons
   FROM omop_1.dbo.PERSON p LEFT JOIN omop_1.dbo.CONCEPT g ON g.concept_id=p.gender_concept_id
   GROUP BY p.gender_concept_id, g.concept_name
   UNION ALL
   SELECT p.gender_concept_id, g.concept_name, COUNT(*)
   FROM omop_2.dbo.PERSON p LEFT JOIN omop_2.dbo.CONCEPT g ON g.concept_id=p.gender_concept_id
   GROUP BY p.gender_concept_id, g.concept_name
   UNION ALL
   SELECT p.gender_concept_id, g.concept_name, COUNT(*)
   FROM omop_3.dbo.PERSON p LEFT JOIN omop_3.dbo.CONCEPT g ON g.concept_id=p.gender_concept_id
   GROUP BY p.gender_concept_id, g.concept_name
) t
GROUP BY gender_code, gender_name
ORDER BY persons_all_databases DESC;
GO

/*============================================================================================
  SECTION 5 - AGE SUMMARY  (age = current year - year_of_birth), per database
============================================================================================*/
PRINT '=== SECTION 5: age summary (min / avg / max) ===';
SELECT 'omop_1 . Healthcare EHR' AS source_database,
       MIN(YEAR(GETDATE())-year_of_birth) AS min_age,
       AVG(YEAR(GETDATE())-year_of_birth) AS avg_age,
       MAX(YEAR(GETDATE())-year_of_birth) AS max_age, COUNT(*) AS persons
FROM omop_1.dbo.PERSON WHERE year_of_birth IS NOT NULL
UNION ALL
SELECT 'omop_2 . Synthea', MIN(YEAR(GETDATE())-year_of_birth), AVG(YEAR(GETDATE())-year_of_birth),
       MAX(YEAR(GETDATE())-year_of_birth), COUNT(*) FROM omop_2.dbo.PERSON WHERE year_of_birth IS NOT NULL
UNION ALL
SELECT 'omop_3 . Gov Health', MIN(YEAR(GETDATE())-year_of_birth), AVG(YEAR(GETDATE())-year_of_birth),
       MAX(YEAR(GETDATE())-year_of_birth), COUNT(*) FROM omop_3.dbo.PERSON WHERE year_of_birth IS NOT NULL
ORDER BY source_database;
GO

/*============================================================================================
  SECTION 6 - AGE BANDS x GENDER  (code + name), per database
============================================================================================*/
PRINT '=== SECTION 6: age bands by gender ===';
;WITH ppl AS (
   SELECT 'omop_1 . Healthcare EHR' src, gender_concept_id gid, YEAR(GETDATE())-year_of_birth age FROM omop_1.dbo.PERSON
   UNION ALL SELECT 'omop_2 . Synthea', gender_concept_id, YEAR(GETDATE())-year_of_birth FROM omop_2.dbo.PERSON
   UNION ALL SELECT 'omop_3 . Gov Health', gender_concept_id, YEAR(GETDATE())-year_of_birth FROM omop_3.dbo.PERSON
)
SELECT src AS source_database,
       CASE WHEN age<18 THEN '00-17' WHEN age<30 THEN '18-29' WHEN age<45 THEN '30-44'
            WHEN age<65 THEN '45-64' WHEN age<80 THEN '65-79' ELSE '80+' END AS age_band,
       gid AS gender_code,
       CASE gid WHEN 8507 THEN 'MALE' WHEN 8532 THEN 'FEMALE' ELSE 'Unknown/0' END AS gender_name,
       COUNT(*) AS persons
FROM ppl WHERE age IS NOT NULL
GROUP BY src, CASE WHEN age<18 THEN '00-17' WHEN age<30 THEN '18-29' WHEN age<45 THEN '30-44'
            WHEN age<65 THEN '45-64' WHEN age<80 THEN '65-79' ELSE '80+' END, gid
ORDER BY source_database, age_band, gender_code;
GO

/*============================================================================================
  SECTION 7 - BIRTH-DECADE distribution per database
============================================================================================*/
PRINT '=== SECTION 7: birth decade distribution ===';
SELECT src AS source_database, birth_decade, COUNT(*) AS persons FROM (
   SELECT 'omop_1 . Healthcare EHR' src, (year_of_birth/10)*10 AS birth_decade FROM omop_1.dbo.PERSON
   UNION ALL SELECT 'omop_2 . Synthea', (year_of_birth/10)*10 FROM omop_2.dbo.PERSON
   UNION ALL SELECT 'omop_3 . Gov Health', (year_of_birth/10)*10 FROM omop_3.dbo.PERSON
) t
GROUP BY src, birth_decade
ORDER BY source_database, birth_decade;
GO

/*============================================================================================
  SECTION 8 - VISIT TYPE distribution (visit_concept_id code + name) per database
============================================================================================*/
PRINT '=== SECTION 8: visit types (code + name) ===';
SELECT 'omop_1 . Healthcare EHR' AS source_database, v.visit_concept_id AS visit_code,
       c.concept_name AS visit_name, COUNT(*) AS visits
FROM omop_1.dbo.VISIT_OCCURRENCE v LEFT JOIN omop_1.dbo.CONCEPT c ON c.concept_id=v.visit_concept_id
GROUP BY v.visit_concept_id, c.concept_name
UNION ALL
SELECT 'omop_2 . Synthea', v.visit_concept_id, c.concept_name, COUNT(*)
FROM omop_2.dbo.VISIT_OCCURRENCE v LEFT JOIN omop_2.dbo.CONCEPT c ON c.concept_id=v.visit_concept_id
GROUP BY v.visit_concept_id, c.concept_name
UNION ALL
SELECT 'omop_3 . Gov Health', v.visit_concept_id, c.concept_name, COUNT(*)
FROM omop_3.dbo.VISIT_OCCURRENCE v LEFT JOIN omop_3.dbo.CONCEPT c ON c.concept_id=v.visit_concept_id
GROUP BY v.visit_concept_id, c.concept_name
ORDER BY source_database, visits DESC;
GO

/*============================================================================================
  SECTION 9 - TOP 10 CONDITIONS per database (standard SNOMED code + name)
============================================================================================*/
PRINT '=== SECTION 9: top conditions per database ===';
SELECT * FROM (
  SELECT TOP 10 'omop_1 . Healthcare EHR' AS source_database, cc.concept_code AS snomed_code,
         cc.concept_name AS condition_name, COUNT(*) AS records
  FROM omop_1.dbo.CONDITION_OCCURRENCE co JOIN omop_1.dbo.CONCEPT cc ON cc.concept_id=co.condition_concept_id
  WHERE co.condition_concept_id<>0 GROUP BY cc.concept_code, cc.concept_name ORDER BY COUNT(*) DESC
) a
UNION ALL SELECT * FROM (
  SELECT TOP 10 'omop_2 . Synthea' AS source_database, cc.concept_code AS snomed_code, cc.concept_name AS condition_name, COUNT(*) AS records
  FROM omop_2.dbo.CONDITION_OCCURRENCE co JOIN omop_2.dbo.CONCEPT cc ON cc.concept_id=co.condition_concept_id
  WHERE co.condition_concept_id<>0 GROUP BY cc.concept_code, cc.concept_name ORDER BY COUNT(*) DESC
) b
UNION ALL SELECT * FROM (
  SELECT TOP 10 'omop_3 . Gov Health' AS source_database, cc.concept_code AS snomed_code, cc.concept_name AS condition_name, COUNT(*) AS records
  FROM omop_3.dbo.CONDITION_OCCURRENCE co JOIN omop_3.dbo.CONCEPT cc ON cc.concept_id=co.condition_concept_id
  WHERE co.condition_concept_id<>0 GROUP BY cc.concept_code, cc.concept_name ORDER BY COUNT(*) DESC
) c
ORDER BY source_database, records DESC;
GO

/*============================================================================================
  SECTION 10 - TOP 10 DRUGS per database (standard RxNorm code + name)
  (Gov Health has no DRUG_EXPOSURE -> it simply returns no rows here.)
============================================================================================*/
PRINT '=== SECTION 10: top drugs per database ===';
SELECT * FROM (
  SELECT TOP 10 'omop_1 . Healthcare EHR' AS source_database, dc.concept_code AS rxnorm_code,
         dc.concept_name AS drug_name, COUNT(*) AS records
  FROM omop_1.dbo.DRUG_EXPOSURE de JOIN omop_1.dbo.CONCEPT dc ON dc.concept_id=de.drug_concept_id
  WHERE de.drug_concept_id<>0 GROUP BY dc.concept_code, dc.concept_name ORDER BY COUNT(*) DESC
) a
UNION ALL SELECT * FROM (
  SELECT TOP 10 'omop_2 . Synthea' AS source_database, dc.concept_code AS rxnorm_code, dc.concept_name AS drug_name, COUNT(*) AS records
  FROM omop_2.dbo.DRUG_EXPOSURE de JOIN omop_2.dbo.CONCEPT dc ON dc.concept_id=de.drug_concept_id
  WHERE de.drug_concept_id<>0 GROUP BY dc.concept_code, dc.concept_name ORDER BY COUNT(*) DESC
) b
ORDER BY source_database, records DESC;
GO

/*============================================================================================
  SECTION 11 - MALE / FEMALE PARTICULAR DRUGS BY REGION
  Synthea carries a per-person location (state); the Healthcare EHR has none ('N/A'); the
  Gov Health registry is national-level ('Lithuania'). Drug + gender(code+name) + region.
============================================================================================*/
PRINT '=== SECTION 11: drugs by gender and region ===';
SELECT TOP 50 * FROM (
   /* Healthcare EHR - no region in source */
   SELECT 'omop_1 . Healthcare EHR' AS source_database, 'N/A (no location)' AS region,
          de.gender_code, de.gender_name, de.drug_name, COUNT(*) AS patients
   FROM (
      SELECT p.person_id, p.gender_concept_id gender_code,
             IIF(p.gender_concept_id=8507,'MALE',IIF(p.gender_concept_id=8532,'FEMALE','Unknown/0')) gender_name,
             dc.concept_name drug_name
      FROM omop_1.dbo.DRUG_EXPOSURE d
      JOIN omop_1.dbo.PERSON p ON p.person_id=d.person_id
      JOIN omop_1.dbo.CONCEPT dc ON dc.concept_id=d.drug_concept_id AND d.drug_concept_id<>0
   ) de GROUP BY de.gender_code, de.gender_name, de.drug_name
   UNION ALL
   /* Synthea - region = state */
   SELECT 'omop_2 . Synthea', COALESCE(loc.state,'(unknown)'),
          p.gender_concept_id, IIF(p.gender_concept_id=8507,'MALE',IIF(p.gender_concept_id=8532,'FEMALE','Unknown/0')),
          dc.concept_name, COUNT(DISTINCT d.person_id)
   FROM omop_2.dbo.DRUG_EXPOSURE d
   JOIN omop_2.dbo.PERSON p ON p.person_id=d.person_id
   LEFT JOIN omop_2.dbo.LOCATION loc ON loc.location_id=p.location_id
   JOIN omop_2.dbo.CONCEPT dc ON dc.concept_id=d.drug_concept_id AND d.drug_concept_id<>0
   GROUP BY loc.state, p.gender_concept_id, dc.concept_name
) r
ORDER BY patients DESC;
GO

/*============================================================================================
  SECTION 12 - CONDITIONS SHARED ACROSS ALL THREE DATABASES (joined on standard SNOMED)
  Only possible because every database maps to the same standard vocabulary.
============================================================================================*/
PRINT '=== SECTION 12: conditions present across databases ===';
;WITH a AS (SELECT cc.concept_name n, COUNT(DISTINCT co.person_id) p FROM omop_1.dbo.CONDITION_OCCURRENCE co
            JOIN omop_1.dbo.CONCEPT cc ON cc.concept_id=co.condition_concept_id WHERE co.condition_concept_id<>0 GROUP BY cc.concept_name),
      b AS (SELECT cc.concept_name n, COUNT(DISTINCT co.person_id) p FROM omop_2.dbo.CONDITION_OCCURRENCE co
            JOIN omop_2.dbo.CONCEPT cc ON cc.concept_id=co.condition_concept_id WHERE co.condition_concept_id<>0 GROUP BY cc.concept_name),
      c AS (SELECT cc.concept_name n, COUNT(DISTINCT co.person_id) p FROM omop_3.dbo.CONDITION_OCCURRENCE co
            JOIN omop_3.dbo.CONCEPT cc ON cc.concept_id=co.condition_concept_id WHERE co.condition_concept_id<>0 GROUP BY cc.concept_name)
SELECT COALESCE(a.n,b.n,c.n) AS condition_standard_name,
       a.p AS [omop_1 Healthcare], b.p AS [omop_2 Synthea], c.p AS [omop_3 GovHealth]
FROM a FULL OUTER JOIN b ON b.n=a.n FULL OUTER JOIN c ON c.n=COALESCE(a.n,b.n)
ORDER BY COALESCE(a.p,0)+COALESCE(b.p,0)+COALESCE(c.p,0) DESC;
GO

/*============================================================================================
  SECTION 13 - PROCEDURE distribution per database (code + name)
============================================================================================*/
PRINT '=== SECTION 13: procedures per database ===';
SELECT * FROM (
  SELECT TOP 10 'omop_2 . Synthea' AS source_database, pc.concept_code AS proc_code,
         pc.concept_name AS procedure_name, COUNT(*) AS records
  FROM omop_2.dbo.PROCEDURE_OCCURRENCE po JOIN omop_2.dbo.CONCEPT pc ON pc.concept_id=po.procedure_concept_id
  WHERE po.procedure_concept_id<>0 GROUP BY pc.concept_code, pc.concept_name ORDER BY COUNT(*) DESC
) a
UNION ALL SELECT * FROM (
  SELECT TOP 10 'omop_3 . Gov Health' AS source_database, pc.concept_code AS proc_code, pc.concept_name AS procedure_name, COUNT(*) AS records
  FROM omop_3.dbo.PROCEDURE_OCCURRENCE po JOIN omop_3.dbo.CONCEPT pc ON pc.concept_id=po.procedure_concept_id
  GROUP BY pc.concept_code, pc.concept_name ORDER BY COUNT(*) DESC
) b
ORDER BY source_database, records DESC;
GO

/*============================================================================================
  SECTION 14 - MEASUREMENTS (numeric, LOINC) - top measurements + average value (Synthea)
============================================================================================*/
PRINT '=== SECTION 14: measurement summary (Synthea) ===';
SELECT TOP 20 'omop_2 . Synthea' AS source_database, mc.concept_name AS measurement_name,
       COUNT(*) AS records, AVG(m.value_as_number) AS avg_value
FROM omop_2.dbo.MEASUREMENT m JOIN omop_2.dbo.CONCEPT mc ON mc.concept_id=m.measurement_concept_id
WHERE m.measurement_concept_id<>0 AND m.value_as_number IS NOT NULL
GROUP BY mc.concept_name ORDER BY COUNT(*) DESC;
GO

/*============================================================================================
  SECTION 15 - MORTALITY: deaths and average age at death, per database
============================================================================================*/
PRINT '=== SECTION 15: deaths and age at death ===';
SELECT 'omop_1 . Healthcare EHR' AS source_database, COUNT(*) AS deaths,
       AVG(YEAR(d.death_date)-p.year_of_birth) AS avg_age_at_death
FROM omop_1.dbo.DEATH d JOIN omop_1.dbo.PERSON p ON p.person_id=d.person_id
UNION ALL
SELECT 'omop_2 . Synthea', COUNT(*), AVG(YEAR(d.death_date)-p.year_of_birth)
FROM omop_2.dbo.DEATH d JOIN omop_2.dbo.PERSON p ON p.person_id=d.person_id
UNION ALL
SELECT 'omop_3 . Gov Health', COUNT(*), AVG(YEAR(d.death_date)-p.year_of_birth)
FROM omop_3.dbo.DEATH d JOIN omop_3.dbo.PERSON p ON p.person_id=d.person_id
ORDER BY source_database;
GO

/*============================================================================================
  SECTION 16 - OBSERVATION-PERIOD coverage: average span in days, per database
============================================================================================*/
PRINT '=== SECTION 16: observation-period span ===';
SELECT 'omop_1 . Healthcare EHR' AS source_database, COUNT(*) AS periods,
       AVG(DATEDIFF(DAY, observation_period_start_date, observation_period_end_date)) AS avg_days
FROM omop_1.dbo.OBSERVATION_PERIOD
UNION ALL
SELECT 'omop_2 . Synthea', COUNT(*), AVG(DATEDIFF(DAY, observation_period_start_date, observation_period_end_date))
FROM omop_2.dbo.OBSERVATION_PERIOD
UNION ALL
SELECT 'omop_3 . Gov Health', COUNT(*), AVG(DATEDIFF(DAY, observation_period_start_date, observation_period_end_date))
FROM omop_3.dbo.OBSERVATION_PERIOD
ORDER BY source_database;
GO

/*============================================================================================
  SECTION 17 - MAPPING COVERAGE (data-quality flavour): % of records mapped to a standard
  concept (concept_id <> 0) by domain, per database. 1.0 = every record mapped.
============================================================================================*/
PRINT '=== SECTION 17: standard-concept mapping coverage ===';
SELECT src AS source_database, domain,
       mapped, total,
       CAST(IIF(total=0,0,1.0*mapped/total) AS decimal(5,3)) AS mapped_rate
FROM (
  SELECT 'omop_1 . Healthcare EHR' src,'Gender' domain, SUM(IIF(gender_concept_id<>0,1,0)) mapped, COUNT(*) total FROM omop_1.dbo.PERSON
  UNION ALL SELECT 'omop_1 . Healthcare EHR','Condition', SUM(IIF(condition_concept_id<>0,1,0)), COUNT(*) FROM omop_1.dbo.CONDITION_OCCURRENCE
  UNION ALL SELECT 'omop_1 . Healthcare EHR','Drug', SUM(IIF(drug_concept_id<>0,1,0)), COUNT(*) FROM omop_1.dbo.DRUG_EXPOSURE
  UNION ALL SELECT 'omop_2 . Synthea','Gender', SUM(IIF(gender_concept_id<>0,1,0)), COUNT(*) FROM omop_2.dbo.PERSON
  UNION ALL SELECT 'omop_2 . Synthea','Condition', SUM(IIF(condition_concept_id<>0,1,0)), COUNT(*) FROM omop_2.dbo.CONDITION_OCCURRENCE
  UNION ALL SELECT 'omop_2 . Synthea','Drug', SUM(IIF(drug_concept_id<>0,1,0)), COUNT(*) FROM omop_2.dbo.DRUG_EXPOSURE
  UNION ALL SELECT 'omop_2 . Synthea','Procedure', SUM(IIF(procedure_concept_id<>0,1,0)), COUNT(*) FROM omop_2.dbo.PROCEDURE_OCCURRENCE
  UNION ALL SELECT 'omop_2 . Synthea','Measurement', SUM(IIF(measurement_concept_id<>0,1,0)), COUNT(*) FROM omop_2.dbo.MEASUREMENT
  UNION ALL SELECT 'omop_3 . Gov Health','Gender', SUM(IIF(gender_concept_id<>0,1,0)), COUNT(*) FROM omop_3.dbo.PERSON
  UNION ALL SELECT 'omop_3 . Gov Health','Condition', SUM(IIF(condition_concept_id<>0,1,0)), COUNT(*) FROM omop_3.dbo.CONDITION_OCCURRENCE
  UNION ALL SELECT 'omop_3 . Gov Health','Procedure', SUM(IIF(procedure_concept_id<>0,1,0)), COUNT(*) FROM omop_3.dbo.PROCEDURE_OCCURRENCE
) t
ORDER BY source_database, domain;
GO

/*============================================================================================
  SECTION 18 - HEALTH-SYSTEM tables: care-site, provider, location counts per database
============================================================================================*/
PRINT '=== SECTION 18: care-site / provider / location counts ===';
-- NOTE: omop_1 (Healthcare) was built WITHOUT the health-system tables (CARE_SITE / PROVIDER /
-- LOCATION). A static reference to a missing table fails to compile (Msg 208), so this section
-- is built dynamically with OBJECT_ID guards: a missing table is reported as -1 ("not present").
DECLARE @s18 nvarchar(max) = N'';
SELECT @s18 = STRING_AGG(
     'SELECT ''' + label + ''' AS source_database, '
   + CASE WHEN OBJECT_ID(db+'.dbo.CARE_SITE') IS NULL THEN '-1' ELSE '(SELECT COUNT(*) FROM '+db+'.dbo.CARE_SITE)' END + ' AS care_sites, '
   + CASE WHEN OBJECT_ID(db+'.dbo.PROVIDER')  IS NULL THEN '-1' ELSE '(SELECT COUNT(*) FROM '+db+'.dbo.PROVIDER)'  END + ' AS providers, '
   + CASE WHEN OBJECT_ID(db+'.dbo.LOCATION')  IS NULL THEN '-1' ELSE '(SELECT COUNT(*) FROM '+db+'.dbo.LOCATION)'  END + ' AS locations'
   , ' UNION ALL ')
FROM (VALUES ('omop_1 . Healthcare EHR','omop_1'),
             ('omop_2 . Synthea','omop_2'),
             ('omop_3 . Gov Health','omop_3')) v(label, db);
EXEC sys.sp_executesql @s18;
GO

/*============================================================================================
  SECTION 19 - TOP PATIENTS by number of recorded conditions, per database (code + name gender)
============================================================================================*/
PRINT '=== SECTION 19: most-documented patients ===';
SELECT * FROM (
   SELECT TOP 5 'omop_1 . Healthcare EHR' AS source_database, p.person_id, p.person_source_value AS patient,
          p.gender_concept_id AS gender_code, IIF(p.gender_concept_id=8507,'MALE',IIF(p.gender_concept_id=8532,'FEMALE','?')) AS gender_name,
          COUNT(*) AS conditions
   FROM omop_1.dbo.CONDITION_OCCURRENCE co JOIN omop_1.dbo.PERSON p ON p.person_id=co.person_id
   GROUP BY p.person_id,p.person_source_value,p.gender_concept_id ORDER BY COUNT(*) DESC
) a
UNION ALL SELECT * FROM (
   SELECT TOP 5 'omop_2 . Synthea' AS source_database, p.person_id, p.person_source_value AS patient,
          p.gender_concept_id AS gender_code, IIF(p.gender_concept_id=8507,'MALE',IIF(p.gender_concept_id=8532,'FEMALE','?')) AS gender_name, COUNT(*) AS conditions
   FROM omop_2.dbo.CONDITION_OCCURRENCE co JOIN omop_2.dbo.PERSON p ON p.person_id=co.person_id
   GROUP BY p.person_id,p.person_source_value,p.gender_concept_id ORDER BY COUNT(*) DESC
) b
UNION ALL SELECT * FROM (
   SELECT TOP 5 'omop_3 . Gov Health' AS source_database, p.person_id, p.person_source_value AS patient,
          p.gender_concept_id AS gender_code, IIF(p.gender_concept_id=8507,'MALE',IIF(p.gender_concept_id=8532,'FEMALE','?')) AS gender_name, COUNT(*) AS conditions
   FROM omop_3.dbo.CONDITION_OCCURRENCE co JOIN omop_3.dbo.PERSON p ON p.person_id=co.person_id
   GROUP BY p.person_id,p.person_source_value,p.gender_concept_id ORDER BY COUNT(*) DESC
) c
ORDER BY source_database, conditions DESC;
GO

/*============================================================================================
  SECTION 20 - GENDER x VISIT-TYPE cross-tab (code + name), per database
============================================================================================*/
PRINT '=== SECTION 20: gender x visit-type ===';
SELECT src AS source_database, gender_code, gender_name, visit_name, COUNT(*) AS visits FROM (
   SELECT 'omop_1 . Healthcare EHR' src, p.gender_concept_id gender_code,
          IIF(p.gender_concept_id=8507,'MALE',IIF(p.gender_concept_id=8532,'FEMALE','?')) gender_name, vc.concept_name visit_name
   FROM omop_1.dbo.VISIT_OCCURRENCE v JOIN omop_1.dbo.PERSON p ON p.person_id=v.person_id
   LEFT JOIN omop_1.dbo.CONCEPT vc ON vc.concept_id=v.visit_concept_id
   UNION ALL
   SELECT 'omop_2 . Synthea', p.gender_concept_id, IIF(p.gender_concept_id=8507,'MALE',IIF(p.gender_concept_id=8532,'FEMALE','?')), vc.concept_name
   FROM omop_2.dbo.VISIT_OCCURRENCE v JOIN omop_2.dbo.PERSON p ON p.person_id=v.person_id
   LEFT JOIN omop_2.dbo.CONCEPT vc ON vc.concept_id=v.visit_concept_id
   UNION ALL
   SELECT 'omop_3 . Gov Health', p.gender_concept_id, IIF(p.gender_concept_id=8507,'MALE',IIF(p.gender_concept_id=8532,'FEMALE','?')), vc.concept_name
   FROM omop_3.dbo.VISIT_OCCURRENCE v JOIN omop_3.dbo.PERSON p ON p.person_id=v.person_id
   LEFT JOIN omop_3.dbo.CONCEPT vc ON vc.concept_id=v.visit_concept_id
) t
GROUP BY src, gender_code, gender_name, visit_name
ORDER BY source_database, gender_code, visits DESC;
GO

/*============================================================================================
  SECTION 21 - GRAND UNIFIED SUMMARY: one row per database, key counts side by side
============================================================================================*/
PRINT '=== SECTION 21: grand unified summary ===';
SELECT 'omop_1 . Healthcare EHR' AS source_database,
       (SELECT COUNT(*) FROM omop_1.dbo.PERSON) AS persons,
       (SELECT SUM(IIF(gender_concept_id=8507,1,0)) FROM omop_1.dbo.PERSON) AS male_8507,
       (SELECT SUM(IIF(gender_concept_id=8532,1,0)) FROM omop_1.dbo.PERSON) AS female_8532,
       (SELECT COUNT(*) FROM omop_1.dbo.VISIT_OCCURRENCE) AS visits,
       (SELECT COUNT(*) FROM omop_1.dbo.CONDITION_OCCURRENCE) AS conditions,
       (SELECT COUNT(*) FROM omop_1.dbo.DRUG_EXPOSURE) AS drugs,
       (SELECT COUNT(*) FROM omop_1.dbo.DEATH) AS deaths
UNION ALL
SELECT 'omop_2 . Synthea',
       (SELECT COUNT(*) FROM omop_2.dbo.PERSON),
       (SELECT SUM(IIF(gender_concept_id=8507,1,0)) FROM omop_2.dbo.PERSON),
       (SELECT SUM(IIF(gender_concept_id=8532,1,0)) FROM omop_2.dbo.PERSON),
       (SELECT COUNT(*) FROM omop_2.dbo.VISIT_OCCURRENCE),
       (SELECT COUNT(*) FROM omop_2.dbo.CONDITION_OCCURRENCE),
       (SELECT COUNT(*) FROM omop_2.dbo.DRUG_EXPOSURE),
       (SELECT COUNT(*) FROM omop_2.dbo.DEATH)
UNION ALL
SELECT 'omop_3 . Gov Health',
       (SELECT COUNT(*) FROM omop_3.dbo.PERSON),
       (SELECT SUM(IIF(gender_concept_id=8507,1,0)) FROM omop_3.dbo.PERSON),
       (SELECT SUM(IIF(gender_concept_id=8532,1,0)) FROM omop_3.dbo.PERSON),
       (SELECT COUNT(*) FROM omop_3.dbo.VISIT_OCCURRENCE),
       (SELECT COUNT(*) FROM omop_3.dbo.CONDITION_OCCURRENCE),
       (SELECT COUNT(*) FROM omop_3.dbo.DRUG_EXPOSURE),
       (SELECT COUNT(*) FROM omop_3.dbo.DEATH)
ORDER BY source_database;
GO

PRINT '================  COMBINED OUTPUT COMPLETE  -  omop_1 + omop_2 + omop_3  ================';
GO
