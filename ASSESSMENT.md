# 6-1 대면평가 준비 노트

[실행 방법](README.md) · [관계도](ERD.png) · [스키마](01_schema.sql) · [쿼리 원본](03_queries.sql) · [실행 증거](results/checks.txt)

## 30초 소개

> 카페 영수증을 기준으로 고객, 메뉴, 주문, 주문 상세를 설계했습니다. 주문에는 고객과 시각, 상태를 저장하고 상세에는 메뉴별 수량과 주문 당시 단가를 저장합니다. 그래서 메뉴 가격을 바꿔도 과거 매출은 그대로입니다. 주문 24건 중 결제 완료 20건의 매출은 237,000원입니다. 주문과 상세를 조인하면 한 주문이 여러 행으로 펼쳐지므로 주문 건수는 주문 번호를 중복 없이 세고, 금액은 각 행의 수량과 당시 단가를 곱해 더했습니다.

## 3분 시연

PowerShell에서 저장소 폴더를 열고 아래 명령으로 접속한다. 이어지는 SQL은 같은 `sqlite>` 창에서 순서대로 실행한다.

```powershell
python -X utf8 -m sqlite3 .\cafe.sqlite3
```

### 1. 1001번 영수증으로 테이블 관계 설명하기

```sql
PRAGMA foreign_keys = ON;
PRAGMA foreign_keys;

SELECT _i.order_id, _m.name, _i.quantity, _i.unit_price_won,
       _m.price_won AS current_price_won,
       _i.quantity * _i.unit_price_won AS line_total_won
FROM order_item AS _i
INNER JOIN menu_item AS _m ON _m.menu_id = _i.menu_id
WHERE _i.order_id = 1001
ORDER BY _i.menu_id;
```

외래 키 설정값은 `1`이다. [Q06](results/Q06.txt)과 같은 영수증을 보고 **주문 1건, 상세 2행, 상품 3개**를 구분한다.

| 메뉴 | 수량 | 주문 당시 단가 | 현재 단가 | 결제액 |
|---|---:|---:|---:|---:|
| 카페라떼 | 2 | 4,500원 | 4,800원 | 9,000원 |
| 크루아상 | 1 | 3,900원 | 3,900원 | 3,900원 |

영수증 합계는 **12,900원**이다. 현재 가격을 적용하면 13,500원으로 600원이 더해진다. 이 차이가 두 테이블에 가격을 각각 저장한 이유다.

### 2. 같은 데이터를 왜 다르게 세는지 보여주기

```sql
SELECT COUNT(*) AS detail_rows,
       COUNT(DISTINCT _o.order_id) AS paid_orders,
       SUM(_i.quantity) AS units_sold,
       SUM(_i.quantity * _i.unit_price_won) AS revenue_won
FROM cafe_order AS _o
INNER JOIN order_item AS _i ON _i.order_id = _o.order_id
WHERE _o.status = 'PAID';
```

출력은 **`(41, 20, 55, 237000)`**이다. 결제 완료 주문 20건을 상세와 연결하면 41행이 되고, 상세 한 행에 같은 상품이 여러 개 들어갈 수 있어 판매 수량은 55개다. 이 결과를 주문 날짜별로 묶으면 [Q09](results/Q09.txt)의 일별 매출이 된다.

### 3. 요청을 바꿔서 즉석에서 풀기

**“주문이 없는 고객 대신 결제한 적 없는 고객을 찾으세요.”**

먼저 [Q07](results/Q07.txt)과 [Q12](results/Q12.txt)는 주문 자체가 없는 11번과 12번만 반환한다. Q12의 서브쿼리에 결제 상태 조건을 추가해 본다.

```sql
SELECT _c.customer_id, _c.name
FROM customer AS _c
WHERE NOT EXISTS (
    SELECT 1
    FROM cafe_order AS _o
    WHERE _o.customer_id = _c.customer_id
      AND _o.status = 'PAID'
)
ORDER BY _c.customer_id;
```

**10번 임수빈, 11번 배지안, 12번 신예린**이 나온다. 임수빈은 1007번 주문을 취소했으므로 이번 조건에 들어온다. `LEFT JOIN`으로 바꿔 풀 때는 결제 조건을 `ON`에 넣고 `WHERE _o.order_id IS NULL`을 유지한다. 결제 조건을 바깥 `WHERE`에 두면 주문이 없어 `NULL`로 남은 행도 사라진다.

### 4. 수정과 삭제를 시연하고 원상 복구하기

아래 블록을 `BEGIN`부터 마지막 조회까지 한 번에 실행한다. [Q14](results/Q14.txt)와 [Q15](results/Q15.txt)에서 변경된 행과 롤백 이후의 상태를 비교한다.

