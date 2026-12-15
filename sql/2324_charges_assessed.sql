
-- 2324_charges_assessed
-- Charges, payments and aid posted to award year 2324 terms only (Summer 2023, Fall 2023, Spring 2024).
-- Used for the AA (annual amount) records. The TA records use charges_assessed.sql (all terms <= 202430).
 
SELECT tbraccd_pidm Pidm
       , tbbdetc_type_ind TypeInd
       , tbbdetc_dcat_code CatCode
       , tbraccd_detail_code DetailCode
       , CAST(CAST(tbraccd_amount AS NUMERIC) AS INTEGER) Amount
       , tbraccd_term_code TermId
FROM banner.tbraccd
LEFT JOIN banner.tbbdetc
     ON tbbdetc_detail_code = tbraccd.tbraccd_detail_code
WHERE tbraccd_term_code IN ('202340', '202420', '202430');
