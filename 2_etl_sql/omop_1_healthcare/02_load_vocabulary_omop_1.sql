/**********************************************************************************************
  FILE 05 — LOAD THE OHDSI VOCABULARY into the database
  --------------------------------------------------------------------------------------------
  Bulk-loads the Athena vocabulary tables into the OMOP database.

  LOAD ORDER MATTERS HERE: CONCEPT is loaded FIRST (moved up from its original position),
  because CONCEPT_RELATIONSHIP / CONCEPT_ANCESTOR / CONCEPT_SYNONYM / DRUG_STRENGTH each get
  filtered against it DURING import (see below) rather than being fully loaded and then having
  bad rows deleted afterwards - no point writing rows you already know you're going to remove.
**********************************************************************************************/

USE omop_1;
GO

-- =================================================================================================
-- BULK INSERT — simple lookup/reference tables, no filtering needed
-- =================================================================================================

BULK INSERT dbo.CONCEPT
FROM 'F:\OMOP\OMOP\vocabulary_download_v5_{7b7afcd6-4a23-45aa-8450-0bcfe1dd731a}_1763734386474\CONCEPT.csv'
WITH (
    FIRSTROW = 2,
    FIELDTERMINATOR = '\t',
    ROWTERMINATOR = '0x0a',
    TABLOCK,
    CODEPAGE = '65001'
);
GO


BULK INSERT dbo.CONCEPT_CPT4
FROM 'F:\OMOP\OMOP\vocabulary_download_v5_{7b7afcd6-4a23-45aa-8450-0bcfe1dd731a}_1763734386474\CONCEPT_CPT4.csv'
WITH (
    FIRSTROW = 2,
    FIELDTERMINATOR = '\t',
    ROWTERMINATOR = '0x0a',
    TABLOCK,
    CODEPAGE = '65001'
);
GO


BULK INSERT dbo.CONCEPT_CLASS
FROM 'F:\OMOP\OMOP\vocabulary_download_v5_{7b7afcd6-4a23-45aa-8450-0bcfe1dd731a}_1763734386474\CONCEPT_CLASS.csv'
WITH (
    FIRSTROW = 2,
    FIELDTERMINATOR = '\t',
    ROWTERMINATOR = '0x0a',
    TABLOCK,
    CODEPAGE = '65001'
);
GO


BULK INSERT dbo.VOCABULARY
FROM 'F:\OMOP\OMOP\vocabulary_download_v5_{7b7afcd6-4a23-45aa-8450-0bcfe1dd731a}_1763734386474\VOCABULARY.csv'
WITH (
    FIRSTROW = 2,
    FIELDTERMINATOR = '\t',
    ROWTERMINATOR = '0x0a',
    TABLOCK,
    CODEPAGE = '65001'
);
GO


BULK INSERT dbo.DOMAIN
FROM 'F:\OMOP\OMOP\vocabulary_download_v5_{7b7afcd6-4a23-45aa-8450-0bcfe1dd731a}_1763734386474\DOMAIN.csv'
WITH (
    FIRSTROW = 2,
    FIELDTERMINATOR = '\t',
    ROWTERMINATOR = '0x0a',
    TABLOCK,
    CODEPAGE = '65001'
);
GO


BULK INSERT dbo.RELATIONSHIP
FROM 'F:\OMOP\OMOP\vocabulary_download_v5_{7b7afcd6-4a23-45aa-8450-0bcfe1dd731a}_1763734386474\RELATIONSHIP.csv'
WITH (
    FIRSTROW = 2,
    FIELDTERMINATOR = '\t',
    ROWTERMINATOR = '0x0a',
    TABLOCK,
    CODEPAGE = '65001'
);
GO


-- =================================================================================================
-- BULK INSERT — tables filtered against CONCEPT during import
-- --------------------------------------------------------------------------------------------
-- The full Athena export contains a small number of rows in CONCEPT_RELATIONSHIP /
-- CONCEPT_ANCESTOR / CONCEPT_SYNONYM / DRUG_STRENGTH that reference a concept_id not present
-- in CONCEPT.csv (a known gap in some Athena bundles - certain deprecated/filtered concepts
-- keep residual rows in these exports). 07_constraints refuses to add the FOREIGN KEY
-- constraints while such rows exist, so each of these 4 tables is staged into a throwaway
-- table first, then only the rows that pass the FK check are copied into the real table -
-- the invalid rows are never written to the final table at all, instead of loading everything
-- and deleting the bad rows afterwards.
-- OPTION (MAXDOP 1): parallel execution plans on these very large tables have triggered a
-- CXSYNC_PORT thread-synchronization hang on this SQL Server build; forcing a serial plan
-- avoids it (see 07_indices_omop_1.sql for the same fix applied to CREATE INDEX).
-- =================================================================================================

