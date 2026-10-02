# PostgreSQL 전체 컬럼 명세

실행 후 information_schema에서 추출한 타입/필수 여부입니다. NUMERIC 점수 정밀도는 (6,5)입니다. 제약조건 전체는 schema.sql을 기준으로 합니다.

## 고객 — `customer`

| 컬럼 | PostgreSQL 자료형 | NULL 허용 | 기본값 | 설명 |
|---|---|---|---|---|
| `id` | bigint | NO | IDENTITY (자동 증가) | 기본키, 자동 ID |
| `name` | text | NO | — | 이름 |
| `phone` | text | YES | — | 전화번호 |
| `email` | text | YES | — | 이메일 |
| `privacy_agreed` | boolean | NO | false | 개인정보 동의 |
| `privacy_agreed_at` | timestamp with time zone | YES | — | 동의 시각 |
| `created_at` | timestamp with time zone | NO | clock_timestamp() | 생성 시각 |
| `updated_at` | timestamp with time zone | NO | clock_timestamp() | 수정 시각, 자동 갱신 |

## 관리자 계정 — `admin_user`

| 컬럼 | PostgreSQL 자료형 | NULL 허용 | 기본값 | 설명 |
|---|---|---|---|---|
| `id` | bigint | NO | IDENTITY (자동 증가) | 기본키, 자동 ID |
| `login_id` | text | NO | — | 로그인 식별자 |
| `password_hash` | text | NO | — | 비밀번호 해시 |
| `name` | text | NO | — | 이름 |
| `is_active` | boolean | NO | true | 활성 여부 |
| `created_at` | timestamp with time zone | NO | clock_timestamp() | 생성 시각 |

## 상품 — `product`

| 컬럼 | PostgreSQL 자료형 | NULL 허용 | 기본값 | 설명 |
|---|---|---|---|---|
| `id` | bigint | NO | IDENTITY (자동 증가) | 기본키, 자동 ID |
| `product_name` | text | NO | — | 상품명 (주문 상세는 주문 당시 값) |
| `description` | text | YES | — | 상품 설명 |
| `category` | text | YES | — | 카테고리 |
| `brand` | text | YES | — | 브랜드 |
| `price` | bigint | NO | — | 원 단위 단가 |
| `stock_quantity` | integer | NO | 0 | 재고 |
| `status` | text | NO | 'ACTIVE'::text | 처리/판매/배송 상태 (테이블별 CHECK 참조) |
| `is_event` | boolean | NO | false | 행사 여부 |
| `event_name` | text | YES | — | 행사명 |
| `event_start_date` | date | YES | — | 행사 시작일 |
| `event_end_date` | date | YES | — | 행사 종료일 |
| `event_discount_rate` | integer | YES | — | 할인율 0~100 |
| `image_url` | text | YES | — | 상품 이미지 URL |
| `created_at` | timestamp with time zone | NO | clock_timestamp() | 생성 시각 |
| `updated_at` | timestamp with time zone | NO | clock_timestamp() | 수정 시각, 자동 갱신 |

## 주문 — `orders`

| 컬럼 | PostgreSQL 자료형 | NULL 허용 | 기본값 | 설명 |
|---|---|---|---|---|
| `id` | bigint | NO | IDENTITY (자동 증가) | 기본키, 자동 ID |
| `order_no` | text | NO | — | 주문번호, 유일 |
| `customer_id` | bigint | NO | — | 고객 ID |
| `order_date` | timestamp with time zone | NO | clock_timestamp() | 주문 시각 |
| `status` | text | NO | 'PENDING'::text | 처리/판매/배송 상태 (테이블별 CHECK 참조) |
| `total_amount` | bigint | NO | — | 주문 총액 |
| `created_at` | timestamp with time zone | NO | clock_timestamp() | 생성 시각 |
| `updated_at` | timestamp with time zone | NO | clock_timestamp() | 수정 시각, 자동 갱신 |

## 주문 상품 — `order_item`

