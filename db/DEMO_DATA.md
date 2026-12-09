# 더미데이터 안내

실제 사람이거나 실제 주문이 아닙니다. 모두 직접 작성한 가상 데이터이며 이메일에는 예약된 example.invalid 도메인을 사용합니다. 더미 정책·응답·모델 점수는 실제 서비스 정책이나 성능 평가에 사용할 수 없습니다.

## 적재 명령

백엔드 레포 최상위에서 아래 명령을 실행하면 내장 PostgreSQL에 `schema.sql` → `seed_demo.sql` → `seed_extra.sql` 순서로 넣습니다. `--reset`은 기존 로컬 DB를 지우고 새로 만듭니다.

```bash
uv run python run_local.py --reset
```

SQL 도구를 사용한다면 schema.sql → seed_demo.sql → seed_extra.sql 순서입니다. 이미 기본 샘플이 있으면 seed_extra.sql만 실행합니다. 중복 확장 적재는 오류로 중단하며, 실패한 SQL 세션은 ROLLBACK 후 사용하세요. 각 적재 파일은 독립된 트랜잭션입니다. 확장 적재만 실패하면 기본 샘플까지 삭제되지는 않습니다.

## 기본 + 확장 적재 후 실제 건수

아래는 새 DB에서 검증한 결과입니다. 사용자가 데이터를 추가/삭제한 경우 달라집니다.

| 정보 | 테이블 | 행 수 |
|---|---|---:|
| 고객 | `customer` | 37 |
| 상품 | `product` | 20 |
| 주문 | `orders` | 75 |
| 주문 상품 | `order_item` | 135 |
| 배송 | `shipping` | 51 |
| 결제 | `payment` | 74 |
| 환불 | `refund` | 9 |
| 대화방 | `conversation` | 31 |
| 문의 | `inquiry` | 92 |
| AI 분석 | `ai_analysis` | 92 |
| AI 답변 | `ai_response` | 92 |
| 관리자 | `admin_user` | 2 |
| 관리자 검토 | `admin_review` | 30 |
| 고객 피드백 | `feedback` | 16 |
| 정책 문서 | `policy_document` | 4 |
| 정책 청크 | `policy_chunk` | 7 |
| 검색 근거 | `retrieved_policy` | 61 |

## 답변 상태별 사례

| 상태 | 건수 | 확인할 동작 |
|---|---:|---|
| 자동 전송 완료 | 31 | 고객 채팅에 공개 |
| 관리자 승인 후 전송 완료 | 30 | 수정된 최종 문구 공개, 검토 원문 유지 |
| 관리자 검토 대기 | 31 | 초안은 DB에 있지만 고객용 채팅 뷰에는 없음 |

확장 고객 한 명마다 주문 2건, 대화방 1개, 문의 3개를 만들었습니다. 문의 3개는 자동 답변/관리자 승인 답변/검토 대기 각각 한 개입니다. 기본 대화방(1번)은 작은 입문 예제를 위해 원래 상태를 유지합니다.

추가 주문 60건은 PENDING·PAID·PREPARING·SHIPPED·DELIVERED·CANCELED 상태가 각각 10건입니다. 날짜는 적재 시각 기준 '며칠 전'으로 넣어 언제 적재해도 반품 기한(7일) 계산이 같습니다.

- 결제: 입금 대기 5건과 결제 실패(FAILED, 카드) 5건. 취소 주문은 취소 직후 환불 반영 대기(CANCELED) 5건, 환불 완료(REFUNDED) 5건입니다. 취소의 환불은 `refund`에 넣지 않고 결제 상태로만 나타냅니다.
- 배송: 배송 방법(STANDARD·EXPRESS·PICKUP)과 예상 도착일을 채웠습니다. 매장 픽업은 택배사·운송장 번호가 없고, 배송 중 단계도 없습니다. 배송 완료 10건은 2·3·5·6·4·10·12·15·9·1일 전에 받았습니다(7일 이내 6건, 7일 지남 4건).
- 반품(`refund`, 반품 전용) 5건: 접수(REQUESTED, 변심), 검품 중(PROCESSING, 하자), 환불 완료(COMPLETED, 변심, 6,000원 차감), 거절(REJECTED, 받은 지 9일째 하자로 신청 → 하자 아님), 환불 완료(COMPLETED, 오배송). `refund_reason`은 고객이 신청 때 고른 값(CHANGE_OF_MIND·DEFECT·WRONG_ITEM)입니다.

## 체험 고객 5명 (시연 원본)

같은 질문을 고객마다 하면 상황에 따라 답이 달라지는 것을 보여 주기 위한 고객입니다. 이메일은 `persona-a@example.invalid` ~ `persona-e@example.invalid`, 주문번호는 `PERSONA-<고객>-<번호>`입니다. 상품 7개('체험용 가상 상품')를 함께 넣습니다.

| 고객 | 이야기 | 주문 |
|---|---|---|
| A 김민지 | 방금 주문 | 입금 대기(가상계좌, 2시간 전), 결제 실패(카드), 결제 완료(표준 배송) |
| B 이준호 | 배송을 기다리는 중 | 상품 준비 중(빠른 배송), 배송 중(운송장·예상 도착일) |
| C 박서연 | 막 받음·취소 | 배송 완료 3일 전, 매장 픽업 2일 전, 어제 취소(카드 승인 취소 대기) |
| D 최유진 | 반품 진행 중 | 반품 접수(변심), 검품 중(하자), 반품 환불 완료(변심, 6,000원 차감) |
| E 한도윤 | 기한 지남·반품 거절 | 배송 완료 10일 전, 반품 거절(받은 지 9일째 하자로 신청) |

지금 '고객으로 체험'은 `demo@example.invalid`(테스트고객)로 들어갑니다. 로컬에서 체험 고객으로 들어가 보려면 백엔드를 켤 때 환경변수 `DEMO_CUSTOMER_EMAIL`을 바꿉니다(예: `persona-b@example.invalid`).

추가 상품 이름은 가상상품 01~12, 고객은 가상고객 001~030입니다. 모델과 Adapter는 DEMO 표기이며 실제 LLM을 실행한 결과가 아닙니다. 추가 관리자의 is_active=TRUE는 가상 승인 데이터 생성용이고, password_hash는 로그인 불가능한 표식입니다. 실제 관리자 계정처럼 사용하지 마세요.

## 확인 쿼리

```sql
-- 추가 고객 ID 찾기
SELECT id,name,email FROM cs_chatbot.customer
WHERE email LIKE 'extra%@example.invalid' ORDER BY id;

-- 주문 상태 분포
SELECT status,count(*) FROM cs_chatbot.orders GROUP BY status ORDER BY status;

-- 답변 상태 분포
SELECT status,sent_automatically,count(*)
FROM cs_chatbot.ai_response
GROUP BY status,sent_automatically ORDER BY status,sent_automatically;

-- 추가 고객 001의 공개된 대화만 조회
SELECT h.role,h.content
FROM cs_chatbot.chat_history h
JOIN cs_chatbot.customer c ON c.id=h.customer_id
WHERE c.email='extra001@example.invalid'
ORDER BY h.occurred_at,h.inquiry_id,h.event_order,h.event_id;
```

마지막 조회는 질문 3개와 공개 답변 2개, 총 5행입니다. 답변이 없는 세 번째 질문은 관리자 검토 대기입니다. SQL 관리 도구는 개발자 접근이므로 이메일 조건을 사용한 예시이며, 실제 웹 API는 인증 세션의 고객 ID를 사용해야 합니다.
