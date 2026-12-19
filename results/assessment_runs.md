# 대면평가 실험과 실행 결과

[README의 심화 답안](../README.md#대면평가-심화-답안)에서 설명한 SQL과 실행 결과입니다. 표의 열 이름과 값은 SQLite에서 읽었습니다. 오류를 재현한 문장에는 SQLite 오류 코드를 함께 기록했습니다.

**실행 환경**  ·  Windows AMD64  ·  Python 3.14.5  ·  SQLite 3.50.4

| 확인할 내용 | 실행 기록 |
|---|---|
| 최근 주문 조회 | [샘플 24건의 실행 계획](#최근-주문의-인덱스-비교) · [주문 100만 건의 실행 계획과 시간](#주문-100만-건-실험) |
| 조회와 집계 | [평균의 분모](#평균-결제액의-분모) · [WHERE와 HAVING](#행-필터와-그룹-필터) · [조인과 NULL](#조인과-null) |
| 무결성과 변경 | [판매가 변경](#판매가-변경과-과거-매출) · [복합 키와 롤백](#복합-키-오류와-롤백) · [빈 주문과 결제 조건](#빈-주문과-결제-조건) |

## 재현 방법

실험은 두 개의 독립된 메모리 DB에서 진행했습니다. 아래 SQL에는 인덱스를 제거하거나 제약조건 위반을 일으키는 문장이 있습니다. 재현할 때도 빈 메모리 DB를 사용합니다.

1. **샘플 실험**은 [원본 DB](../cafe.sqlite3)를 읽기 전용으로 열어 메모리에 복사했습니다. 같은 데이터를 만들려면 [스키마](../01_schema.sql)와 [샘플](../02_sample_data.sql)을 순서대로 실행합니다.
2. **[주문 100만 건 실험](#주문-100만-건-실험)**은 별도의 빈 DB에서 스키마만 만든 뒤 해당 절의 합성 데이터를 넣습니다.
3. 실행 계획을 확인한 뒤 같은 문장에서 `EXPLAIN QUERY PLAN`을 빼고 실행하면 바로 아래 결과가 나옵니다. 중복 키 오류를 재현할 때는 오류 이후의 조회와 롤백까지 같은 연결에서 진행합니다.

## 최근 주문의 인덱스 비교

주문 24건에서 [Q04](Q04.txt)의 SELECT를 그대로 실행했습니다. 트랜잭션 안에서 대상 인덱스만 잠시 제거한 뒤 원래 정의로 다시 만들었습니다.

```sql
PRAGMA foreign_keys = ON;
```

```sql
PRAGMA foreign_keys;
```

| `foreign_keys` |
|---|
| 1 |

```sql
BEGIN;
```

```sql
DROP INDEX idx_order_customer_recent;
```

### 인덱스 적용 전

```sql
EXPLAIN QUERY PLAN
SELECT order_id, ordered_at, status
FROM cafe_order
WHERE customer_id = 1
ORDER BY ordered_at DESC, order_id DESC
LIMIT 3;
```

| `id` | `parent` | `notused` | `detail` |
|---|---|---|---|
| 4 | 0 | 216 | SCAN cafe_order |
| 19 | 0 | 0 | USE TEMP B-TREE FOR ORDER BY |

같은 SELECT의 반환값

| `order_id` | `ordered_at` | `status` |
|---|---|---|
| 1022 | 2026-06-06 10:05:00 | PAID |
| 1019 | 2026-06-05 13:00:00 | PAID |
| 1013 | 2026-06-04 08:30:00 | PAID |

### 인덱스 적용 후

```sql
CREATE INDEX idx_order_customer_recent
    ON cafe_order (customer_id, ordered_at DESC, order_id DESC);
```

```sql
EXPLAIN QUERY PLAN
SELECT order_id, ordered_at, status
FROM cafe_order
WHERE customer_id = 1
ORDER BY ordered_at DESC, order_id DESC
LIMIT 3;
```

| `id` | `parent` | `notused` | `detail` |
|---|---|---|---|
| 5 | 0 | 62 | SEARCH cafe_order USING INDEX idx_order_customer_recent (customer_id=?) |

같은 SELECT의 반환값

| `order_id` | `ordered_at` | `status` |
|---|---|---|
| 1022 | 2026-06-06 10:05:00 | PAID |
| 1019 | 2026-06-05 13:00:00 | PAID |
| 1013 | 2026-06-04 08:30:00 | PAID |

```sql
ROLLBACK;
```

두 조건에서 세 주문의 번호, 시각, 상태가 모두 일치했습니다. 인덱스 적용 후에는 전체 스캔과 임시 정렬 단계가 사라졌습니다.

## 평균 결제액의 분모

고객 8번의 결제 금액으로 상세 한 행당 평균과 주문 한 건당 평균을 비교했습니다.

### 상세 행을 바로 평균 낸 경우

이 쿼리의 평균은 상세 행당 금액입니다. 영수증 한 장의 평균을 구하려는 목적에는 맞지 않습니다.

```sql
SELECT COUNT(*) AS detail_rows,
       SUM(_i.quantity * _i.unit_price_won) AS total_won,
       AVG(_i.quantity * _i.unit_price_won) AS avg_line_won
FROM cafe_order AS _o
JOIN order_item AS _i ON _i.order_id = _o.order_id
WHERE _o.customer_id = 8 AND _o.status = 'PAID';
```

| `detail_rows` | `total_won` | `avg_line_won` |
|---|---|---|
| 5 | 27800 | 5560.0 |

### 주문별 합계와 건당 평균

[Q11](Q11.txt)의 계산을 한 고객으로 좁혀 안쪽 쿼리와 최종 결과를 각각 확인했습니다.

```sql
SELECT _o.order_id, SUM(_i.quantity * _i.unit_price_won) AS total_won
FROM cafe_order AS _o
JOIN order_item AS _i ON _i.order_id = _o.order_id
WHERE _o.customer_id = 8 AND _o.status = 'PAID'
GROUP BY _o.order_id
ORDER BY _o.order_id;
```

| `order_id` | `total_won` |
|---|---|
| 1010 | 12900 |
| 1018 | 14900 |

```sql
SELECT COUNT(*) AS receipts, SUM(total_won) AS total_won, AVG(total_won) AS avg_order_won
FROM (
    SELECT _o.order_id, SUM(_i.quantity * _i.unit_price_won) AS total_won
    FROM cafe_order AS _o
    JOIN order_item AS _i ON _i.order_id = _o.order_id
    WHERE _o.customer_id = 8 AND _o.status = 'PAID'
    GROUP BY _o.order_id
) AS _receipt;
```

| `receipts` | `total_won` | `avg_order_won` |
|---|---|---|
| 2 | 27800 | 13900.0 |

## 행 필터와 그룹 필터

샘플에는 주문 24건이 있습니다. 각 단계의 행 수는 독립적인 조회로 확인했습니다. 실행 계획의 내부 처리 순서를 측정한 값은 아닙니다.

```sql
SELECT COUNT(*) AS all_orders,
       COUNT(CASE WHEN status = 'PAID' THEN 1 END) AS paid_orders,
       COUNT(DISTINCT CASE WHEN status = 'PAID' THEN customer_id END) AS paying_customers
FROM cafe_order;
```

| `all_orders` | `paid_orders` | `paying_customers` |
|---|---|---|
| 24 | 20 | 9 |

```sql
SELECT customer_id, COUNT(*) AS paid_orders
FROM cafe_order
WHERE status = 'PAID'
GROUP BY customer_id
HAVING COUNT(*) >= 2
ORDER BY paid_orders DESC, customer_id;
```

| `customer_id` | `paid_orders` |
|---|---|
| 1 | 5 |
| 2 | 3 |
| 3 | 2 |
| 4 | 2 |
| 5 | 2 |
| 7 | 2 |
| 8 | 2 |

```sql
SELECT customer_id, COUNT(*) AS paid_orders
FROM cafe_order
WHERE status = 'PAID'
GROUP BY customer_id
HAVING COUNT(*) >= 2
ORDER BY paid_orders DESC, customer_id
LIMIT 3;
```

| `customer_id` | `paid_orders` |
|---|---|
| 1 | 5 |
| 2 | 3 |
| 3 | 2 |

## 조인과 NULL

고객 10번에게는 취소 주문 한 건이 있고 11번과 12번은 주문이 없습니다. 두 쿼리에서 조인 방식만 변경했습니다.

```sql
SELECT _c.customer_id, COUNT(*) AS joined_rows, COUNT(_o.order_id) AS order_count
FROM customer AS _c
INNER JOIN cafe_order AS _o ON _o.customer_id = _c.customer_id
WHERE _c.customer_id IN (10, 11, 12)
GROUP BY _c.customer_id
ORDER BY _c.customer_id;
```

| `customer_id` | `joined_rows` | `order_count` |
|---|---|---|
| 10 | 1 | 1 |

```sql
SELECT _c.customer_id, COUNT(*) AS joined_rows, COUNT(_o.order_id) AS order_count
FROM customer AS _c
LEFT JOIN cafe_order AS _o ON _o.customer_id = _c.customer_id
WHERE _c.customer_id IN (10, 11, 12)
GROUP BY _c.customer_id
ORDER BY _c.customer_id;
```

| `customer_id` | `joined_rows` | `order_count` |
|---|---|---|
| 10 | 1 | 1 |
| 11 | 1 | 0 |
| 12 | 1 | 0 |

결제 완료 조건을 ON에 넣으면 세 고객이 모두 남고 결제 건수는 각각 0건입니다. 같은 조건을 WHERE에서 검사하면 세 고객 모두 사라집니다.

```sql
SELECT _c.customer_id, COUNT(*) AS joined_rows, COUNT(_o.order_id) AS order_count
FROM customer AS _c
LEFT JOIN cafe_order AS _o ON _o.customer_id = _c.customer_id AND _o.status = 'PAID'
WHERE _c.customer_id IN (10, 11, 12)
GROUP BY _c.customer_id
ORDER BY _c.customer_id;
```

| `customer_id` | `joined_rows` | `order_count` |
|---|---|---|
| 10 | 1 | 0 |
| 11 | 1 | 0 |
| 12 | 1 | 0 |

```sql
SELECT _c.customer_id, COUNT(*) AS joined_rows, COUNT(_o.order_id) AS order_count
FROM customer AS _c
LEFT JOIN cafe_order AS _o ON _o.customer_id = _c.customer_id
WHERE _o.status = 'PAID' AND _c.customer_id IN (10, 11, 12)
GROUP BY _c.customer_id
ORDER BY _c.customer_id;
```

| `customer_id` | `joined_rows` | `order_count` |
|---|---|---|

결과 0행

## 판매가 변경과 과거 매출

카페라떼의 현재 판매가를 4,800원에서 5,000원으로 변경하고 결제 완료 주문 전체를 두 가지 가격으로 다시 합산했습니다.

```sql
BEGIN;
```

```sql
SELECT SUM(_i.quantity * _i.unit_price_won) AS revenue_at_order_won,
       SUM(_i.quantity * _m.price_won) AS total_at_current_prices_won
FROM cafe_order AS _o
JOIN order_item AS _i ON _i.order_id = _o.order_id
JOIN menu_item AS _m ON _m.menu_id = _i.menu_id
WHERE _o.status = 'PAID';
```

| `revenue_at_order_won` | `total_at_current_prices_won` |
|---|---|
| 237000 | 238200 |

```sql
UPDATE menu_item SET price_won = price_won + 200 WHERE menu_id = 2 RETURNING name, price_won;
```

| `name` | `price_won` |
|---|---|
| 카페라떼 | 5000 |

```sql
SELECT SUM(_i.quantity * _i.unit_price_won) AS revenue_at_order_won,
       SUM(_i.quantity * _m.price_won) AS total_at_current_prices_won
FROM cafe_order AS _o
JOIN order_item AS _i ON _i.order_id = _o.order_id
JOIN menu_item AS _m ON _m.menu_id = _i.menu_id
WHERE _o.status = 'PAID';
```

| `revenue_at_order_won` | `total_at_current_prices_won` |
|---|---|
| 237000 | 239600 |

```sql
ROLLBACK;
```

```sql
SELECT price_won FROM menu_item WHERE menu_id = 2;
```

| `price_won` |
|---|
| 4800 |

판매된 카페라떼는 [7잔](Q10.txt)입니다. 현재가로 다시 계산한 합계만 7 × 200원만큼 늘었습니다.

## 복합 키 오류와 롤백

기존 1001번 주문에는 메뉴 2번이 이미 있습니다. 먼저 수량을 2에서 3으로 바꾼 뒤 똑같은 키를 한 번 더 입력했습니다.

```sql
SELECT quantity FROM order_item WHERE order_id = 1001 AND menu_id = 2;
```

| `quantity` |
|---|
| 2 |

```sql
BEGIN;
```

```sql
UPDATE order_item SET quantity = quantity + 1 WHERE order_id = 1001 AND menu_id = 2;
```

```sql
INSERT INTO order_item (order_id, menu_id, quantity, unit_price_won)
VALUES (1001, 2, 1, 4500);
```

```text
SQLITE_CONSTRAINT_PRIMARYKEY | UNIQUE constraint failed: order_item.order_id, order_item.menu_id
```

```sql
SELECT quantity FROM order_item WHERE order_id = 1001 AND menu_id = 2;
```

| `quantity` |
|---|
| 3 |

```sql
ROLLBACK;
```

```sql
SELECT quantity FROM order_item WHERE order_id = 1001 AND menu_id = 2;
```

| `quantity` |
|---|
| 2 |

SQLite의 기본 충돌 처리 방식에서 중복 INSERT는 실패했습니다. 같은 연결에서는 앞선 UPDATE의 수량 3이 보였고, 명시적으로 롤백하자 2로 복구됐습니다.

## 빈 주문과 결제 조건

외래 키 검사가 켜져 있어도 상세가 없는 주문을 바로 결제 완료로 입력할 수 있는지 확인했습니다. 이어서 결제 전환 시 품목 존재 여부를 검사하는 개선안을 같은 주문 번호로 시험했습니다.

```sql
BEGIN;
```

```sql
INSERT INTO cafe_order (order_id, customer_id, ordered_at, status)
VALUES (1999, 1, '2026-06-06 12:00:00', 'PAID');
```

```sql
SELECT _o.order_id, _o.status, COUNT(_i.menu_id) AS items
FROM cafe_order AS _o
LEFT JOIN order_item AS _i ON _i.order_id = _o.order_id
WHERE _o.order_id = 1999
GROUP BY _o.order_id, _o.status;
```

| `order_id` | `status` | `items` |
|---|---|---|
| 1999 | PAID | 0 |

```sql
PRAGMA foreign_key_check;
```

| `table` | `rowid` | `parent` | `fkid` |
|---|---|---|---|

결과 0행

```sql
ROLLBACK;
```

### 결제 전환 조건을 추가한 실험

이 조건은 실험한 UPDATE에만 적용합니다. 다른 경로에서 PAID를 직접 넣거나 결제 후 마지막 품목을 삭제하는 경우까지 DB가 막아 주지는 않습니다.

```sql
BEGIN;
```

```sql
INSERT INTO cafe_order (order_id, customer_id, ordered_at, status)
VALUES (1999, 1, '2026-06-06 12:00:00', 'PENDING');
```

```sql
UPDATE cafe_order
SET status = 'PAID'
WHERE order_id = 1999 AND status = 'PENDING'
  AND EXISTS (SELECT 1 FROM order_item WHERE order_id = cafe_order.order_id)
RETURNING order_id, status;
```

| `order_id` | `status` |
|---|---|

결과 0행

```sql
SELECT order_id, status FROM cafe_order WHERE order_id = 1999;
```

| `order_id` | `status` |
|---|---|
| 1999 | PENDING |

```sql
INSERT INTO order_item (order_id, menu_id, quantity, unit_price_won)
VALUES (1999, 1, 1, 3800);
```

```sql
UPDATE cafe_order
SET status = 'PAID'
WHERE order_id = 1999 AND status = 'PENDING'
  AND EXISTS (SELECT 1 FROM order_item WHERE order_id = cafe_order.order_id)
RETURNING order_id, status;
```

| `order_id` | `status` |
|---|---|
| 1999 | PAID |

```sql
ROLLBACK;
```

```sql
SELECT COUNT(*) AS remaining_test_orders FROM cafe_order WHERE order_id = 1999;
```

| `remaining_test_orders` |
|---|
| 0 |

```sql
PRAGMA integrity_check;
```

| `integrity_check` |
|---|
| ok |

모든 샘플 실험이 끝난 뒤 스키마와 데이터를 SQL로 덤프해 실행 전과 일치하는지 확인했습니다.

## 주문 100만 건 실험

새 `:memory:` 연결에서 [스키마](../01_schema.sql)만 실행했습니다. 아래 SQL은 이 빈 실험 DB 전용입니다. 고객 1,000명에게 각각 주문 1,000건을 배정했습니다. 모든 주문에는 같은 메뉴 한 개가 있고 주문 시각은 1분 간격입니다. Q04는 주문 테이블만 읽습니다.

```sql
DROP INDEX idx_order_customer_recent;
BEGIN;
WITH RECURSIVE _ids(n) AS (
    SELECT 1 UNION ALL SELECT n + 1 FROM _ids WHERE n < 1000
)
INSERT INTO customer (customer_id, name, email)
SELECT n, 'Customer ' || n, 'sample' || n || '@example.com' FROM _ids;

INSERT INTO menu_item (menu_id, name, category, price_won, is_available)
VALUES (1, '아메리카노', '커피', 3800, 1);

WITH RECURSIVE _batch(n) AS (
    SELECT 0 UNION ALL SELECT n + 1 FROM _batch WHERE n < 999
)
INSERT INTO cafe_order (order_id, customer_id, ordered_at, status)
SELECT _batch.n * 1000 + _c.customer_id, _c.customer_id,
       datetime('2025-01-01', '+' || (_batch.n * 1000 + _c.customer_id) || ' minutes'),
       'PAID'
FROM _batch CROSS JOIN customer AS _c;

INSERT INTO order_item (order_id, menu_id, quantity, unit_price_won)
SELECT order_id, 1, 1, 3800 FROM cafe_order;
COMMIT;
```

```sql
SELECT (SELECT COUNT(*) FROM customer) AS customers,
       COUNT(*) AS orders,
       SUM(CASE WHEN customer_id = 1 THEN 1 ELSE 0 END) AS customer_1_orders,
       (SELECT COUNT(*) FROM order_item) AS detail_rows
FROM cafe_order;
```

| `customers` | `orders` | `customer_1_orders` | `detail_rows` |
|---|---|---|---|
| 1000 | 1000000 | 1000 | 1000000 |

### 인덱스 적용 전

```sql
EXPLAIN QUERY PLAN
SELECT order_id, ordered_at, status
FROM cafe_order
WHERE customer_id = 1
ORDER BY ordered_at DESC, order_id DESC
LIMIT 3;
```

| `id` | `parent` | `notused` | `detail` |
|---|---|---|---|
| 4 | 0 | 216 | SCAN cafe_order |
| 19 | 0 | 0 | USE TEMP B-TREE FOR ORDER BY |

같은 SELECT의 반환값

| `order_id` | `ordered_at` | `status` |
|---|---|---|
| 999001 | 2026-11-25 18:01:00 | PAID |
| 998001 | 2026-11-25 01:21:00 | PAID |
| 997001 | 2026-11-24 08:41:00 | PAID |

### 인덱스 적용 후

```sql
CREATE INDEX idx_order_customer_recent
    ON cafe_order (customer_id, ordered_at DESC, order_id DESC);
```

```sql
EXPLAIN QUERY PLAN
SELECT order_id, ordered_at, status
FROM cafe_order
WHERE customer_id = 1
ORDER BY ordered_at DESC, order_id DESC
LIMIT 3;
```

| `id` | `parent` | `notused` | `detail` |
|---|---|---|---|
| 5 | 0 | 62 | SEARCH cafe_order USING INDEX idx_order_customer_recent (customer_id=?) |

같은 SELECT의 반환값

| `order_id` | `ordered_at` | `status` |
|---|---|---|
| 999001 | 2026-11-25 18:01:00 | PAID |
| 998001 | 2026-11-25 01:21:00 | PAID |
| 997001 | 2026-11-24 08:41:00 | PAID |

### 조회 시간

같은 메모리 DB에서 인덱스 생성 전과 후를 순서대로 측정했습니다. 각 조건에서 SELECT를 한 번 실행해 결과를 확인한 뒤 9회 측정했습니다. Python의 `time.perf_counter_ns()`로 `execute()` 시작부터 `fetchall()` 완료까지 잰 값을 밀리초로 변환했습니다. SQL 문 캐시는 끄고 데이터 준비, 인덱스 생성, 실행 계획 조회, 결과 출력은 측정에서 제외했습니다.

| 실행 | 인덱스 적용 전(ms) | 인덱스 적용 후(ms) |
|---|---:|---:|
| 1 | 33.513300 | 0.008500 |
| 2 | 24.470000 | 0.005500 |
| 3 | 27.503100 | 0.005200 |
| 4 | 39.170200 | 0.004900 |
| 5 | 37.097900 | 0.005100 |
| 6 | 33.754800 | 0.004900 |
| 7 | 30.052300 | 0.005000 |
| 8 | 34.390900 | 0.005200 |
| 9 | 24.136500 | 0.004900 |
| **중앙값** | **33.513300** | **0.005100** |

두 조건에서 9회 모두 같은 세 행을 반환했습니다. 합성 데이터의 분포와 메모리 환경에서 측정한 Q04 결과입니다. 실제 디스크 접근, 동시 쓰기, 전체 매출 집계의 성능은 이 수치로 추정할 수 없습니다.
