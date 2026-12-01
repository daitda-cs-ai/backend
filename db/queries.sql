-- 아래 숫자/문자열은 샘플 조회 값입니다. 실제 웹에서는 인증된 ID를 매개변수로 전달하세요.
SET search_path TO cs_chatbot, public;
-- 고객 ID는 실제 웹서비스에서 반드시 서버 인증 세션에서 전달합니다.
-- 이 파일은 개별 쿼리 예시이며 전체를 일괄 실행하는 파일이 아닙니다.

-- 1. 대화방 내 채팅 내역: 초안/검토 대기 답변 제외
SELECT role, content, occurred_at
FROM chat_history
WHERE customer_id = 1 AND conversation_id = 1
ORDER BY occurred_at, inquiry_id, event_order, event_id;

-- 2. 본인 주문 배송 상태
SELECT o.order_no, o.status AS order_status, s.status AS shipping_status,
       s.carrier_name, s.tracking_number, s.estimated_delivery_date
FROM orders o LEFT JOIN shipping s ON s.order_id = o.id
WHERE o.customer_id = 1 AND o.order_no = 'DEMO-ORDER-001';

-- 3. 관리자 검토 대기 목록: 문의마다 가장 최근 답변
SELECT q.id AS inquiry_id, c.name, q.content, q.detected_language,
       a.category, a.intent, a.intent_confidence, a.urgency,
       r.id AS response_id, r.response_text
FROM inquiry q
JOIN customer c ON c.id = q.customer_id
JOIN ai_response r ON r.id = (SELECT MAX(id) FROM ai_response WHERE inquiry_id = q.id)
JOIN ai_analysis a ON a.id = r.analysis_id
WHERE q.status = 'REVIEW_PENDING' AND r.status = 'REVIEW_PENDING'
ORDER BY q.created_at, q.id;

-- 4. 답변 생성 당시 사용한 정책 근거
SELECT p.title, p.version, c.section, c.page_number, c.chunk_text,
       rp.similarity_score, rp.score_metric, rp.rank, rp.used_in_prompt
FROM retrieved_policy rp
JOIN policy_chunk c ON c.id = rp.policy_chunk_id
JOIN policy_document p ON p.id = c.policy_document_id
WHERE rp.response_id = 2
ORDER BY rp.rank;

-- 5. 전송된 답변의 최신 승인 검토 중 학습 후보로 표시한 행
-- 바로 학습에 투입하지 않고 개인정보 제거/의도 검수/기존 분할 중복 검사 후 내보냅니다.
SELECT q.content AS instruction, ar.modified_category AS category,
       ar.modified_intent AS intent, ar.modified_response AS response
FROM admin_review ar
JOIN ai_response r ON r.id = ar.response_id
JOIN inquiry q ON q.id = r.inquiry_id
WHERE ar.id = (SELECT MAX(id) FROM admin_review WHERE response_id = r.id)
  AND ar.approved = TRUE AND ar.use_for_training = TRUE AND r.status = 'SENT';
