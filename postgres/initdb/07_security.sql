-- ============================================================
-- 07_security.sql: roles, GRANT / REVOKE, row-level security
-- Safe to re-run (roles created only if missing, policies recreated).
-- ============================================================

-- ---------- 1. Group roles (no login) ----------
DO $$
DECLARE r text;
BEGIN
    FOREACH r IN ARRAY ARRAY['app_read', 'app_write', 'lib_admin', 'member_portal'] LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN
            EXECUTE format('CREATE ROLE %I NOLOGIN', r);
        END IF;
    END LOOP;
END $$;

-- Hierarchy: admin > librarian > reader. member_portal is separate on purpose.
GRANT app_read  TO app_write;
GRANT app_write TO lib_admin;

-- ---------- 2. Demo login users (password = user name, demo only) ----------
DO $$
DECLARE u text;
BEGIN
    FOREACH u IN ARRAY ARRAY['reader_demo', 'librarian_demo', 'admin_demo', 'member_demo'] LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = u) THEN
            EXECUTE format('CREATE ROLE %I LOGIN PASSWORD %L', u, u);
        END IF;
    END LOOP;
END $$;

GRANT app_read      TO reader_demo;
GRANT app_write     TO librarian_demo;
GRANT lib_admin     TO admin_demo;
GRANT member_portal TO member_demo;

-- ---------- 3. Remove the defaults (least privilege) ----------
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC;
REVOKE EXECUTE ON ALL PROCEDURES IN SCHEMA public FROM PUBLIC;   -- procedures are executable by everyone by default

GRANT CONNECT ON DATABASE advdb TO app_read, member_portal;
GRANT USAGE   ON SCHEMA public  TO app_read, member_portal;

-- ---------- 4. app_read: read everything ----------
GRANT SELECT ON ALL TABLES IN SCHEMA public TO app_read;
GRANT SELECT ON v_overdue_loans, mv_branch_monthly_stats TO app_read;

-- ---------- 5. app_write: day-to-day librarian work ----------
GRANT INSERT, UPDATE ON branch, category, author, title, title_author, copy, member TO app_write;
GRANT SELECT, INSERT, UPDATE, DELETE ON loan, fine, reservation TO app_write;
-- Loans and fines are history (accounting, audit): never deleted by staff
REVOKE DELETE ON loan, fine FROM app_write;
-- Audit tables are append-only: the triggers (running as the caller) need INSERT, nothing more
GRANT INSERT ON loan_audit, member_audit TO app_write;
-- serial / bigserial columns need the sequences
GRANT USAGE ON ALL SEQUENCES IN SCHEMA public TO app_write;
-- The controlled path for the critical operation
GRANT EXECUTE ON PROCEDURE sp_borrow_copy(int, int, bigint), sp_return_copy(bigint, numeric) TO app_write;

-- ---------- 6. lib_admin: everything ----------
GRANT ALL ON ALL TABLES    IN SCHEMA public TO lib_admin;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO lib_admin;
GRANT EXECUTE ON ALL PROCEDURES IN SCHEMA public TO lib_admin;

-- ---------- 7. member_portal: catalogue + own loans only ----------
GRANT SELECT ON branch, category, author, title, title_author, copy TO member_portal;
GRANT SELECT ON loan TO member_portal;     -- rows filtered by the RLS policy below

-- ---------- 8. Row-level security on loan ----------
ALTER TABLE loan ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS loan_staff_all  ON loan;
DROP POLICY IF EXISTS loan_member_own ON loan;

-- Staff see and modify every loan (privileges above still decide WHICH commands)
CREATE POLICY loan_staff_all ON loan
    FOR ALL
    TO app_read, app_write, lib_admin
    USING (true)
    WITH CHECK (true);

-- A member sees only their own loans. The application sets app.member_id after login.
-- current_setting(..., true) returns NULL instead of an error when the setting is missing;
-- nullif turns an empty string into NULL, so "no member set" means "no rows".
CREATE POLICY loan_member_own ON loan
    FOR SELECT
    TO member_portal
    USING (member_id = nullif(current_setting('app.member_id', true), '')::int);

-- ---------- 9. Views must respect RLS ----------
-- Without this, the view would run with the owner's rights (student bypasses RLS).
ALTER VIEW v_overdue_loans SET (security_invoker = true);