| 컬럼 | PostgreSQL 자료형 | NULL 허용 | 기본값 | 설명 |
|---|---|---|---|---|
| `id` | bigint | NO | IDENTITY (자동 증가) | 기본키, 자동 ID |
| `order_id` | bigint | NO | — | 주문 ID |
| `product_id` | bigint | NO | — | 상품 ID |
| `product_name` | text | NO | — | 상품명 (주문 상세는 주문 당시 값) |
| `product_option` | text | YES | — | 주문 당시 옵션 |
| `quantity` | integer | NO | — | 주문 수량 |
| `price` | bigint | NO | — | 원 단위 단가 |
| `discount_amount` | bigint | NO | 0 | 해당 상세 전체 할인액 |
| `amount` | bigint | NO | — | 상세/결제 금액 |
| `created_at` | timestamp with time zone | NO | clock_timestamp() | 생성 시각 |

## 배송 — `shipping`

| 컬럼 | PostgreSQL 자료형 | NULL 허용 | 기본값 | 설명 |
|---|---|---|---|---|
| `id` | bigint | NO | IDENTITY (자동 증가) | 기본키, 자동 ID |
| `order_id` | bigint | NO | — | 주문 ID |
| `recipient_name` | text | NO | — | 수령인 |
| `recipient_phone` | text | YES | — | 수령인 연락처 |
| `address` | text | NO | — | 배송지 |
| `delivery_city` | text | YES | — | 배송 도시 |
| `delivery_country` | text | NO | 'KR'::text | 배송 국가 |
| `shipping_method` | text | YES | — | 배송 방식 |
| `carrier_name` | text | YES | — | 택배사 |
| `tracking_number` | text | YES | — | 송장번호 |
| `estimated_delivery_date` | date | YES | — | 예상 도착일 |
| `status` | text | NO | 'PREPARING'::text | 처리/판매/배송 상태 (테이블별 CHECK 참조) |
| `shipped_at` | timestamp with time zone | YES | — | 발송 시각 |
| `delivered_at` | timestamp with time zone | YES | — | 배송 완료 시각 |
| `created_at` | timestamp with time zone | NO | clock_timestamp() | 생성 시각 |
| `updated_at` | timestamp with time zone | NO | clock_timestamp() | 수정 시각, 자동 갱신 |

## 결제 — `payment`

| 컬럼 | PostgreSQL 자료형 | NULL 허용 | 기본값 | 설명 |
|---|---|---|---|---|
| `id` | bigint | NO | IDENTITY (자동 증가) | 기본키, 자동 ID |
| `order_id` | bigint | NO | — | 주문 ID |
| `payment_method` | text | NO | — | 결제 수단 |
| `payment_status` | text | NO | 'PENDING'::text | 결제 상태 |
| `amount` | bigint | NO | — | 상세/결제 금액 |
| `transaction_id` | text | YES | — | 결제 거래번호, 유일 |
| `paid_at` | timestamp with time zone | YES | — | 결제 완료 시각 |
| `created_at` | timestamp with time zone | NO | clock_timestamp() | 생성 시각 |
| `updated_at` | timestamp with time zone | NO | clock_timestamp() | 수정 시각, 자동 갱신 |

## 환불 — `refund`

| 컬럼 | PostgreSQL 자료형 | NULL 허용 | 기본값 | 설명 |
|---|---|---|---|---|
| `id` | bigint | NO | IDENTITY (자동 증가) | 기본키, 자동 ID |
| `order_id` | bigint | NO | — | 주문 ID |
| `refund_reason` | text | NO | — | 환불 사유 |
| `refund_amount` | bigint | NO | — | 환불 금액 |
| `refund_status` | text | NO | 'REQUESTED'::text | 환불 상태 |
| `requested_at` | timestamp with time zone | NO | clock_timestamp() | 요청 시각 |
| `processed_at` | timestamp with time zone | YES | — | 처리 시각 |
| `created_at` | timestamp with time zone | NO | clock_timestamp() | 생성 시각 |

## 대화방 — `conversation`

| 컬럼 | PostgreSQL 자료형 | NULL 허용 | 기본값 | 설명 |
|---|---|---|---|---|
| `id` | bigint | NO | IDENTITY (자동 증가) | 기본키, 자동 ID |
| `customer_id` | bigint | NO | — | 고객 ID |
| `title` | text | YES | — | 제목 |
| `status` | text | NO | 'OPEN'::text | 처리/판매/배송 상태 (테이블별 CHECK 참조) |
| `created_at` | timestamp with time zone | NO | clock_timestamp() | 생성 시각 |
| `closed_at` | timestamp with time zone | YES | — | 대화방 종료 시각 |

## 고객 문의 — `inquiry`

