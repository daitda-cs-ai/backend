-- 전용 샘플 DB에서 실행하세요. 성공하면 변경을 ROLLBACK합니다.
-- 시퀀스 번호는 PostgreSQL 특성상 롤백해도 일부 건너뛸 수 있습니다.
BEGIN;
SET LOCAL search_path TO cs_chatbot, public;
DO $$
DECLARE blocked boolean; new_id bigint; old_time timestamptz; test_admin bigint;
BEGIN
 IF (SELECT count(*) FROM chat_history WHERE conversation_id=1 AND customer_id=1) <> 3 THEN
  RAISE EXCEPTION 'Fresh demo DB required: expected 3 visible chat rows'; END IF;
 IF EXISTS(SELECT 1 FROM chat_history WHERE conversation_id=1 AND customer_id=2) THEN
  RAISE EXCEPTION 'Customer filter failed'; END IF;
 INSERT INTO customer(name) VALUES ('identity test') RETURNING id INTO new_id;
 IF new_id <= 2 THEN RAISE EXCEPTION 'Identity sequence not synchronized'; END IF;
 SELECT updated_at INTO old_time FROM customer WHERE id=1;
 UPDATE customer SET name='temporary name' WHERE id=1;
 IF (SELECT updated_at FROM customer WHERE id=1) <= old_time THEN RAISE EXCEPTION 'updated_at not updated'; END IF;

 blocked := false;
 BEGIN
  INSERT INTO inquiry(inquiry_no,conversation_id,customer_id,order_id,content) VALUES ('BAD-ORDER',1,1,2,'test');
 EXCEPTION WHEN integrity_constraint_violation THEN blocked := true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'FAILED: 타인 주문 연결'; END IF;

 blocked := false;
 BEGIN
  INSERT INTO inquiry(inquiry_no,conversation_id,customer_id,content) VALUES ('BAD-CONV',1,2,'test');
 EXCEPTION WHEN integrity_constraint_violation THEN blocked := true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'FAILED: 타인 대화방 연결'; END IF;

 blocked := false;
 BEGIN
  INSERT INTO feedback(response_id,rating) VALUES (2,'SATISFIED');
 EXCEPTION WHEN integrity_constraint_violation THEN blocked := true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'FAILED: 미전송 답변 피드백'; END IF;

 blocked := false;
 BEGIN
  UPDATE ai_response SET status='SENT',sent_at=clock_timestamp(),final_response_text='test' WHERE id=2;
 EXCEPTION WHEN integrity_constraint_violation THEN blocked := true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'FAILED: 미승인 수동 전송'; END IF;

 blocked := false;
 BEGIN
  UPDATE ai_response SET status='SENT',sent_at=clock_timestamp(),final_response_text=response_text,sent_automatically=TRUE WHERE id=2;
 EXCEPTION WHEN integrity_constraint_violation THEN blocked := true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'FAILED: 허용되지 않은 자동 전송'; END IF;

 blocked := false;
 BEGIN
  UPDATE ai_response SET final_response_text='changed' WHERE id=1;
 EXCEPTION WHEN integrity_constraint_violation THEN blocked := true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'FAILED: 전송 답변 수정'; END IF;

 blocked := false;
 BEGIN
  UPDATE ai_response SET response_text='changed' WHERE id=2;
 EXCEPTION WHEN integrity_constraint_violation THEN blocked := true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'FAILED: 원본 AI 답변 수정'; END IF;

 blocked := false;
 BEGIN
  INSERT INTO order_item(order_id,product_id,product_name,quantity,price,amount) VALUES (1,1,'test',2,100,150);
 EXCEPTION WHEN integrity_constraint_violation THEN blocked := true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'FAILED: 주문 상세 금액 오류'; END IF;

 blocked := false;
 BEGIN
  INSERT INTO policy_document(document_key,title,content,version) VALUES ('demo-refund','t','t','v2');
 EXCEPTION WHEN integrity_constraint_violation THEN blocked := true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'FAILED: 중복 활성 정책'; END IF;

 blocked := false;
 BEGIN
  INSERT INTO ai_analysis(inquiry_id,category,intent,intent_confidence,decision_rule_version,analysis_model) VALUES (2,'R','I',1.1,'test','test');
 EXCEPTION WHEN integrity_constraint_violation THEN blocked := true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'FAILED: 범위 밖 신뢰도'; END IF;

 blocked := false;
 BEGIN
  UPDATE policy_chunk SET chunk_text='changed' WHERE id=1;
 EXCEPTION WHEN integrity_constraint_violation THEN blocked := true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'FAILED: 정책 청크 덮어쓰기'; END IF;

 blocked := false;
 BEGIN
  INSERT INTO ai_response(inquiry_id,analysis_id,response_text,response_language,generation_model,prompt_version,final_response_text,status,sent_automatically,sent_at) VALUES (1,1,'x','ko','t','t','x','SENT',TRUE,clock_timestamp());
 EXCEPTION WHEN integrity_constraint_violation THEN blocked := true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'FAILED: 중복 답변 전송'; END IF;

 -- 비활성 관리자 검토 차단
 blocked := false;
 BEGIN
  INSERT INTO admin_review(response_id,admin_id,original_category,modified_category,original_intent,modified_intent,original_urgency,modified_urgency,original_response,modified_response,approved)
  SELECT r.id,1,a.category,a.category,a.intent,a.intent,a.urgency,a.urgency,r.response_text,'승인 문구',TRUE
  FROM ai_response r JOIN ai_analysis a ON a.id=r.analysis_id WHERE r.id=2;
 EXCEPTION WHEN check_violation THEN blocked := true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'Inactive reviewer accepted'; END IF;
 -- 테스트용 계정은 트랜잭션 종료 시 사라집니다. 로그인 구현은 포함하지 않습니다.
 INSERT INTO admin_user(login_id,password_hash,name) VALUES ('verify_only','!NO_LOGIN!','검증 전용') RETURNING id INTO test_admin;
 INSERT INTO admin_review(response_id,admin_id,original_category,modified_category,original_intent,modified_intent,original_urgency,modified_urgency,original_response,modified_response,approved)
 SELECT r.id,test_admin,a.category,a.category,a.intent,a.intent,a.urgency,a.urgency,r.response_text,'승인 문구',TRUE
 FROM ai_response r JOIN ai_analysis a ON a.id=r.analysis_id WHERE r.id=2;
 blocked := false;
 BEGIN
  UPDATE ai_response SET status='SENT',sent_at=clock_timestamp(),final_response_text='다른 문구' WHERE id=2;
 EXCEPTION WHEN check_violation THEN blocked := true; END;
 IF NOT blocked THEN RAISE EXCEPTION 'Mismatched review text accepted'; END IF;
 UPDATE ai_response SET status='SENT',sent_at=clock_timestamp(),final_response_text='승인 문구' WHERE id=2;
 IF (SELECT status FROM inquiry WHERE id=2) <> 'COMPLETED' THEN RAISE EXCEPTION 'Inquiry status not synchronized'; END IF;
 IF (SELECT count(*) FROM chat_history WHERE customer_id=1 AND conversation_id=1) <> 4 THEN RAISE EXCEPTION 'Approved answer missing'; END IF;
 RAISE NOTICE 'PASS: 14 rejection cases + identity, timestamp, chat visibility and manual approval';
END;
$$;
ROLLBACK;
