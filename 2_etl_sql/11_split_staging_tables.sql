/**********************************************************************************************
  FILE 04 — SPLIT SOURCE/STAGING DATA OUT OF THE CDM DATABASES        SQL Server / T-SQL
  --------------------------------------------------------------------------------------------
  Run this AFTER the ETL (folder 02) and AFTER keys/indices/constraints (folder 03) have
  completed successfully for all three databases: omop_1, omop_2, omop_3.

  WHAT IT DOES
      Creates three new databases:  source_1, source_2, source_3
      Copies every table that is NOT one of the 24 OMOP CDM + vocabulary tables out of each
      omop_1/omop_2/omop_3 database into the matching source_1/source_2/source_3 database,
      then drops those staging/source tables from the CDM database. After this runs, omop_1 / omop_2 /
      omop_3 contain ONLY the 24 OMOP CDM + vocabulary tables (directly comparable, and
      ready for the combined cross-database output in folder 06 and the RStudio data-quality
      tooling in folder 07).

  WHY THIS MATTERS
      DataQualityDashboard / Achilles / CdmOnboarding assume a "clean" CDM instance: only CDM +
      vocabulary tables in the CDM schema. Leaving staging tables (stg_*, s_*, map_*, etc.)
      inside the CDM database does not break those tools, but it is not the intended shape of
      a CDM database and can confuse row-count/table-presence checks. Splitting them out now
      avoids that entirely.

  CAUTION
      * SELECT ... INTO copies data and the IDENTITY property but NOT primary keys/indexes;
        that is fine for archived source/staging tables (they are not queried directly by any
        downstream tool).
      * Run ONCE. To re-run for a given database, drop its source_1/source_2/source_3 database first.
      * All six databases must be on the SAME SQL Server instance (three-part names).
**********************************************************************************************/

USE master;
GO

/*============================================================================================
  STEP 1 — CREATE THE THREE SOURCE-DATA DATABASES
============================================================================================*/
IF DB_ID('source_1') IS NULL CREATE DATABASE source_1;
IF DB_ID('source_2') IS NULL CREATE DATABASE source_2;
IF DB_ID('source_3') IS NULL CREATE DATABASE source_3;
GO

/*============================================================================================
  STEP 2 — MOVE SOURCE / STAGING / ETL-HELPER TABLES OUT OF EACH CDM DATABASE
  Keep-list = the 24 OMOP CDM + vocabulary tables built in folder 01. Anything not in the list
  is "source data" and is copied to source_1/source_2/source_3, then dropped from the CDM database.
============================================================================================*/

DECLARE @keepList TABLE (name sysname);
INSERT INTO @keepList (name) VALUES
   ('PERSON'),('OBSERVATION_PERIOD'),('VISIT_OCCURRENCE'),('CONDITION_OCCURRENCE'),
   ('DRUG_EXPOSURE'),('PROCEDURE_OCCURRENCE'),('DEVICE_EXPOSURE'),('MEASUREMENT'),
   ('OBSERVATION'),('DEATH'),('DRUG_ERA'),
   ('LOCATION'),('CARE_SITE'),('PROVIDER'),('CDM_SOURCE'),
   ('CONCEPT'),('CONCEPT_CPT4'),('VOCABULARY'),('DOMAIN'),('CONCEPT_CLASS'),('CONCEPT_RELATIONSHIP'),
   ('RELATIONSHIP'),('CONCEPT_SYNONYM'),('CONCEPT_ANCESTOR'),('DRUG_STRENGTH'),
   ('VISIT_DETAIL'),('NOTE'),('NOTE_NLP'),('SPECIMEN'),('FACT_RELATIONSHIP'),
   ('CONDITION_ERA'),('DOSE_ERA'),('PAYER_PLAN_PERIOD'),('COST'),('METADATA'),
   ('SOURCE_TO_CONCEPT_MAP'),('EPISODE'),('EPISODE_EVENT'),
   ('sysdiagrams'),('dtproperties');

------------------------------------------------------------------ omop_1 -> source_1
DECLARE @copy1 nvarchar(max) = N'', @drop1 nvarchar(max) = N'';

SELECT @copy1 = STRING_AGG(
         'SELECT * INTO source_1.dbo.' + QUOTENAME(name) +
         ' FROM omop_1.dbo.' + QUOTENAME(name) + ';', CHAR(13)+CHAR(10)),
       @drop1 = STRING_AGG('DROP TABLE dbo.' + QUOTENAME(name) + ';', CHAR(13)+CHAR(10))
FROM omop_1.sys.tables
WHERE schema_id = SCHEMA_ID('dbo') AND name NOT IN (SELECT name FROM @keepList);

IF @copy1 IS NOT NULL
BEGIN
    EXEC sys.sp_executesql @copy1;
    EXEC omop_1.sys.sp_executesql @drop1;
    PRINT 'Moved source tables: omop_1 -> source_1';
END
ELSE PRINT 'omop_1: no source tables to move.';
GO