| 컬럼 | PostgreSQL 자료형 | NULL 허용 | 기본값 | 설명 |
|---|---|---|---|---|
| `id` | bigint | NO | IDENTITY (자동 증가) | 기본키, 자동 ID |
| `inquiry_no` | text | NO | — | 문의번호, 유일 |
| `conversation_id` | bigint | NO | — | 대화방 ID |
| `customer_id` | bigint | NO | — | 고객 ID |
| `order_id` | bigint | YES | — | 주문 ID |
| `content` | text | NO | — | 본문 |
| `detected_language` | text | NO | 'unknown'::text | 감지 언어 |
| `status` | text | NO | 'RECEIVED'::text | 처리/판매/배송 상태 (테이블별 CHECK 참조) |
| `created_at` | timestamp with time zone | NO | clock_timestamp() | 생성 시각 |
| `updated_at` | timestamp with time zone | NO | clock_timestamp() | 수정 시각, 자동 갱신 |

## AI 분석 — `ai_analysis`

| 컬럼 | PostgreSQL 자료형 | NULL 허용 | 기본값 | 설명 |
|---|---|---|---|---|
| `id` | bigint | NO | IDENTITY (자동 증가) | 기본키, 자동 ID |
| `inquiry_id` | bigint | NO | — | 문의 ID |
| `category` | text | NO | — | 카테고리 |
| `intent` | text | NO | — | 세부 의도 |
| `category_confidence` | numeric | YES | — | 유형 점수 0~1, 모르면 NULL |
| `intent_confidence` | numeric | YES | — | 의도 점수 0~1, 모르면 NULL |
| `urgency` | text | NO | 'NORMAL'::text | 긴급도 |
| `urgency_confidence` | numeric | YES | — | 긴급도 점수 0~1 |
| `auto_response_allowed` | boolean | NO | false | 자동응답 허용 판단 |
| `decision_reason` | text | YES | — | 판단 사유 |
| `decision_rule_version` | text | NO | — | 판단 규칙 버전 |
| `analysis_model` | text | NO | — | 분류/분석 모델 식별자 |
| `created_at` | timestamp with time zone | NO | clock_timestamp() | 생성 시각 |

## AI 답변 — `ai_response`

| 컬럼 | PostgreSQL 자료형 | NULL 허용 | 기본값 | 설명 |
|---|---|---|---|---|
| `id` | bigint | NO | IDENTITY (자동 증가) | 기본키, 자동 ID |
| `inquiry_id` | bigint | NO | — | 문의 ID |
| `analysis_id` | bigint | NO | — | 분석 ID |
| `response_text` | text | NO | — | 생성 원문, 변경 금지 |
| `response_language` | text | NO | — | 답변 언어 |
| `generation_model` | text | NO | — | 답변 생성 모델 |
| `adapter_version` | text | YES | — | 학습 Adapter 버전/식별자 |
| `prompt_version` | text | NO | — | 프롬프트 버전 |
| `final_response_text` | text | YES | — | 고객에게 공개한 최종 문구 |
| `status` | text | NO | 'DRAFT'::text | 처리/판매/배송 상태 (테이블별 CHECK 참조) |
| `sent_automatically` | boolean | NO | false | 자동 공개 여부 |
| `sent_at` | timestamp with time zone | YES | — | 공개 시각 |
| `created_at` | timestamp with time zone | NO | clock_timestamp() | 생성 시각 |
| `updated_at` | timestamp with time zone | NO | clock_timestamp() | 수정 시각, 자동 갱신 |

## 관리자 검토 — `admin_review`

| 컬럼 | PostgreSQL 자료형 | NULL 허용 | 기본값 | 설명 |
|---|---|---|---|---|
| `id` | bigint | NO | IDENTITY (자동 증가) | 기본키, 자동 ID |
| `response_id` | bigint | NO | — | 답변 ID |
| `admin_id` | bigint | NO | — | 관리자 ID |
| `original_category` | text | NO | — | AI 원본 유형 |
| `modified_category` | text | NO | — | 검토 후 유형 |
| `original_intent` | text | NO | — | AI 원본 의도 |
| `modified_intent` | text | NO | — | 검토 후 의도 |
| `original_urgency` | text | NO | — | AI 원본 긴급도 |
| `modified_urgency` | text | NO | — | 검토 후 긴급도 |
| `original_response` | text | NO | — | AI 원본 답변 |
| `modified_response` | text | NO | — | 검토 후 답변 |
| `approved` | boolean | NO | — | 승인 여부 |
| `use_for_training` | boolean | NO | false | 학습 후보 표시 |
| `reviewed_at` | timestamp with time zone | NO | clock_timestamp() | 검토 시각 |
| `remark` | text | YES | — | 관리자 메모 |

