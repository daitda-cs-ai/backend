# 더미데이터 안내

실제 사람이거나 실제 주문이 아닙니다. 모두 직접 작성한 가상 데이터이며 이메일에는 예약된 example.invalid 도메인을 사용합니다. 더미 정책·응답·모델 점수는 실제 서비스 정책이나 성능 평가에 사용할 수 없습니다.

## 적재 명령

새 빈 DB에서 `.env` 설정 후:

```bash
python init_db.py --extra-demo
```

이미 기본 샘플을 생성한 DB에서:

```bash
python init_db.py --add-extra-demo
```

SQL 도구를 사용한다면 schema.sql → seed_demo.sql → seed_extra.sql 순서입니다. 이미 기본 샘플이 있으면 seed_extra.sql만 실행합니다. 중복 확장 적재는 오류로 중단하며, 실패한 SQL 세션은 ROLLBACK 후 사용하세요. 각 적재 파일은 독립된 트랜잭션입니다. 확장 적재만 실패하면 기본 샘플까지 삭제되지는 않습니다.

## 기본 + 확장 적재 후 실제 건수

아래는 새 DB에서 검증한 결과입니다. 사용자가 데이터를 추가/삭제한 경우 달라집니다.

| 정보 | 테이블 | 행 수 |
|---|---|---:|
| 고객 | `customer` | 32 |
| 상품 | `product` | 13 |
| 주문 | `orders` | 62 |
| 주문 상품 | `order_item` | 122 |
| 배송 | `shipping` | 37 |
| 결제 | `payment` | 61 |
| 환불 | `refund` | 12 |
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

추가 주문 60건은 PENDING·PAID·SHIPPED·DELIVERED·CANCELED 상태가 각각 12건입니다. 추가 배송은 준비·배송 중·완료가 각각 12건이고, 추가 환불 12건은 모두 완료 상태입니다. 아직 결제하지 않은 주문에는 paid_at이 없습니다. 취소·환불 완료 사례는 payment가 REFUNDED입니다. 부분 환불·배송 실패·반복 결제 시도 등 모든 예외를 포괄한 것은 아닙니다.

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