```sql
BEGIN;
UPDATE menu_item
SET price_won = price_won + 200
WHERE menu_id = 2
RETURNING menu_id, name, price_won;

DELETE FROM menu_item
WHERE menu_id = 12 AND is_available = 0
  AND NOT EXISTS (SELECT 1 FROM order_item WHERE menu_id = menu_item.menu_id)
RETURNING menu_id, name, is_available;

ROLLBACK;
SELECT menu_id, name, price_won
FROM menu_item
WHERE menu_id IN (2, 12)
ORDER BY menu_id;
```

수정 직후에는 카페라떼가 5,000원이고 삭제 결과에 딸기라떼가 나온다. 롤백 후에는 두 메뉴가 각각 4,800원과 5,900원으로 조회된다. `RETURNING`은 영향을 받은 행을 보여주고, `COMMIT`은 변경을 확정하며, `ROLLBACK`은 트랜잭션의 변경을 취소한다.

## 예상 질문과 답변

### 설계와 무결성

**엑셀 한 장에 주문 내역을 적을 때와 어떤 차이가 있나요?**

한 행에 주문과 상품 정보를 전부 적으면 같은 주문의 고객, 시각, 상태가 상품마다 반복된다. 이 DB에서는 주문 상태를 주문 한 행에서 관리하고, 상세는 주문 번호로 연결한다. DB가 외래 키를 검사하므로 존재하지 않는 주문에 품목을 추가하는 실수도 막을 수 있다.

**PK와 FK는 각각 무엇이고 1대다는 어디에 있나요?**

기본 키(PK)는 행을 고유하게 식별한다. 외래 키(FK)는 다른 테이블의 키를 참조해 관계를 유지한다. 고객 한 명의 여러 주문, 주문 한 건의 여러 상세, 메뉴 하나가 포함된 여러 상세가 세 관계다. 주문과 메뉴의 다대다 관계를 `order_item`에 풀어 저장했다.

**왜 주문 상세에 기본 키가 두 개인가요?**

기본 키는 하나이고 두 열을 묶은 복합 키다. 같은 주문에 서로 다른 메뉴를 담을 수 있고 같은 메뉴도 여러 주문에 들어갈 수 있다. 같은 주문에 같은 메뉴를 두 번 넣으면 키가 중복되므로 수량을 늘린다. 같은 메뉴의 온도나 크기 옵션을 나눠야 한다면 현재 키만으로는 구분할 수 없다.

**어떤 입력을 차단하나요?**

| 제약조건 | 실제로 막은 입력 |
|---|---|
| `NOT NULL` | 이름이 `NULL`인 고객 |
| `UNIQUE` | 기존 고객과 같은 이메일 |
| `CHECK` | 수량 0인 주문 상세 |
| 복합 기본 키 | 이미 존재하는 주문 1001번과 메뉴 2번의 조합 |
| 외래 키 | 존재하지 않는 고객 999번의 주문, 주문 이력이 있는 메뉴 11번 삭제 |

**왜 고객과 메뉴를 먼저 입력하나요?**

주문은 고객을, 상세는 주문과 메뉴를 참조한다. 이 스키마의 외래 키는 각 문장이 끝날 때 검사하므로 부모가 먼저 있어야 한다. SQLite에서는 새 연결을 열 때마다 트랜잭션 시작 전에 `PRAGMA foreign_keys = ON`을 실행한다.

### 조회와 집계

**INNER JOIN, LEFT JOIN, NOT EXISTS는 언제 사용했나요?**

[Q08](results/Q08.txt)은 대기 주문에 연결된 고객과 메뉴를 보여주려고 네 테이블을 `INNER JOIN`했다. [Q07](results/Q07.txt)은 주문이 없는 고객까지 남기려고 `LEFT JOIN`했다. [Q12](results/Q12.txt)의 `NOT EXISTS`는 각 고객에게 대응하는 주문이 한 건이라도 있는지 검사한다. 안쪽의 `SELECT 1`에서 중요한 것은 행의 존재 여부다.

**WHERE와 HAVING은 왜 따로 쓰나요?**

[Q11](results/Q11.txt)에서 `WHERE`는 합산하기 전에 결제 완료 주문만 남긴다. 주문별 합계를 구한 다음 고객별로 묶고, `HAVING COUNT(*) >= 2`로 두 번 이상 결제한 고객만 남긴다. 세 번 이상으로 바꾸면 김하늘 5건과 이지호 3건이 남는다.

**Q11에서 바로 AVG를 사용하면 왜 틀리나요?**