IF OBJECT_ID('dbo.stg_concept_relationship') IS NOT NULL DROP TABLE dbo.stg_concept_relationship;
CREATE TABLE dbo.stg_concept_relationship (
    concept_id_1      INT      NOT NULL,
    concept_id_2      INT      NOT NULL,
    relationship_id   VARCHAR(20) NOT NULL,
    valid_start_date  DATE     NOT NULL,
    valid_end_date    DATE     NOT NULL,
    invalid_reason    VARCHAR(1) NULL
);
BULK INSERT dbo.stg_concept_relationship
FROM 'F:\OMOP\OMOP\vocabulary_download_v5_{7b7afcd6-4a23-45aa-8450-0bcfe1dd731a}_1763734386474\CONCEPT_RELATIONSHIP.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = '\t', ROWTERMINATOR = '0x0a', TABLOCK, CODEPAGE = '65001');
GO

INSERT INTO dbo.CONCEPT_RELATIONSHIP (concept_id_1, concept_id_2, relationship_id, valid_start_date, valid_end_date, invalid_reason)
SELECT s.concept_id_1, s.concept_id_2, s.relationship_id, s.valid_start_date, s.valid_end_date, s.invalid_reason
FROM dbo.stg_concept_relationship s
WHERE EXISTS (SELECT 1 FROM dbo.CONCEPT c WHERE c.concept_id = s.concept_id_1)
  AND EXISTS (SELECT 1 FROM dbo.CONCEPT c WHERE c.concept_id = s.concept_id_2)
OPTION (MAXDOP 1);
GO

DROP TABLE dbo.stg_concept_relationship;
GO


IF OBJECT_ID('dbo.stg_concept_ancestor') IS NOT NULL DROP TABLE dbo.stg_concept_ancestor;
CREATE TABLE dbo.stg_concept_ancestor (
    ancestor_concept_id       INT NOT NULL,
    descendant_concept_id     INT NOT NULL,
    min_levels_of_separation  INT NOT NULL,
    max_levels_of_separation  INT NOT NULL
);
BULK INSERT dbo.stg_concept_ancestor
FROM 'F:\OMOP\OMOP\vocabulary_download_v5_{7b7afcd6-4a23-45aa-8450-0bcfe1dd731a}_1763734386474\CONCEPT_ANCESTOR.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = '\t', ROWTERMINATOR = '0x0a', TABLOCK, CODEPAGE = '65001');
GO

INSERT INTO dbo.CONCEPT_ANCESTOR (ancestor_concept_id, descendant_concept_id, min_levels_of_separation, max_levels_of_separation)
SELECT s.ancestor_concept_id, s.descendant_concept_id, s.min_levels_of_separation, s.max_levels_of_separation
FROM dbo.stg_concept_ancestor s
WHERE EXISTS (SELECT 1 FROM dbo.CONCEPT c WHERE c.concept_id = s.ancestor_concept_id)
  AND EXISTS (SELECT 1 FROM dbo.CONCEPT c WHERE c.concept_id = s.descendant_concept_id)
OPTION (MAXDOP 1);
GO

DROP TABLE dbo.stg_concept_ancestor;
GO


IF OBJECT_ID('dbo.stg_concept_synonym') IS NOT NULL DROP TABLE dbo.stg_concept_synonym;
CREATE TABLE dbo.stg_concept_synonym (
    concept_id            INT NOT NULL,
    concept_synonym_name  VARCHAR(1000) NOT NULL,
    language_concept_id   INT NOT NULL
);
BULK INSERT dbo.stg_concept_synonym
FROM 'F:\OMOP\OMOP\vocabulary_download_v5_{7b7afcd6-4a23-45aa-8450-0bcfe1dd731a}_1763734386474\CONCEPT_SYNONYM.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = '\t', ROWTERMINATOR = '0x0a', TABLOCK, CODEPAGE = '65001');
GO

INSERT INTO dbo.CONCEPT_SYNONYM (concept_id, concept_synonym_name, language_concept_id)
SELECT s.concept_id, s.concept_synonym_name, s.language_concept_id
FROM dbo.stg_concept_synonym s
WHERE EXISTS (SELECT 1 FROM dbo.CONCEPT c WHERE c.concept_id = s.concept_id)
  AND EXISTS (SELECT 1 FROM dbo.CONCEPT c WHERE c.concept_id = s.language_concept_id)
