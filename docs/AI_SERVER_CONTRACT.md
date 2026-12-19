# AI 서버 입출력 형식

고객은 **채팅**으로 문의합니다. 고객이 메시지를 보낼 때마다 백엔드가 AI 서버를 한 번 호출합니다.
AI 서버([daitda-cs-ai/ai-server](https://github.com/daitda-cs-ai/ai-server) `api/main.py`)는 **분류 → 정책 검색 → 답변 생성 → 자동답변 판단**을 한 번에 해서 돌려주고,
백엔드는 결과를 저장한 뒤 **판단(`route`)대로** 챗봇 답변으로 바로 보내거나 관리자 검토로 넘깁니다.

백엔드 `.env`: `AI_MODE=http`, `AI_SERVER_URL=http://<AI 서버 주소>:9000`, `AI_SERVER_FORMAT=v1`(기본)

## 왜 AI 서버가 판단하나

판단에는 상황 규칙(정책상 담당자 확인이 필요한 상황), 정책 검색 점수, 분류 신뢰도가 필요하고, 기준값은 AI 서버 레포의 평가 데이터로 정했습니다
(ai-server `evaluation/results/threshold_choice.json`, 정한 방법은 `evaluation/README.md`).
판단 코드를 AI 서버 한 곳에 두면 **평가에서 쓴 코드와 서비스 코드가 같아서** 평가 결과를 그대로 믿을 수 있습니다.
백엔드는 판단을 따르고, 자기 쪽 안전 검사(AI 오류, 빈 답변, 정의되지 않은 유형, 채우지 못한 치환자)만 더 합니다.

## 요청

`POST {AI_SERVER_URL}/v1/answer`

```json
{
  "inquiry_no": "Q20261216-001",
  "question": "주문 취소하고 싶어요.",
  "history": [
    {"role": "customer", "content": "스피커 언제 출고돼요?"},
    {"role": "assistant", "content": "지금 상품 준비 중이에요. 영업일 2~4일 안에 발송돼요."}
  ],
  "context": {
    "order_no": "PERSONA-B-01", "product_name": "블루투스 스피커", "order_status": "PREPARING", "total_amount": 45000,
    "payment_method": "EASY_PAY", "payment_status": "COMPLETED",
    "shipping_method": "EXPRESS", "shipping_status": "PREPARING", "estimated_delivery_in_days": 1
  }
}
```

- `question`: 이번에 답할 고객 메시지
- `history`: 같은 채팅의 이전 대화 (오래된 순, 최대 6개 — `.env`의 `AI_HISTORY_MESSAGES`). `role`은 `customer` / `assistant`(챗봇 또는 상담원)
- `context`: **고객이 고른 주문의 상태** (`app/services/customer_context.py`). 주문을 고르지 않았으면 `{}` → AI가 어떤 주문인지 되묻습니다
  - 형식은 ai-server `data/csv/scenario_eval.csv`의 `context_json`과 같습니다 (평가와 서비스가 같은 입력)
  - 날짜는 '오늘 기준 며칠'로 보냅니다: `hours_since_order`(입금 대기), `estimated_delivery_in_days`, `days_since_delivered`(반품 기한 7일의 기준),
    `days_since_refund_requested` / `days_since_refund_completed`, `days_since_canceled`
  - 값이 없는 항목은 넣지 않습니다
- `inquiry_no`: 로그 추적용
- 백엔드는 최대 `AI_TIMEOUT_SECONDS`(기본 120초) 동안 기다립니다.

## 응답 (200)

```json
{
  "category": "주문", "intent": "주문 취소",
  "category_confidence": 0.9935, "intent_confidence": 0.9902,
  "answer": "취소 요청을 접수했어요. 물류센터에서 출고 여부를 확인해 영업일 1일 이내에 결과를 안내드릴게요.",
  "sources": [{"document_key": "쇼핑몰 이용약관 및 운영정책", "chunk_index": null, "title": "3. 주문 취소 정책", "text": "…", "score": 0.76}],
  "score_metric": "reranker_sigmoid",
  "route": "REVIEW", "review_reasons": ["R1"], "retrieval_score": 0.76,
  "routing_version": "routing r=0.002305 c=0.99275 scope=on",
  "model": "EXAONE-3.5-7.8B + LoRA", "prompt_version": "v2"
}
```

| 필드 | 설명 |
|---|---|
| `category`, `intent` | 아래 7개 / 17개 중 하나 (글자까지 똑같이). `intent`는 `category`에 속해야 함 |
| `category_confidence`, `intent_confidence` | 0~1. 카테고리 신뢰도 = 그 카테고리에 속한 의도 확률의 합 (판단에 쓰는 값) |
| `answer` | 고객에게 보낼 답변. 검토로 가면 관리자 화면의 'AI 답변 초안' |
| `sources` | 답변 근거로 검색한 정책 조각 (관련도 높은 순). `document_key` + `chunk_index`가 팀 DB 정책 조각과 맞을 때만 `retrieved_policy`에 남음 |
| `route` | **자동답변 판단** (아래 표) |
| `review_reasons` | `route`가 `REVIEW`일 때 이유 코드 (아래 표) |
| `retrieval_score` | 가장 관련 있는 정책 조각의 점수 (리랭커 점수를 0~1로 바꾼 값) |
| `routing_version` | 판단 기준 기록 → 팀 DB `ai_analysis.decision_rule_version` |
| `score_metric`, `model`, `prompt_version` | 기록용 |

답변에 학습 데이터의 **치환자**(`{{orders.order_no}}`, `{{name}}` 등)가 있으면 백엔드가 팀 DB 값으로 채워서 보냅니다. 채우지 못한 치환자가 남으면 판단과 관계없이 관리자 검토로 보냅니다.

### route

| 값 | 뜻 | 백엔드 처리 |
|---|---|---|
| `ANSWER` | AI 답변을 바로 보내도 됨 | 자동 전송 |
| `REVIEW` | 담당자 확인 필요 | 관리자 검토 (고객에게 '담당자에게 전달했어요' 안내) |
| `OUT_OF_SCOPE` | 쇼핑과 무관한 질문 → 정해진 범위 밖 안내문 (상담원 연결 방법 포함) | 자동 전송 |
| `CONTENTLESS` | 웃음·인사만 있는 메시지 → "무엇을 도와드릴까요?" | 자동 전송 |

`route`가 없으면(가짜 AI·옛 `/chat` 형식) 백엔드가 신뢰도 0.8 기준으로 판단합니다.

### review_reasons → 관리자 화면의 검토 사유

| 코드 | 검토 사유 | 근거 |
|---|---|---|
| `R1` | 상품 준비 중 주문의 취소 요청 | 운영정책 3장, 가이드 4 |
| `R2` | 반품 거절에 대한 문의 | 4.6항 |
| `R3` | 이중 결제 의심 | 2.4항 |
| `R4` | 배송 완료인데 받지 못한 상품 | 6.3항 |
| `R5` | 미성년자 계약 취소 | 9장 |
| `R6` | 분쟁 조정 | 10장 |
| `R7` | 오입금 | 2.2항 |
| `NO_POLICY_BASIS` | 정책에 근거 없는 쇼핑 문의 (검색 점수 낮음 + 쇼핑 관련, 또는 이전 대화가 있는 채팅의 이어지는 질문) | — |
| `LOW_CONFIDENCE` | 분류 신뢰도 기준 미만 | — |
| `ANSWER_NOT_FOUND` | AI가 약관에서 답을 찾지 못함 | — |
| `OFF_POLICY_PHRASE` | 답변에 정책에 없는 표현이 있음 (학습 데이터에서 온 다른 쇼핑몰의 환불 사유 목록 등, ai-server `situation_rules.OFF_POLICY_PHRASES`). 이미 검토로 가는 질문이면 다른 이유 뒤에 덧붙음 | — |

모르는 코드는 'AI 서버가 검토로 판단'으로 기록합니다.

### 카테고리 / 의도 (학습 데이터와 같은 값)

| 카테고리 | 의도 |
|---|---|
| 결제 | 결제 문제, 결제 수단 확인, 청구서 받기, 청구서 확인 |
| 문의 | 고객 서비스 문의 |
| 배송 | 배송 기간 확인, 배송 방법 확인 |
| 배송지 | 배송지 변경, 배송지 설정 |
| 주문 | 주문 배송 조회, 주문 변경, 주문 취소, 주문하기 |
| 취소 | 취소 수수료 확인 |
| 환불 | 환불 정책 확인, 환불 진행 상황 조회, 환불받기 |

## 정책 문서 (PDF)

- 관리자 화면에서 PDF를 등록·교체할 수 있지만, **AI 서버에 자동으로 전달되지는 않습니다** (S3에서 백엔드가 AI 서버의 재적재 API를 부르게 할 예정).
- 지금은 AI 서버가 자기 레포의 `data/policy` PDF로 검색 DB를 만듭니다. AI 서버는 조항 단위로 자르고 백엔드는 글자 수로 잘라서 `chunk_index`가 맞지 않으므로,
  근거가 `retrieved_policy`에 남지 않습니다 (S3에서 조각 나누기를 맞출 예정).

## 옛 형식 `/chat` (`AI_SERVER_FORMAT=chat`)

팀 프로젝트 때의 AI 서버(ddongzz/cs_chatbot) 형식입니다. `{"query", "user_id"}` → `{"answer", "referenced_context", "processing_time"}`.
분류·판단을 주지 않아서 백엔드가 질문 키워드로 분류하고 신뢰도 0.8 기준으로 판단합니다. 답변에 "약관에서 해당 내용을 찾을 수 없"는 문구가 있으면 검토로 보냅니다.

## 시험해 보기

GPU 없이 시험하는 가짜 서버 (`/v1/answer`, `/chat` 둘 다 응답, 판단은 키워드 신뢰도로 흉내만 냄): `uv run uvicorn scripts.fake_ai_server:app --port 9000`
백엔드 `.env`를 `AI_MODE=http`, `AI_SERVER_URL=http://localhost:9000`으로 바꾸고 백엔드를 다시 켜면 연결됩니다.