------------------------------------------------------------------ omop_2 -> source_2
DECLARE @keepList TABLE (name sysname);
INSERT INTO @keepList (name) VALUES
   ('PERSON'),('OBSERVATION_PERIOD'),('VISIT_OCCURRENCE'),('CONDITION_OCCURRENCE'),
   ('DRUG_EXPOSURE'),('PROCEDURE_OCCURRENCE'),('DEVICE_EXPOSURE'),('MEASUREMENT'),
   ('OBSERVATION'),('DEATH'),('DRUG_ERA'),
   ('LOCATION'),('CARE_SITE'),('PROVIDER'),('CDM_SOURCE'),
   ('CONCEPT'),('CONCEPT_CPT4'),('VOCABULARY'),('DOMAIN'),('CONCEPT_CLASS'),('CONCEPT_RELATIONSHIP'),
   ('RELATIONSHIP'),('CONCEPT_SYNONYM'),('CONCEPT_ANCESTOR'),('DRUG_STRENGTH'),
   ('VISIT_DETAIL'),('NOTE'),('NOTE_NLP'),('SPECIMEN'),('FACT_RELATIONSHIP'),
   ('CONDITION_ERA'),('DOSE_ERA'),('PAYER_PLAN_PERIOD'),('COST'),('METADATA'),
   ('SOURCE_TO_CONCEPT_MAP'),('EPISODE'),('EPISODE_EVENT'),
   ('sysdiagrams'),('dtproperties');

DECLARE @copy2 nvarchar(max) = N'', @drop2 nvarchar(max) = N'';

SELECT @copy2 = STRING_AGG(
         'SELECT * INTO source_2.dbo.' + QUOTENAME(name) +
         ' FROM omop_2.dbo.' + QUOTENAME(name) + ';', CHAR(13)+CHAR(10)),
       @drop2 = STRING_AGG('DROP TABLE dbo.' + QUOTENAME(name) + ';', CHAR(13)+CHAR(10))
FROM omop_2.sys.tables
WHERE schema_id = SCHEMA_ID('dbo') AND name NOT IN (SELECT name FROM @keepList);

IF @copy2 IS NOT NULL
BEGIN
    EXEC sys.sp_executesql @copy2;
    EXEC omop_2.sys.sp_executesql @drop2;
    PRINT 'Moved source tables: omop_2 -> source_2';
END
ELSE PRINT 'omop_2: no source tables to move.';
GO

------------------------------------------------------------------ omop_3 -> source_3
DECLARE @keepList TABLE (name sysname);
INSERT INTO @keepList (name) VALUES
   ('PERSON'),('OBSERVATION_PERIOD'),('VISIT_OCCURRENCE'),('CONDITION_OCCURRENCE'),
   ('DRUG_EXPOSURE'),('PROCEDURE_OCCURRENCE'),('DEVICE_EXPOSURE'),('MEASUREMENT'),
   ('OBSERVATION'),('DEATH'),('DRUG_ERA'),
   ('LOCATION'),('CARE_SITE'),('PROVIDER'),('CDM_SOURCE'),
   ('CONCEPT'),('CONCEPT_CPT4'),('VOCABULARY'),('DOMAIN'),('CONCEPT_CLASS'),('CONCEPT_RELATIONSHIP'),
   ('RELATIONSHIP'),('CONCEPT_SYNONYM'),('CONCEPT_ANCESTOR'),('DRUG_STRENGTH'),
   ('VISIT_DETAIL'),('NOTE'),('NOTE_NLP'),('SPECIMEN'),('FACT_RELATIONSHIP'),
   ('CONDITION_ERA'),('DOSE_ERA'),('PAYER_PLAN_PERIOD'),('COST'),('METADATA'),
   ('SOURCE_TO_CONCEPT_MAP'),('EPISODE'),('EPISODE_EVENT'),
   ('sysdiagrams'),('dtproperties');

DECLARE @copy3 nvarchar(max) = N'', @drop3 nvarchar(max) = N'';

SELECT @copy3 = STRING_AGG(
         'SELECT * INTO source_3.dbo.' + QUOTENAME(name) +
         ' FROM omop_3.dbo.' + QUOTENAME(name) + ';', CHAR(13)+CHAR(10)),
       @drop3 = STRING_AGG('DROP TABLE dbo.' + QUOTENAME(name) + ';', CHAR(13)+CHAR(10))
FROM omop_3.sys.tables
WHERE schema_id = SCHEMA_ID('dbo') AND name NOT IN (SELECT name FROM @keepList);

IF @copy3 IS NOT NULL
BEGIN
    EXEC sys.sp_executesql @copy3;
    EXEC omop_3.sys.sp_executesql @drop3;
    PRINT 'Moved source tables: omop_3 -> source_3';
END
ELSE PRINT 'omop_3: no source tables to move.';
GO

/*============================================================================================
  STEP 3 — VERIFY: what now lives in each database
============================================================================================*/
PRINT '--- omop_1 (CDM + vocab only) ---';
SELECT name FROM omop_1.sys.tables ORDER BY name;
PRINT '--- source_1 (raw healthcare source) ---';
SELECT name FROM source_1.sys.tables ORDER BY name;

PRINT '--- omop_2 (CDM + vocab only) ---';
SELECT name FROM omop_2.sys.tables ORDER BY name;
PRINT '--- source_2 (raw Synthea source) ---';
SELECT name FROM source_2.sys.tables ORDER BY name;

PRINT '--- omop_3 (CDM + vocab only) ---';
SELECT name FROM omop_3.sys.tables ORDER BY name;
PRINT '--- source_3 (raw gov health source) ---';
SELECT name FROM source_3.sys.tables ORDER BY name;
GO

PRINT '================  SPLIT COMPLETE  ================';
PRINT 'CDM analytics: omop_1 , omop_2 , omop_3';
PRINT 'Raw source archives: source_1 , source_2 , source_3';
GO
