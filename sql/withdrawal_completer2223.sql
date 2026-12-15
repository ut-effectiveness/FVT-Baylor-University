-- withdrawal_completer2223
-- One row per exit (complete withdrawal or completion) in the 2022-23 aid year
-- (202240, 202320, 202330), matched to the program (CIP code) the student was in
-- at exit, with institutional debt as of the FVT/GE cutoff:
--   withdrawals: sfrwdrl_activity_date + 45 days
--   completers:  graduation date
-- Program windows use the same logic as student_cip.sql.

WITH term_data AS (
    SELECT sgbstdn_pidm              AS pidm,
           stvmajr_cipc_code         AS cip_code,
           MIN(sgbstdn_term_code_eff) AS first_term_code
    FROM   banner.sgbstdn
    JOIN   banner.stvmajr
           ON stvmajr_code = sgbstdn_majr_code_1
    WHERE  stvmajr_cipc_code IS NOT NULL
      AND  stvmajr_cipc_code <> '999999'
    GROUP  BY sgbstdn_pidm, stvmajr_cipc_code
),
programs AS (
    SELECT pidm,
           cip_code,
           first_term_code,
           LEAD(first_term_code) OVER (PARTITION BY pidm ORDER BY first_term_code) AS derived_last_term_code
    FROM   term_data
),
wdrl AS (
    SELECT w.sfrwdrl_pidm                     AS pidm,
           w.sfrwdrl_term_code                AS term_code,
           MAX(w.sfrwdrl_activity_date::date) AS exit_date
    FROM   banner.sfrwdrl w
    JOIN   banner.stvests e
           ON e.stvests_code = w.sfrwdrl_ests_code
    WHERE  w.sfrwdrl_term_code IN ('202240','202320','202330')
      AND  e.stvests_wd_ind = 'Y'
    GROUP  BY w.sfrwdrl_pidm, w.sfrwdrl_term_code
),
compl AS (
    SELECT g.shrdgmr_pidm                  AS pidm,
           g.shrdgmr_term_code_grad        AS term_code,
           MAX(g.shrdgmr_grad_date::date)  AS exit_date
    FROM   banner.shrdgmr g
    WHERE  g.shrdgmr_term_code_grad IN ('202240','202320','202330')
      AND  g.shrdgmr_degs_code = 'AW'          -- confirm awarded status code
    GROUP  BY g.shrdgmr_pidm, g.shrdgmr_term_code_grad
),
exits AS (
    SELECT pidm, term_code, exit_date,
           exit_date + 45 AS cutoff_date,
           'WITHDRAWN'    AS exit_type
    FROM   wdrl
    UNION ALL
    SELECT pidm, term_code, exit_date,
           exit_date      AS cutoff_date,
           'COMPLETER'    AS exit_type
    FROM   compl
),
exit_program AS (
    -- Match each exit to the program whose window contains the exit term
    SELECT x.pidm,
           x.term_code,
           x.exit_type,
           x.exit_date,
           x.cutoff_date,
           p.cip_code,
           p.first_term_code
    FROM   exits x
    JOIN   programs p
           ON  p.pidm = x.pidm
           AND x.term_code >= p.first_term_code
           AND (p.derived_last_term_code IS NULL OR x.term_code < p.derived_last_term_code)
)
SELECT sp.spriden_id AS student_id,
       x.pidm,
       x.cip_code,
       x.first_term_code,
       x.term_code,
       x.exit_type,
       x.exit_date,
       x.cutoff_date,
       GREATEST(
           COALESCE(SUM(
               CASE
                   -- student payments: only count through the exit date
                   WHEN d.tbbdetc_type_ind = 'P'
                    AND d.tbbdetc_dcat_code IN ('ACH','CSH')
                    AND a.tbraccd_detail_code IN ('5951','5955','ACH','AIP','IIP','CASH',
                                                  'FDIX','HCAS','HCHK','PACH','TCC','TCHK')
                   THEN CASE WHEN a.tbraccd_entry_date::date > x.exit_date THEN 0
                             ELSE -a.tbraccd_amount::numeric
                        END
                   -- write-offs and collections: leave out
                   WHEN a.tbraccd_detail_code LIKE '5%' THEN 0
                   -- charges and charge adjustments through the cutoff
                   WHEN d.tbbdetc_type_ind = 'C'
                       THEN a.tbraccd_amount::numeric
                   -- aid and other credits (including R2T4 reversals) through the cutoff
                   WHEN d.tbbdetc_type_ind = 'P'
                       THEN -a.tbraccd_amount::numeric
               END), 0),
           0) AS balance_at_cutoff
FROM   exit_program x
LEFT   JOIN banner.tbraccd a
       ON  a.tbraccd_pidm = x.pidm
       AND a.tbraccd_entry_date::date <= x.cutoff_date
       AND a.tbraccd_term_code >= x.first_term_code   -- program terms only; remove to include balances from before the program
       AND a.tbraccd_term_code <= x.term_code
LEFT   JOIN banner.tbbdetc d
       ON  d.tbbdetc_detail_code = a.tbraccd_detail_code
LEFT   JOIN banner.spriden sp
       ON  sp.spriden_pidm = x.pidm
       AND NULLIF(sp.spriden_change_ind,'') IS NULL
GROUP  BY sp.spriden_id, x.pidm, x.cip_code, x.first_term_code,
          x.term_code, x.exit_type, x.exit_date, x.cutoff_date
ORDER  BY x.pidm, x.term_code;
