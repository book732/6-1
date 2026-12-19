# 6-1 · 카페 주문과 매출 분석

SQLite로 고객, 메뉴, 주문, 주문 상세를 연결하고, 영수증 복원부터 일별 매출과 고객별 평균 결제액까지 SQL 15개로 확인한다.

**[대면평가 준비 노트](ASSESSMENT.md)** · [실행 결과와 분석 보고서](results/00_report.md) · [제출용 ZIP](6-1-submission.zip) · [과제 원문](6-1.pdf)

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
