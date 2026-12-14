-- запросы
-- 31
SELECT p.publication_name,
       COUNT(b.book_id) FILTER (WHERE d.deadlines_id IS NULL) AS available_copies
FROM Publication p
LEFT JOIN Book b
       ON b.publication_id = p.publition_id
      AND b.book_status = 'available'
LEFT JOIN Deadlines d
       ON d.book_id = b.book_id
      AND d.closed_issue IS NULL
GROUP BY p.publition_id, p.publication_name
ORDER BY available_copies, p.publication_name;

-- 32
SELECT r.last_name, r.first_name,
       p.publication_name,
       d.due_date,
       DATE '2026-12-14' - d.due_date AS days_overdue
FROM Deadlines d
JOIN Reader r      ON r.reader_id = d.reader_id
JOIN Book b        ON b.book_id = d.book_id
JOIN Publication p ON p.publition_id = b.publication_id
WHERE d.closed_issue IS NULL
  AND d.due_date < DATE '2026-12-14'
ORDER BY days_overdue DESC;

-- 33
SELECT p.publication_name, COUNT(*) AS issues
FROM Deadlines d
JOIN Book b        ON b.book_id = d.book_id
JOIN Publication p ON p.publition_id = b.publication_id
WHERE d.open_issuance >= DATE '2026-11-01'
  AND d.open_issuance <  DATE '2026-12-01'
GROUP BY p.publition_id, p.publication_name
ORDER BY issues DESC, p.publication_name
LIMIT 3;



-- триггеры
--т1
CREATE OR REPLACE FUNCTION check_one_open() RETURNS trigger AS $$
BEGIN
    IF NEW.closed_issue IS NULL AND EXISTS (
        SELECT 1 FROM Deadlines
        WHERE book_id = NEW.book_id
          AND closed_issue IS NULL
          AND deadlines_id IS DISTINCT FROM NEW.deadlines_id
    ) THEN
        RAISE EXCEPTION 'экземпляр % уже выдан и не возвращён', NEW.book_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER t1_one_open
BEFORE INSERT OR UPDATE ON Deadlines
FOR EACH ROW EXECUTE FUNCTION check_one_open();

-- т2
CREATE TABLE due_date_log (
    log_id       serial      PRIMARY KEY,
    deadlines_id int         NOT NULL REFERENCES Deadlines(deadlines_id) ON DELETE CASCADE,
    old_due_date date        NOT NULL,
    new_due_date date        NOT NULL,
    changed_at   timestamp   NOT NULL DEFAULT now(),
    changed_by   text        NOT NULL DEFAULT current_user
);

CREATE OR REPLACE FUNCTION log_due_date() RETURNS trigger AS $$
BEGIN
    IF OLD.due_date IS DISTINCT FROM NEW.due_date THEN
        INSERT INTO due_date_log (deadlines_id, old_due_date, new_due_date)
        VALUES (NEW.deadlines_id, OLD.due_date, NEW.due_date);
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER t2_due_date_log
BEFORE UPDATE ON Deadlines
FOR EACH ROW EXECUTE FUNCTION log_due_date();

-- процедурки
-- п1
CREATE OR REPLACE PROCEDURE issue_copy(p_reader int, p_book int, p_date date)
LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM Book
                   WHERE book_id = p_book AND book_status = 'available') THEN
        RAISE EXCEPTION 'экземпляр % не найден или недоступен', p_book;
    END IF;
    IF EXISTS (SELECT 1 FROM Deadlines
               WHERE book_id = p_book AND closed_issue IS NULL) THEN
        RAISE EXCEPTION 'экземпляр % уже на руках', p_book;
    END IF;

    INSERT INTO Deadlines (book_id, reader_id, open_issuance, due_date)
    VALUES (p_book, p_reader, p_date, p_date + 14);   -- 14 календарных дней
END;
$$;

--п2
CREATE OR REPLACE PROCEDURE return_copy(p_loan int, p_date date)
LANGUAGE plpgsql AS $$
DECLARE
    v_open   date;
    v_closed date;
BEGIN
    SELECT open_issuance, closed_issue INTO v_open, v_closed
    FROM Deadlines WHERE deadlines_id = p_loan;

    IF v_open IS NULL THEN
        RAISE EXCEPTION 'выдача % не найдена', p_loan;
    END IF;
    IF v_closed IS NOT NULL THEN
        RAISE EXCEPTION 'выдача % уже закрыта', p_loan;
    END IF;
    IF p_date < v_open THEN
        RAISE EXCEPTION 'дата возврата % раньше даты выдачи %', p_date, v_open;
    END IF;

    UPDATE Deadlines SET closed_issue = p_date WHERE deadlines_id = p_loan;
END;
$$;


-- роли 
CREATE ROLE admin;
CREATE ROLE librarian;
CREATE ROLE analyst;

-- Представления для аналитика (остатки и популярность, без читателей)
CREATE VIEW v_stock AS
SELECT p.publition_id, p.publication_name,
       COUNT(b.book_id) FILTER (WHERE d.deadlines_id IS NULL) AS available_copies
FROM Publication p
LEFT JOIN Book b
       ON b.publication_id = p.publition_id
      AND b.book_status = 'available'
LEFT JOIN Deadlines d
       ON d.book_id = b.book_id
      AND d.closed_issue IS NULL
GROUP BY p.publition_id, p.publication_name;

CREATE VIEW v_popularity AS
SELECT date_trunc('month', d.open_issuance)::date AS month,
       p.publication_name,
       COUNT(*) AS issues
FROM Deadlines d
JOIN Book b        ON b.book_id = d.book_id
JOIN Publication p ON p.publition_id = b.publication_id
GROUP BY 1, p.publition_id, p.publication_name;

GRANT SELECT ON v_stock, v_popularity TO analyst;

ALTER ROLE admin CREATEROLE CREATEDB;
GRANT USAGE, CREATE ON SCHEMA public TO admin;
GRANT ALL ON ALL TABLES IN SCHEMA public TO admin WITH GRANT OPTION;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO admin WITH GRANT OPTION;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO admin WITH GRANT OPTION;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO admin WITH GRANT OPTION;

REVOKE EXECUTE ON PROCEDURE issue_copy(int, int, date),
                               return_copy(int, date) FROM PUBLIC;

GRANT USAGE ON SCHEMA public TO librarian;
GRANT SELECT ON Publication, Author, Publication_Author, Book, Reader, Deadlines TO librarian;
GRANT INSERT, UPDATE ON Deadlines TO librarian;
GRANT USAGE, SELECT ON SEQUENCE deadlines_deadlines_id_seq TO librarian;
GRANT SELECT, INSERT ON due_date_log TO librarian;
GRANT USAGE, SELECT ON SEQUENCE due_date_log_log_id_seq TO librarian;
GRANT EXECUTE ON PROCEDURE issue_copy(int, int, date),
                               return_copy(int, date) TO librarian;

GRANT USAGE ON SCHEMA public TO analyst;
GRANT SELECT ON v_stock, v_popularity TO analyst;
