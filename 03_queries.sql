-- SQLite: enable foreign keys even when running this file in a new connection.
PRAGMA foreign_keys = ON;

-- Q01. List available items priced at 5,000 won or less, cheapest first.
SELECT menu_id, name, price_won
FROM menu_item
WHERE is_available = 1 AND price_won <= 5000
ORDER BY price_won, menu_id;

-- Q02. Find all latte items, including those currently unavailable.
SELECT name, category, price_won, is_available
FROM menu_item
WHERE name LIKE '%라떼%'
ORDER BY name, menu_id;

-- Q03. Find cancelled orders during June 2026, newest first.
SELECT order_id, customer_id, ordered_at
FROM cafe_order
WHERE status = 'CANCELLED'
  AND ordered_at >= '2026-06-01 00:00:00'
  AND ordered_at <  '2026-07-01 00:00:00'
ORDER BY ordered_at DESC, order_id DESC;

-- Q04. Get the three most recent orders for customer 1 using idx_order_customer_recent.
-- SQLite: LIMIT caps the result after ordering.
SELECT order_id, ordered_at, status
FROM cafe_order
WHERE customer_id = 1
ORDER BY ordered_at DESC, order_id DESC
LIMIT 3;

-- Q05. Show the customer behind each paid order on June 5.
SELECT _o.order_id, _c.name AS customer_name, _o.ordered_at
FROM cafe_order AS _o
INNER JOIN customer AS _c ON _c.customer_id = _o.customer_id
WHERE _o.status = 'PAID'
  AND _o.ordered_at >= '2026-06-05 00:00:00'
  AND _o.ordered_at <  '2026-06-06 00:00:00'
ORDER BY _o.ordered_at, _o.order_id;

-- Q06. Rebuild order 1001 at its original prices and show today's menu prices alongside.
SELECT _m.name AS menu_name, _i.quantity, _i.unit_price_won,
       _m.price_won AS current_price_won,
       _i.quantity * _i.unit_price_won AS line_total_won
FROM order_item AS _i
INNER JOIN menu_item AS _m ON _m.menu_id = _i.menu_id
WHERE _i.order_id = 1001
ORDER BY _i.menu_id;

-- Q07. Find customers with no orders of any status using a left join.
SELECT _c.customer_id, _c.name
FROM customer AS _c
LEFT JOIN cafe_order AS _o ON _o.customer_id = _c.customer_id
WHERE _o.order_id IS NULL
ORDER BY _c.customer_id;

-- Q08. List each pending order's customer, items and quantities in queue order.
SELECT _o.order_id, _c.name AS customer_name, _m.name AS menu_name, _i.quantity
FROM cafe_order AS _o
INNER JOIN customer AS _c ON _c.customer_id = _o.customer_id
INNER JOIN order_item AS _i ON _i.order_id = _o.order_id
INNER JOIN menu_item AS _m ON _m.menu_id = _i.menu_id
WHERE _o.status = 'PENDING'
ORDER BY _o.ordered_at, _o.order_id, _i.menu_id;

-- Q09. Measure daily revenue and distinct paid orders, counting each receipt once.
-- SQLite: date() extracts the local calendar day from the stored timestamp.
SELECT date(_o.ordered_at) AS sales_day, COUNT(DISTINCT _o.order_id) AS paid_orders,
       SUM(_i.quantity * _i.unit_price_won) AS revenue_won
FROM cafe_order AS _o
INNER JOIN order_item AS _i ON _i.order_id = _o.order_id
WHERE _o.status = 'PAID'
GROUP BY date(_o.ordered_at)
ORDER BY sales_day;

-- Q10. Rank the five best-selling items by paid units, breaking ties by menu ID.
-- SQLite: LIMIT returns the first five rows of the ranking.
SELECT _m.menu_id, _m.name, SUM(_i.quantity) AS units_sold
FROM menu_item AS _m
INNER JOIN order_item AS _i ON _i.menu_id = _m.menu_id
INNER JOIN cafe_order AS _o ON _o.order_id = _i.order_id
WHERE _o.status = 'PAID'
GROUP BY _m.menu_id, _m.name
ORDER BY units_sold DESC, _m.menu_id
LIMIT 5;

-- Q11. Average whole receipt totals for customers with at least two paid orders.
SELECT _c.customer_id, _c.name, COUNT(*) AS paid_orders,
       ROUND(AVG(_receipt.total_won), 2) AS avg_order_won
FROM customer AS _c
INNER JOIN (
    SELECT _o.customer_id, _o.order_id, SUM(_i.quantity * _i.unit_price_won) AS total_won
    FROM cafe_order AS _o
    INNER JOIN order_item AS _i ON _i.order_id = _o.order_id
    WHERE _o.status = 'PAID'
    GROUP BY _o.customer_id, _o.order_id
) AS _receipt ON _receipt.customer_id = _c.customer_id
GROUP BY _c.customer_id, _c.name
HAVING COUNT(*) >= 2
ORDER BY avg_order_won DESC, _c.customer_id;

-- Q12. Repeat Q07 with NOT EXISTS to compare both ways of finding customers without orders.
SELECT _c.customer_id, _c.name
FROM customer AS _c
WHERE NOT EXISTS (
    SELECT 1
    FROM cafe_order AS _o
    WHERE _o.customer_id = _c.customer_id
)
ORDER BY _c.customer_id;

-- Q13. Find available items priced above the average of all available items.
SELECT menu_id, name, price_won
FROM menu_item
WHERE is_available = 1
  AND price_won > (SELECT AVG(price_won) FROM menu_item WHERE is_available = 1)
ORDER BY price_won DESC, menu_id;

-- Run both writes in one transaction, then restore the original sample data.
BEGIN;

-- Q14. Raise the current latte price by 200 won without rewriting previous receipts.
-- SQLite: RETURNING reports the updated row.
UPDATE menu_item
SET price_won = price_won + 200
WHERE menu_id = 2
RETURNING menu_id, name, price_won;

-- Q15. Delete only the unavailable strawberry latte if no order references it.
-- SQLite: RETURNING reports the deleted row.
DELETE FROM menu_item
WHERE menu_id = 12 AND is_available = 0
  AND NOT EXISTS (SELECT 1 FROM order_item WHERE menu_id = menu_item.menu_id)
RETURNING menu_id, name, is_available;

ROLLBACK;
