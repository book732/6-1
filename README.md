# 6-1 · 카페 주문과 매출 분석

SQLite로 고객, 메뉴, 주문, 주문 상세를 연결하고, 영수증 복원부터 일별 매출과 고객별 평균 결제액까지 SQL 15개로 확인한다.

**[동료평가 문항별 답안](#동료평가-문항별-답안)** · [대면평가 준비 노트](ASSESSMENT.md) · [실행 결과와 분석 보고서](results/00_report.md) · [제출용 ZIP](6-1-submission.zip) · [과제 원문](6-1.pdf)

| 샘플 주문 | 결제 완료 | 취소 | 대기 | 결제 매출 |
|---:|---:|---:|---:|---:|
| 24건 | 20건 | 2건 | 2건 | 237,000원 |

## 실행과 결과 확인

Python 3.12 이상의 내장 SQLite CLI와 SQLite 3.37 이상을 사용한다. 검증 환경은 Python 3.14.5, SQLite 3.50.4다. PowerShell에서 저장소의 SQL 파일이 있는 폴더를 연다.

### 처음부터 15개 쿼리 실행

```powershell
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)
Get-Content -Encoding utf8 .\01_schema.sql, .\02_sample_data.sql, .\03_queries.sql | python -X utf8 -m sqlite3 :memory:
```

빈 메모리 DB에서 스키마와 샘플을 만든 뒤 15개 쿼리의 결과를 순서대로 출력한다. 마지막 두 행은 가격을 바꾼 카페라떼와 삭제한 딸기라떼다. 이어서 `ROLLBACK`이 실행된다. 쿼리별 열 이름과 결과는 [결과 목록](results/00_report.md#쿼리별-실행-기록)에서 확인할 수 있다.

### 샘플 DB에서 직접 조회

저장소에 포함된 [cafe.sqlite3](cafe.sqlite3)에 바로 접속한다. 제출용 ZIP만 받은 경우에는 위의 메모리 실행 방식을 사용한다.

```powershell
python -X utf8 -m sqlite3 .\cafe.sqlite3
```

`sqlite>`가 보이면 다음 SQL을 입력한다. 첫 줄은 현재 연결에서 외래 키 검사를 켠다.

```sql
PRAGMA foreign_keys = ON;
SELECT status, COUNT(*) AS orders
FROM cafe_order
GROUP BY status
ORDER BY status;
```

`CANCELLED` 2건, `PAID` 20건, `PENDING` 2건이 나오면 정상이다. [대면평가 시연](ASSESSMENT.md)도 이 상태에서 진행할 수 있다. 종료할 때는 `.quit`을 입력한다.

## 설계와 구현

![카페 주문 테이블 4개와 외래 키 관계 3개](ERD.png)

| 파일 | 확인할 내용 |
|---|---|
| [01_schema.sql](01_schema.sql) | 테이블 4개, 외래 키 3개, 복합 기본 키, 제약조건, 최근 주문 조회용 인덱스 |
| [02_sample_data.sql](02_sample_data.sql) | 가상 고객 12명, 메뉴 12개, 주문 24건, 상세 48행 |
| [03_queries.sql](03_queries.sql) | Q01~04 기본 조회, Q05~08 조인, Q09~11 집계, Q12~13 서브쿼리, Q14~15 수정과 삭제 |
| [results/checks.txt](results/checks.txt) | 인덱스 실행 계획, 외래 키 오류 재현과 수정, 무결성 검사 |

제출용 ZIP에는 SQL 3개, ERD, 결과와 보고서가 들어 있다. 과제 원문, 실행용 DB와 대면평가 준비 노트는 저장소에서 별도로 제공한다.

## 동료평가 문항별 답안

### 항목 1. 구현과 실행 결과

**1-1. 테이블은 몇 개이고 각 기본 키는 무엇인가요?**

[스키마](01_schema.sql)에 네 테이블을 정의했습니다. 주문 상세는 주문 번호와 메뉴 번호 두 열을 묶어 하나의 기본 키로 사용합니다.

| 테이블 | 한 행의 의미 | 기본 키(PK) | 샘플 행 수 |
|---|---|---|---:|
| `customer` | 고객 한 명 | `customer_id` | 12 |
| `menu_item` | 메뉴 한 종류 | `menu_id` | 12 |
| `cafe_order` | 주문 한 건 | `order_id` | 24 |
| `order_item` | 한 주문에 포함된 메뉴 한 종류 | `(order_id, menu_id)` | 48 |

**1-2. 외래 키 관계가 몇 개이고 잘못된 참조가 실제로 차단되나요?**

고객과 주문, 주문과 상세, 메뉴와 상세 사이에 1:N 관계가 세 개 있습니다. SQLite는 연결마다 외래 키 설정을 확인해야 하므로 각 SQL 파일에서 트랜잭션을 시작하기 전에 `PRAGMA foreign_keys = ON`을 실행합니다. 존재하지 않는 고객 999번으로 주문 1999번을 넣자 `FOREIGN KEY constraint failed`가 발생했습니다. 고객 번호만 1번으로 바꾸면 입력에 성공했고, 검증 후 롤백했습니다. [오류와 수정 기록](results/checks.txt)

**1-3. 모든 테이블에 샘플이 10행 이상 있나요?**

네. [샘플 입력](02_sample_data.sql) 후 테이블별로 `COUNT(*)`를 실행해 위 표의 총 96행을 확인했습니다. 주문 24건 중 상세가 없는 주문은 0건입니다.

**1-4. 쿼리 15개와 인덱스는 어디에 있나요?**

[03_queries.sql](03_queries.sql)에 기본 조회 4개(Q01~04), 조인 4개(Q05~08), 집계 3개(Q09~11), 서브쿼리 2개(Q12~13), 수정 1개(Q14), 삭제 1개(Q15)가 있습니다. 인덱스는 DB를 만들 때 한 번 생성하도록 [01_schema.sql](01_schema.sql)의 `CREATE INDEX`에 따로 두었습니다.

**1-5. 실행 결과는 어떻게 확인하나요?**

[쿼리별 실행 기록](results/00_report.md#쿼리별-실행-기록)에서 Q01~Q15의 SQL, 열 이름, 결과 행을 확인할 수 있습니다. [Q14](results/Q14.txt)와 [Q15](results/Q15.txt)는 `RETURNING`으로 변경 행을 출력합니다. 롤백 후에는 카페라떼 가격이 4,800원으로 돌아오고 삭제했던 딸기라떼도 다시 조회됩니다.

### 항목 2. 테이블과 인덱스 설계

**2-1. 왜 테이블을 네 개로 나눴나요?**

고객 연락처는 `customer`, 현재 판매가와 판매 여부는 `menu_item`에서 관리합니다. 한 영수증에 공통인 고객 번호·주문 시각·상태는 `cafe_order`에 한 번 기록하고, 품목별 수량과 주문 당시 단가는 `order_item`에 기록합니다. [1001번 영수증](results/Q06.txt)의 카페라떼 두 잔은 당시 단가 4,500원으로 9,000원입니다. 현재 단가 4,800원으로 다시 계산하면 과거 매출이 600원 부풀려집니다.

**2-2. 실제 주문에서 1:N 관계는 어떤 의미인가요?**

| 부모 → 자식 | 샘플에서 확인할 수 있는 관계 |
|---|---|
| 고객 → 주문 | 1번 김하늘 고객이 주문 1001, 1006, 1013, 1019, 1022번을 했습니다. |
| 주문 → 상세 | 1001번 주문에 카페라떼 2잔과 크루아상 1개가 담겨 상세는 2행입니다. |
| 메뉴 → 상세 | 메뉴 2번 카페라떼는 1001번, 1005번 등 여러 주문에 등장합니다. |

주문과 메뉴는 서로 여러 번 연결됩니다. 이 다대다 관계를 주문 상세에 풀어 저장했고, 같은 주문에서 같은 메뉴를 여러 개 사면 수량을 늘립니다.

**2-3. 컬럼 타입은 어떤 기준으로 선택했나요?**

| 컬럼 | 선택 이유 |
|---|---|
| ID, 수량, 원 단위 가격 | 정수로 표현할 수 있어 `INTEGER`를 사용했습니다. 금액 합계에 소수 오차가 생기지 않으며 수량과 단가는 `CHECK`로 양수만 허용합니다. |
| 이름, 이메일, 카테고리, 주문 상태 | 문자열이므로 `TEXT`를 사용했습니다. 상태는 `PAID`, `PENDING`, `CANCELLED` 세 값만 허용합니다. |
| `is_available` | 두 상태만 필요해 `INTEGER`에 0과 1만 허용합니다. |
| `ordered_at` | SQLite의 `STRICT` 테이블에서는 `DATE`를 선언할 수 없어 매장 시각을 `YYYY-MM-DD HH:MM:SS` 형식의 `TEXT`로 통일했습니다. 같은 시간대에서 문자열 순서와 시간 순서가 일치해 [Q03](results/Q03.txt)의 범위 조회와 [Q04](results/Q04.txt)의 정렬에 사용할 수 있습니다. |

**2-4. 인덱스를 왜 이 컬럼 순서로 만들었나요?**

[Q04](results/Q04.txt)는 한 고객의 최근 주문 세 건을 조회합니다. `idx_order_customer_recent`는 `customer_id`로 먼저 범위를 좁히고, 그 안에서 `ordered_at DESC, order_id DESC` 순으로 읽을 수 있게 구성했습니다. 주문 시각이 같아도 주문 번호로 순서가 정해집니다. [실행 계획](results/checks.txt)에서 해당 인덱스를 사용하고 별도 정렬 단계가 없음을 확인했습니다. 1번 고객의 결과는 1022, 1019, 1013번입니다.

### 항목 3. 관계형 데이터베이스와 SQL

**3-1. 엑셀 한 시트에 기록하는 방식과 어떤 차이가 있나요?**

1001번 주문을 품목별로 한 행씩 적으면 두 행에 주문 상태와 고객 정보가 반복됩니다. 취소할 때 한 행만 고치면 같은 주문에 상태가 두 개 생길 수 있습니다. 이 설계에서는 주문 한 행의 상태만 바꾸면 됩니다. DB가 기본 키 중복과 잘못된 외래 키 참조도 저장 시점에 검사합니다.

**3-2. PK와 FK는 어떻게 다른가요?**

PK는 해당 테이블의 한 행을 식별하고, FK는 그 행을 다른 테이블에서 참조합니다. `cafe_order.order_id`에서 1001은 한 번만 등장합니다. 이를 참조하는 `order_item.order_id`에는 1001이 두 번 등장하고, 메뉴 번호를 더한 `(1001, 2)`와 `(1001, 10)`이 각각의 상세 행을 구분합니다.

**3-3. INNER JOIN과 LEFT JOIN의 차이가 결과에 어떻게 나타나나요?**

다음 SQL을 실행한 뒤 `LEFT JOIN`만 `INNER JOIN`으로 바꿔 비교합니다.

```sql
SELECT _c.customer_id, _c.name, _o.order_id
FROM customer AS _c
LEFT JOIN cafe_order AS _o ON _o.customer_id = _c.customer_id
WHERE _c.customer_id IN (10, 11, 12)
ORDER BY _c.customer_id;
```

| 고객 | INNER JOIN의 주문 번호 | LEFT JOIN의 주문 번호 |
|---|---|---|
| 10번 임수빈 | 1007 | 1007 |
| 11번 배지안 | 결과 행 없음 | `NULL` |
| 12번 신예린 | 결과 행 없음 | `NULL` |

`INNER JOIN`은 주문과 연결된 고객만 남겨 1행입니다. `LEFT JOIN`은 왼쪽 고객 세 명을 모두 남기고, 연결할 주문이 없는 칸을 `NULL`로 채웁니다. [Q07](results/Q07.txt)은 이 중 주문 번호가 `NULL`인 두 고객을 찾습니다. 임수빈은 취소한 주문도 주문 이력에 포함되므로 빠집니다.

**3-4. GROUP BY, COUNT, SUM, AVG는 어떻게 동작하나요?**

`GROUP BY`는 같은 값을 가진 행을 묶고 집계 함수는 그룹마다 결과를 계산합니다. [Q09](results/Q09.txt)에 상세 행 수와 판매 수량을 추가하면 날짜별로 집계 단위를 비교할 수 있습니다.

```sql
SELECT date(_o.ordered_at) AS sales_day,
       COUNT(*) AS detail_rows,
       COUNT(DISTINCT _o.order_id) AS paid_orders,
       SUM(_i.quantity) AS units_sold,
       SUM(_i.quantity * _i.unit_price_won) AS revenue_won
FROM cafe_order AS _o
INNER JOIN order_item AS _i ON _i.order_id = _o.order_id
WHERE _o.status = 'PAID'
GROUP BY date(_o.ordered_at)
ORDER BY sales_day;
```

6월 5일에 해당하는 한 행은 다음과 같이 읽습니다.

| 계산식 | 결과 | 의미 |
|---|---:|---|
| `COUNT(*)` | 9행 | 결제 완료 주문을 상세와 조인한 뒤의 행 수 |
| `COUNT(DISTINCT _o.order_id)` | 4건 | 중복을 제거한 주문 수 |
| `SUM(_i.quantity)` | 13개 | 판매한 상품 수 |
| `SUM(_i.quantity * _i.unit_price_won)` | 56,400원 | 주문 당시 단가로 계산한 하루 매출 |

`AVG`는 그룹 안의 값들을 평균 냅니다. [Q11](results/Q11.txt)은 먼저 영수증 한 장을 한 행으로 만든 뒤 고객별로 묶어 평균 결제액을 구합니다.

### 항목 4. 복잡한 쿼리와 문제 해결

**4-1. 가장 복잡한 쿼리를 어떻게 풀었나요?**

[Q11 재구매 고객별 평균 결제액](results/Q11.txt)을 예로 들겠습니다. 두 번 이상 결제한 고객이 주문 한 건에 평균 얼마를 썼는지 구하는 문제입니다.

1. 주문과 상세를 주문 번호로 조인하고 `WHERE _o.status = 'PAID'`로 취소·대기 주문을 제외합니다.
2. 안쪽 쿼리에서 고객 번호와 주문 번호로 묶고 `SUM(_i.quantity * _i.unit_price_won)`으로 영수증별 합계를 만듭니다.
3. 이 결과를 고객 테이블과 연결하고 고객별로 다시 묶습니다. 이제 `COUNT(*)`는 영수증 수이고 `AVG(_receipt.total_won)`은 건당 평균입니다.
4. `HAVING COUNT(*) >= 2`로 재구매 고객만 남기고 평균 결제액 내림차순으로 정렬합니다. 결과는 7명입니다.

**4-2. 가장 어려웠던 점과 해결 방법은 무엇인가요?**

*답변 예시*

> 가장 까다로운 부분은 평균의 분모를 정하는 일이었습니다. 강다은 고객은 상세가 5행이지만 실제 결제는 2건입니다. 상세 금액을 바로 평균 내면 27,800원을 5로 나눈 5,560원이 나옵니다. 주문별로 먼저 합산하니 1010번은 12,900원, 1018번은 14,900원이었습니다. 두 영수증의 평균인 **13,900원**이 Q11과 일치하는지 확인했습니다.

### 항목 5. 보너스 과제 근거

| 과제 | 풀이와 확인 결과 |
|---|---|
| 같은 요구를 두 방식으로 풀기 | [Q07](results/Q07.txt)은 `LEFT JOIN` 후 주문 번호가 비어 있는 행을 고르고, [Q12](results/Q12.txt)는 `NOT EXISTS`로 해당 고객의 주문이 존재하는지 검사합니다. 두 결과 모두 고객 11번과 12번입니다. |
| 외래 키 오류 재현과 수정 | [검증 기록](results/checks.txt)에서 고객 999번 참조 실패, 고객 1번으로 수정 후 입력 성공, 롤백 후 테스트 주문 0건을 확인할 수 있습니다. |
| 핵심 지표 세 가지 | [미니 리포트](results/00_report.md)에서 일별 매출 최고일은 6월 5일 56,400원, 판매량 1위는 소금빵 11개, 재구매 고객 중 건당 평균 결제액 1위는 강다은 고객 13,900원입니다. |
