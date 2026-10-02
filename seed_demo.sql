-- 모두 가상 데이터. 실제 정책/계정/택배 조회에 사용하지 마세요.
BEGIN;
SET LOCAL search_path TO cs_chatbot, public;
INSERT INTO customer(id,name,email,privacy_agreed,privacy_agreed_at)
VALUES (1,'테스트고객','demo@example.invalid',TRUE,CURRENT_TIMESTAMP),
       (2,'테스트고객2','demo2@example.invalid',TRUE,CURRENT_TIMESTAMP);
-- 로그인 불가능한 비활성 샘플 관리자입니다.
INSERT INTO admin_user(id,login_id,password_hash,name,is_active)
VALUES (1,'demo_admin','!DISABLED_DEMO_ACCOUNT!','샘플관리자',FALSE);
INSERT INTO product(id,product_name,price,stock_quantity) VALUES (1,'샘플 머그컵',12000,10);
INSERT INTO orders(id,order_no,customer_id,status,total_amount)
VALUES (1,'DEMO-ORDER-001',1,'SHIPPED',22000),(2,'DEMO-ORDER-002',2,'PENDING',12000);
INSERT INTO order_item(order_id,product_id,product_name,product_option,quantity,price,discount_amount,amount)
VALUES (1,1,'샘플 머그컵','흰색',2,12000,2000,22000),(2,1,'샘플 머그컵','파랑',1,12000,0,12000);
INSERT INTO payment(order_id,payment_method,payment_status,amount,transaction_id,paid_at)
VALUES (1,'CREDIT_CARD','COMPLETED',22000,'DEMO-PAY-001',CURRENT_TIMESTAMP);
INSERT INTO shipping(order_id,recipient_name,address,delivery_city,carrier_name,tracking_number,status,shipped_at)
VALUES (1,'테스트고객','가상 배송지','서울','가상택배','DEMO-TRACK-001','SHIPPING',CURRENT_TIMESTAMP);
INSERT INTO conversation(id,customer_id,title) VALUES (1,1,'배송 및 정책 문의');
INSERT INTO inquiry(id,inquiry_no,conversation_id,customer_id,order_id,content,detected_language,status)
VALUES (1,'DEMO-INQ-001',1,1,1,'내 주문 배송 상태 알려줘','ko','AUTO_ANSWERED'),
       (2,'DEMO-INQ-002',1,1,NULL,'환불 조건을 알려줘','ko','REVIEW_PENDING');
INSERT INTO ai_analysis(id,inquiry_id,category,intent,intent_confidence,auto_response_allowed,decision_reason,decision_rule_version,analysis_model)
VALUES (1,1,'ORDER','주문 배송 조회',0.92,TRUE,'가상 실습 점수. 본인 주문 조회 성공 가정','demo-v1','DEMO-CLASSIFIER'),
       (2,2,'REFUND','환불 조건 문의',0.51,FALSE,'관리자 검토가 필요한 가상 사례','demo-v1','DEMO-CLASSIFIER');
INSERT INTO policy_document(id,document_key,title,category,content,version)
VALUES (1,'demo-refund','가상 환불 정책','REFUND','실습용 문구: 환불 조건은 상품 상태와 주문 정보를 확인하여 안내합니다.','demo-v1');
INSERT INTO policy_chunk(id,policy_document_id,chunk_text,chunk_order,section)
VALUES (1,1,'실습용 문구: 환불 조건은 상품 상태와 주문 정보를 확인하여 안내합니다.',0,'환불 조건');
INSERT INTO ai_response(id,inquiry_id,analysis_id,response_text,response_language,generation_model,prompt_version,final_response_text,status,sent_automatically,sent_at)
VALUES (1,1,1,'주문 DEMO-ORDER-001은 배송 중입니다.','ko','DEMO-LLM','demo-v1','주문 DEMO-ORDER-001은 배송 중입니다.','SENT',TRUE,CURRENT_TIMESTAMP);
INSERT INTO ai_response(id,inquiry_id,analysis_id,response_text,response_language,generation_model,prompt_version,status)
VALUES (2,2,2,'상품 상태와 주문 정보를 확인한 뒤 환불 조건을 안내하겠습니다.','ko','DEMO-LLM','demo-v1','REVIEW_PENDING');
INSERT INTO retrieved_policy(response_id,policy_chunk_id,similarity_score,score_metric,rank)
VALUES (2,1,0.76,'demo_cosine_similarity',1);
INSERT INTO feedback(response_id,rating,comment) VALUES (1,'SATISFIED','가상 피드백');
-- 명시적인 샘플 ID 적재 후 IDENTITY 시퀀스를 맞춥니다.
DO $$
DECLARE t text; seq text; next_id bigint;
BEGIN
 FOR t IN SELECT tablename FROM pg_tables WHERE schemaname='cs_chatbot' LOOP
  seq := pg_get_serial_sequence(format('cs_chatbot.%I',t),'id');
  IF seq IS NOT NULL THEN
   EXECUTE format('SELECT COALESCE(MAX(id),0)+1 FROM cs_chatbot.%I',t) INTO next_id;
   PERFORM setval(seq::regclass,next_id,false);
  END IF;
 END LOOP;
END;
$$;
COMMIT;
