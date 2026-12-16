-- charges_assessed
-- All account activity through the end of the 2022-23 aid year (summer 202330).
-- TA fields cover the student's ENTIRE enrollment in the program, so earlier
-- terms are needed; the R code limits each student to their program window.
-- Amounts keep cents; totals are rounded in R.
SELECT tbraccd_pidm                       AS Pidm
     , tbbdetc_type_ind                   AS TypeInd
     , tbbdetc_dcat_code                  AS CatCode
     , tbraccd_detail_code                AS DetailCode
     , CAST(tbraccd_amount AS NUMERIC)    AS Amount
     , tbraccd_term_code                  AS TermId
FROM   banner.tbraccd
LEFT   JOIN banner.tbbdetc
       ON tbbdetc_detail_code = tbraccd.tbraccd_detail_code
WHERE  tbraccd_term_code IN ('202340', '202420', '202430');