강다은 고객의 두 영수증은 12,900원과 14,900원이다. 주문별 합계를 먼저 구하면 건당 평균은 13,900원이다. 상세 5행에서 바로 `AVG(quantity * unit_price_won)`을 구하면 품목 행당 평균 5,560원이 된다. 구하려는 평균의 분모가 무엇인지 먼저 정한다.

**판매량 1위와 매출 1위가 항상 같나요?**

[Q10](results/Q10.txt)은 `SUM(quantity)`로 판매량을 비교하므로 소금빵 11개가 1위다. 매출 순위를 구하려면 수량과 주문 당시 단가를 곱해 합산한 값으로 정렬한다. 이 샘플에서 아메리카노 10잔은 38,000원으로 소금빵 35,200원보다 매출이 높다.

**Q13은 왜 안팎에 같은 조건이 있나요?**

안쪽 `is_available = 1`은 평균을 낼 대상을 정하고, 바깥 조건은 보여 줄 메뉴를 정한다. 판매 중인 메뉴의 평균은 4,540원이고 [Q13](results/Q13.txt)에서 이를 초과하는 판매 중 메뉴는 5개다.

**날짜 범위에서 다음 달 첫날을 제외하는 이유는 무엇인가요?**

[Q03](results/Q03.txt)은 6월 1일 0시 이상, 7월 1일 0시 미만으로 조회한다. 6월 30일의 마지막 시각을 따로 계산할 필요가 없고 다음 달 구간과도 겹치지 않는다. 날짜 문자열은 같은 형식과 시간대를 사용한다.

### 성능과 검증

**Q04의 인덱스는 왜 이 순서인가요?**

먼저 고객 번호로 범위를 좁히고, 그 안에서 주문 시각과 주문 번호가 내림차순인 순서대로 세 건만 읽는다. 주문 시각이 같아도 주문 번호로 순서가 정해진다. 인덱스는 저장 공간과 쓰기 비용이 들므로 실제 조회 조건에 맞춰 만든다.

```sql
EXPLAIN QUERY PLAN
SELECT order_id, ordered_at, status
FROM cafe_order
WHERE customer_id = 1
ORDER BY ordered_at DESC, order_id DESC
LIMIT 3;
```

실행 계획에서 `USING INDEX idx_order_customer_recent`를 확인한다. [Q04 결과](results/Q04.txt)의 주문 번호는 1022, 1019, 1013이다. 이 검증은 인덱스 사용 여부를 보여준다. 샘플 24건으로 속도 향상 폭까지 측정하지는 않았다.

**직접 외래 키 오류를 보여달라고 하면 어떻게 하나요?**

아래 명령을 같은 연결에서 한 문장씩 실행한다. 외래 키 설정값이 `1`인지 확인하고, 오류 메시지가 나온 뒤에도 마지막 두 문장을 실행한다.

```sql
PRAGMA foreign_keys = ON;
PRAGMA foreign_keys;
BEGIN;
INSERT INTO cafe_order (order_id, customer_id, ordered_at, status)
VALUES (1999, 999, '2026-06-06 12:00:00', 'PENDING');
ROLLBACK;
SELECT COUNT(*) FROM cafe_order WHERE order_id = 1999;
```

`FOREIGN KEY constraint failed`가 예상한 결과다. 고객 999번이 존재하지 않기 때문이다. 마지막 조회는 0이다. [오류와 수정 기록](results/checks.txt)에는 기존 고객 1번으로 바꾸어 입력에 성공한 결과도 있다.

**현재 설계의 한계는 무엇인가요?**

외래 키는 상세가 유효한 주문을 가리키도록 보장하지만, 모든 주문에 상세가 한 행 이상 있는지까지 보장하지는 않는다. 샘플은 [빈 주문 검사](results/checks.txt)에서 0건이었다. 실제 서비스에서는 주문과 상세를 한 트랜잭션에서 저장하고 결제 완료 전에 품목이 있는지 검사할 수 있다.

## 평가 직전 점검

- [ ] 관계도에서 외래 키 3개를 직접 짚고, 1001번 주문의 결제액을 손으로 계산할 수 있다.
- [ ] 상세 41행, 주문 20건, 판매 55개가 각각 어떤 연산의 결과인지 설명할 수 있다.
- [ ] 주문 이력이 없는 고객과 결제 이력이 없는 고객의 차이를 10번 고객으로 설명할 수 있다.
- [ ] Q11의 평균을 구할 때 주문별 합계를 먼저 구하는 이유를 말할 수 있다.
- [ ] 수정과 삭제 후 복구된 두 메뉴를 확인하고 `.quit`으로 종료할 수 있다.
