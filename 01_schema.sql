-- SQLite: enable foreign key enforcement on this connection before BEGIN.
PRAGMA foreign_keys = ON;

BEGIN;

-- SQLite: STRICT enforces the declared storage types (3.37 or later).
CREATE TABLE customer (
    customer_id INTEGER PRIMARY KEY,
    name        TEXT NOT NULL CHECK (length(trim(name)) > 0),
    email       TEXT NOT NULL UNIQUE
) STRICT;

CREATE TABLE menu_item (
    menu_id      INTEGER PRIMARY KEY,
    name         TEXT NOT NULL UNIQUE,
    category     TEXT NOT NULL,
    price_won    INTEGER NOT NULL CHECK (price_won > 0),
    is_available INTEGER NOT NULL CHECK (is_available IN (0, 1))
) STRICT;

CREATE TABLE cafe_order (
    order_id    INTEGER PRIMARY KEY,
    customer_id INTEGER NOT NULL REFERENCES customer(customer_id),
    -- SQLite: datetime() validates the local timestamp in YYYY-MM-DD HH:MM:SS format.
    ordered_at  TEXT NOT NULL CHECK (datetime(ordered_at) IS ordered_at),
    status      TEXT NOT NULL CHECK (status IN ('PENDING', 'PAID', 'CANCELLED'))
) STRICT;

-- Q04: the leading customer key and descending time let the latest three orders be read without sorting.
CREATE INDEX idx_order_customer_recent
    ON cafe_order (customer_id, ordered_at DESC, order_id DESC);

CREATE TABLE order_item (
    order_id       INTEGER NOT NULL REFERENCES cafe_order(order_id),
    menu_id        INTEGER NOT NULL REFERENCES menu_item(menu_id),
    quantity       INTEGER NOT NULL CHECK (quantity > 0),
    -- Keep the unit price at the time of ordering, independent of later menu changes.
    unit_price_won INTEGER NOT NULL CHECK (unit_price_won > 0),
    PRIMARY KEY (order_id, menu_id)
) STRICT;

COMMIT;
