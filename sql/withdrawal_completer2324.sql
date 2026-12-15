-- withdrawal_completer2324
-- Balance owed to the institution when a student left the program in award year 2324.
--   WITHDRAWN: balance 45 days after the withdrawal date
--   COMPLETER: balance as of the graduation date
-- Student payments only count through the exit date; write-offs/collections (detail codes 5%) are excluded.
-- One row per pidm / exit term / exit type / CHARGE TERM (charge_term_code).
-- The balance is split by the term each transaction posted to, so the R markdown can
-- keep only the terms inside each program's (CIP's) enrollment window and total them by CIP.
-- term_balance is NOT floored at 0 here; the floor is applied in R after summing by program.

WITH wdrl AS (
    SELECT w.sfrwdrl_pidm      AS pidm,
           w.sfrwdrl_term_code AS term_code,
           MAX(w.sfrwdrl_activity_date::date) AS exit_date
    FROM   banner.sfrwdrl w
               JOIN   banner.stvests e
                      ON e.stvests_code = w.sfrwdrl_ests_code
    WHERE  w.sfrwdrl_term_code IN ('202340','202420','202430')
      AND  e.stvests_wd_ind = 'Y'
    GROUP  BY w.sfrwdrl_pidm, w.sfrwdrl_term_code
),
     compl AS (
         SELECT g.shrdgmr_pidm           AS pidm,
                g.shrdgmr_term_code_grad AS term_code,
                MAX(g.shrdgmr_grad_date::date) AS exit_date
         FROM   banner.shrdgmr g
         WHERE  g.shrdgmr_term_code_grad IN ('202340','202420','202430')
           AND  g.shrdgmr_degs_code = 'AW'          -- awarded status code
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
     )
SELECT sp.spriden_id AS student_id,
       x.pidm,
       x.term_code,
       x.exit_type,
       x.exit_date,
       x.cutoff_date,
       a.tbraccd_term_code AS charge_term_code,
               COALESCE(SUM(
                                CASE
                                    -- student payments: only count through the exit date
                                    WHEN d.tbbdetc_type_ind = 'P'
                                        AND (d.tbbdetc_dcat_code IN ('ACH','CSH')
                                        AND a.tbraccd_detail_code IN ('5951','5955','ACH','AIP','IIP','CASH',
                                                                         'FDIX','HCAS','HCHK','PACH','TCC','TCHK'))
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
                                    END), 0) AS term_balance
FROM   exits x
           LEFT   JOIN banner.tbraccd a
                       ON  a.tbraccd_pidm = x.pidm
                           AND a.tbraccd_entry_date::date <= x.cutoff_date
                           AND a.tbraccd_term_code <= x.term_code
           LEFT   JOIN banner.tbbdetc d
                       ON  d.tbbdetc_detail_code = a.tbraccd_detail_code
           LEFT   JOIN banner.spriden sp
                       ON  sp.spriden_pidm = x.pidm
                           AND NULLIF(sp.spriden_change_ind,'') IS NULL
GROUP  BY sp.spriden_id, x.pidm, x.term_code, x.exit_type, x.exit_date, x.cutoff_date, a.tbraccd_term_code
ORDER  BY x.pidm, x.term_code, a.tbraccd_term_code;