## 정책 문서 버전 — `policy_document`

| 컬럼 | PostgreSQL 자료형 | NULL 허용 | 기본값 | 설명 |
|---|---|---|---|---|
| `id` | bigint | NO | IDENTITY (자동 증가) | 기본키, 자동 ID |
| `document_key` | text | NO | — | 문서의 고정 식별자 |
| `title` | text | NO | — | 제목 |
| `category` | text | YES | — | 카테고리 |
| `content` | text | NO | — | 본문 |
| `source_file` | text | YES | — | 원본 파일 위치/이름 |
| `version` | text | NO | — | 문서 버전 |
| `is_active` | boolean | NO | true | 활성 여부 |
| `created_at` | timestamp with time zone | NO | clock_timestamp() | 생성 시각 |

## 정책 청크 — `policy_chunk`

| 컬럼 | PostgreSQL 자료형 | NULL 허용 | 기본값 | 설명 |
|---|---|---|---|---|
| `id` | bigint | NO | IDENTITY (자동 증가) | 기본키, 자동 ID |
| `policy_document_id` | bigint | NO | — | 정책 문서 ID |
| `chunk_text` | text | NO | — | 청크 본문 |
| `chunk_order` | integer | NO | — | 문서 내 청크 순서, 0부터 |
| `category` | text | YES | — | 카테고리 |
| `section` | text | YES | — | 정책 절/소제목 |
| `page_number` | integer | YES | — | 원문 페이지 |
| `embedding_id` | text | YES | — | 벡터 저장소의 ID |
| `vector_collection` | text | YES | — | 벡터 컬렉션 식별자 |
| `embedding_model` | text | YES | — | 임베딩 모델 |
| `created_at` | timestamp with time zone | NO | clock_timestamp() | 생성 시각 |

## 검색된 정책 근거 — `retrieved_policy`

| 컬럼 | PostgreSQL 자료형 | NULL 허용 | 기본값 | 설명 |
|---|---|---|---|---|
| `id` | bigint | NO | IDENTITY (자동 증가) | 기본키, 자동 ID |
| `response_id` | bigint | NO | — | 답변 ID |
| `policy_chunk_id` | bigint | NO | — | 청크 ID |
| `similarity_score` | double precision | YES | — | 검색 점수, 확률 아님 |
| `score_metric` | text | NO | — | 점수 종류·방향 식별 |
| `rank` | integer | NO | — | 검색 순위, 1부터 |
| `used_in_prompt` | boolean | NO | true | 프롬프트에 실제 포함 여부 |
| `created_at` | timestamp with time zone | NO | clock_timestamp() | 생성 시각 |

## 고객 피드백 — `feedback`

| 컬럼 | PostgreSQL 자료형 | NULL 허용 | 기본값 | 설명 |
|---|---|---|---|---|
| `id` | bigint | NO | IDENTITY (자동 증가) | 기본키, 자동 ID |
| `response_id` | bigint | NO | — | 답변 ID |
| `rating` | text | NO | — | 만족/불만족 |
| `comment` | text | YES | — | 고객 의견 |
| `created_at` | timestamp with time zone | NO | clock_timestamp() | 생성 시각 |

## 핵심 연결 제약

- inquiry(conversation_id, customer_id) → conversation(id, customer_id)로 대화방 소유자를 검사합니다.
- inquiry(order_id, customer_id) → orders(id, customer_id)로 주문 소유자를 검사합니다. order_id는 NULL 허용입니다.
- ai_response(analysis_id, inquiry_id) → ai_analysis(id, inquiry_id)로 다른 문의의 분석을 연결하는 것을 막습니다.
- 나머지 FK는 해당 *_id 컬럼이 부모 테이블 id를 참조합니다. 삭제는 기본 NO ACTION입니다.
- 고객 로그인 권한과 조회 권한은 이 FK만으로 해결되지 않으며 애플리케이션에서 검사합니다.