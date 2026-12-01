# PostgreSQL 관계도

`||`는 한 개, `o{`는 0개 이상, `o|`는 0~1개를 뜻합니다. 조건부 필수 관계와 상태 규칙은 schema.sql 및 README를 함께 확인하세요.

## 고객·주문

```mermaid
erDiagram
    customer ||--o{ orders : places
    orders ||--o{ order_item : contains
    product ||--o{ order_item : referenced_by
    orders ||--o| shipping : has
    orders ||--o| payment : has
    orders ||--o| refund : has
```

업무상 주문 상세가 최소 1개 필요하다는 검사는 주문 생성 서비스가 담당합니다. 주문당 배송·결제·환불은 MVP에서 각각 최대 1개입니다.

## 상담·검토

```mermaid
erDiagram
    customer ||--o{ conversation : owns
    conversation ||--o{ inquiry : contains
    customer ||--o{ inquiry : writes
    orders o|--o{ inquiry : relates_to
    inquiry ||--o{ ai_analysis : analyzed_as
    inquiry ||--o{ ai_response : answered_by
    ai_analysis ||--o{ ai_response : generates
    ai_response ||--o{ admin_review : reviewed
    admin_user ||--o{ admin_review : performs
    ai_response ||--o| feedback : receives
```

분석과 생성 답변은 재시도마다 새 행으로 남깁니다. 문의당 전송 답변은 최대 하나입니다. 관리자가 수정한 최종 분류는 최신 admin_review에서, 원본 분류는 ai_analysis에서 조회합니다.

## RAG 정책 근거

```mermaid
erDiagram
    policy_document ||--o{ policy_chunk : split_into
    policy_chunk ||--o{ retrieved_policy : retrieved_as
    ai_response ||--o{ retrieved_policy : grounded_by
```

정책 버전별로 문서·청크를 따로 남깁니다. 검색 기록은 답변 버전에 연결됩니다. 실제 임베딩 벡터 저장·검색 기능은 별도로 연결해야 합니다.
