-- withdrawal date and charges
WITH wdrl AS (
    SELECT w.sfrwdrl_pidm      AS pidm,
           w.sfrwdrl_term_code AS term_code,
           MAX(w.sfrwdrl_activity_date::date) AS wdrl_date
    FROM   banner.sfrwdrl w
               JOIN   banner.stvests e
                      ON  e.stvests_code = w.sfrwdrl_ests_code
    WHERE  w.sfrwdrl_term_code IN ('202430','202440','202520')
      AND    e.stvests_wd_ind = 'Y'
    GROUP  BY w.sfrwdrl_pidm, w.sfrwdrl_term_code
),
     cutoff AS (
         SELECT pidm,
                term_code,
                wdrl_date,
                wdrl_date + 45 AS cutoff_date
         FROM   wdrl
     )
SELECT sp.spriden_id AS student_id,
       x.pidm,
       x.term_code,
       x.wdrl_date,
       x.cutoff_date,
       GREATEST(
               COALESCE(SUM(CASE d.tbbdetc_type_ind
                                WHEN 'C' THEN a.tbraccd_amount::numeric
                                WHEN 'P' THEN -a.tbraccd_amount::numeric
                   END), 0),
               0) AS balance_at_cutoff
FROM   cutoff x
           LEFT   JOIN banner.tbraccd a
                       ON  a.tbraccd_pidm = x.pidm
                           AND a.tbraccd_entry_date::date <= x.cutoff_date
                           -- Choose one (see below):
                           -- AND a.tbraccd_term_code = x.term_code    -- that term's charges only
                           AND a.tbraccd_term_code <= x.term_code   -- running balance through that term
           LEFT   JOIN banner.tbbdetc d
                       ON  d.tbbdetc_detail_code = a.tbraccd_detail_code
           LEFT   JOIN banner.spriden sp
                       ON sp.spriden_pidm = x.pidm
                           AND nullif(sp.spriden_change_ind,'') IS NULL
GROUP  BY x.pidm, x.term_code, x.wdrl_date, x.cutoff_date, sp.spriden_id
ORDER  BY x.pidm, x.term_code;

--updated withdrawal
WITH wdrl AS (
    SELECT w.sfrwdrl_pidm      AS pidm,
           w.sfrwdrl_term_code AS term_code,
           MAX(w.sfrwdrl_activity_date::date) AS exit_date
    FROM   banner.sfrwdrl w
               JOIN   banner.stvests e
                      ON e.stvests_code = w.sfrwdrl_ests_code
    WHERE  w.sfrwdrl_term_code IN ('202230','202240','202320')
      AND  e.stvests_wd_ind = 'Y'
    GROUP  BY w.sfrwdrl_pidm, w.sfrwdrl_term_code
),
     compl AS (
         SELECT g.shrdgmr_pidm           AS pidm,
                g.shrdgmr_term_code_grad AS term_code,
                MAX(g.shrdgmr_grad_date::date) AS exit_date
         FROM   banner.shrdgmr g
         WHERE  g.shrdgmr_term_code_grad IN ('202230','202240','202320')
           AND  g.shrdgmr_degs_code = 'AW'          -- your awarded status code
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
       GREATEST(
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
                                    END), 0),
               0) AS balance_at_cutoff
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
GROUP  BY sp.spriden_id, x.pidm, x.term_code, x.exit_type, x.exit_date, x.cutoff_date
ORDER  BY x.pidm, x.term_code;