OPTION (MAXDOP 1);
GO

DROP TABLE dbo.stg_concept_synonym;
GO


IF OBJECT_ID('dbo.stg_drug_strength') IS NOT NULL DROP TABLE dbo.stg_drug_strength;
CREATE TABLE dbo.stg_drug_strength (
    drug_concept_id              INT   NOT NULL,
    ingredient_concept_id        INT   NOT NULL,
    amount_value                 FLOAT NULL,
    amount_unit_concept_id       INT   NULL,
    numerator_value              FLOAT NULL,
    numerator_unit_concept_id    INT   NULL,
    denominator_value            FLOAT NULL,
    denominator_unit_concept_id  INT   NULL,
    box_size                     INT   NULL,
    valid_start_date             DATE  NOT NULL,
    valid_end_date               DATE  NOT NULL,
    invalid_reason                VARCHAR(1) NULL
);
BULK INSERT dbo.stg_drug_strength
FROM 'F:\OMOP\OMOP\vocabulary_download_v5_{7b7afcd6-4a23-45aa-8450-0bcfe1dd731a}_1763734386474\DRUG_STRENGTH.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = '\t', ROWTERMINATOR = '0x0a', TABLOCK, CODEPAGE = '65001');
GO

INSERT INTO dbo.DRUG_STRENGTH (drug_concept_id, ingredient_concept_id, amount_value, amount_unit_concept_id,
    numerator_value, numerator_unit_concept_id, denominator_value, denominator_unit_concept_id,
    box_size, valid_start_date, valid_end_date, invalid_reason)
SELECT s.drug_concept_id, s.ingredient_concept_id, s.amount_value, s.amount_unit_concept_id,
       s.numerator_value, s.numerator_unit_concept_id, s.denominator_value, s.denominator_unit_concept_id,
       s.box_size, s.valid_start_date, s.valid_end_date, s.invalid_reason
FROM dbo.stg_drug_strength s
WHERE EXISTS (SELECT 1 FROM dbo.CONCEPT c WHERE c.concept_id = s.drug_concept_id)
  AND EXISTS (SELECT 1 FROM dbo.CONCEPT c WHERE c.concept_id = s.ingredient_concept_id)
  AND (s.amount_unit_concept_id      IS NULL OR EXISTS (SELECT 1 FROM dbo.CONCEPT c WHERE c.concept_id = s.amount_unit_concept_id))
  AND (s.numerator_unit_concept_id   IS NULL OR EXISTS (SELECT 1 FROM dbo.CONCEPT c WHERE c.concept_id = s.numerator_unit_concept_id))
  AND (s.denominator_unit_concept_id IS NULL OR EXISTS (SELECT 1 FROM dbo.CONCEPT c WHERE c.concept_id = s.denominator_unit_concept_id))
OPTION (MAXDOP 1);
GO

DROP TABLE dbo.stg_drug_strength;
GO

PRINT 'Vocabulary loaded (CONCEPT_RELATIONSHIP / CONCEPT_ANCESTOR / CONCEPT_SYNONYM / DRUG_STRENGTH filtered against CONCEPT during import).';
GO

-- =================================================================================================
-- ROW COUNTS
-- =================================================================================================

PRINT 'Vocabulary loaded. Row counts:';

SELECT 'CONCEPT' AS TABLE_NAME, COUNT(*) AS ROW_COUNT
FROM dbo.CONCEPT

UNION ALL

SELECT 'CONCEPT_RELATIONSHIP', COUNT(*)
FROM dbo.CONCEPT_RELATIONSHIP

UNION ALL

SELECT 'CONCEPT_ANCESTOR', COUNT(*)
FROM dbo.CONCEPT_ANCESTOR

UNION ALL

SELECT 'CONCEPT_SYNONYM', COUNT(*)
FROM dbo.CONCEPT_SYNONYM

UNION ALL

SELECT 'CONCEPT_CLASS', COUNT(*)
FROM dbo.CONCEPT_CLASS

UNION ALL

SELECT 'CONCEPT_CPT4', COUNT(*)
FROM dbo.CONCEPT_CPT4

UNION ALL

SELECT 'DRUG_STRENGTH', COUNT(*)
FROM dbo.DRUG_STRENGTH

UNION ALL

SELECT 'VOCABULARY', COUNT(*)
FROM dbo.VOCABULARY

UNION ALL

SELECT 'DOMAIN', COUNT(*)
FROM dbo.DOMAIN

UNION ALL

SELECT 'RELATIONSHIP', COUNT(*)
FROM dbo.RELATIONSHIP;
GO
