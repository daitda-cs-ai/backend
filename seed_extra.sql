-- 가상 확장 데이터. 먼저 schema.sql과 seed_demo.sql을 실행하세요.
-- 반복 적재는 차단합니다. 실제 개인정보/정책/택배 정보가 아닙니다.
BEGIN;
SET LOCAL search_path TO cs_chatbot, public;
DO $$
DECLARE
 c_id bigint; conv_id bigint; o_id bigint; q_id bigint; a_id bigint; r_id bigint;
 admin_id_value bigint; doc_id bigint; chunk_id_value bigint;
 product_ids bigint[] := '{}'; order_ids bigint[] := '{}'; chunk_ids bigint[] := '{}';
 i integer; j integer; k integer; n integer; p1 integer; p2 integer;
 order_state text; answer text; order_no_value text; final_text text;
 policy_text text := '가상 실습 정책: 환불 접수 후 주문 및 상품 상태를 확인하여 처리 가능 여부를 안내합니다.';
BEGIN
 IF NOT EXISTS (SELECT 1 FROM customer WHERE email='demo@example.invalid') THEN
  RAISE EXCEPTION '먼저 기본 seed_demo.sql을 적재하세요';
 END IF;
 IF EXISTS (SELECT 1 FROM customer WHERE email='extra001@example.invalid') THEN
  RAISE EXCEPTION '확장 더미데이터가 이미 있습니다. 중복 적재하지 않습니다.';
 END IF;
 INSERT INTO admin_user(login_id,password_hash,name,is_active)
 VALUES ('extra_demo_admin','!DISABLED_LOGIN_SAMPLE!','가상검토담당자',TRUE)
 RETURNING id INTO admin_id_value;
 FOR i IN 1..12 LOOP
  INSERT INTO product(product_name,description,category,brand,price,stock_quantity)
  VALUES ('가상상품 '||lpad(i::text,2,'0'),'외부 판매 상품이 아닌 실습용 상품','생활용품','실습브랜드',10000+i*500,50+i)
  RETURNING id INTO o_id;
  product_ids := array_append(product_ids,o_id);
 END LOOP;
 FOR i IN 1..3 LOOP
  INSERT INTO policy_document(document_key,title,category,content,version)
  VALUES ('extra-policy-'||i,'가상 실습 정책 '||i,'REFUND',policy_text,'demo-v1') RETURNING id INTO doc_id;
  FOR j IN 0..1 LOOP
   INSERT INTO policy_chunk(policy_document_id,chunk_text,chunk_order,section)
   VALUES (doc_id,CASE WHEN j=0 THEN policy_text ELSE '가상 실습 정책: 안내가 불명확하면 관리자에게 문의를 전달합니다.' END,j,'가상 조항 '||(j+1))
   RETURNING id INTO chunk_id_value;
   IF j=0 THEN chunk_ids := array_append(chunk_ids,chunk_id_value); END IF;
  END LOOP;
 END LOOP;
 FOR i IN 1..30 LOOP
  INSERT INTO customer(name,email,privacy_agreed,privacy_agreed_at)
  VALUES ('가상고객 '||lpad(i::text,3,'0'),'extra'||lpad(i::text,3,'0')||'@example.invalid',TRUE,clock_timestamp()) RETURNING id INTO c_id;
  order_ids := '{}';
  FOR j IN 1..2 LOOP
   n := (i-1)*2+j;
   order_state := (ARRAY['PENDING','PAID','SHIPPED','DELIVERED','CANCELED'])[((n-1)%5)+1];
   p1 := ((n-1)%12)+1; p2 := (n%12)+1;
   order_no_value := 'EXTRA-ORDER-'||lpad(n::text,3,'0');
   INSERT INTO orders(order_no,customer_id,order_date,status,total_amount)
   VALUES (order_no_value,c_id,clock_timestamp()-interval '10 days',order_state,20000+(p1+p2)*500) RETURNING id INTO o_id;
   order_ids := array_append(order_ids,o_id);
   INSERT INTO order_item(order_id,product_id,product_name,product_option,quantity,price,amount)
   SELECT o_id,id,product_name,'기본 옵션',1,price,price FROM product WHERE id IN(product_ids[p1],product_ids[p2]);
   INSERT INTO payment(order_id,payment_method,payment_status,amount,transaction_id,paid_at)
   VALUES (o_id,(ARRAY['BANK_TRANSFER','CREDIT_CARD','EASY_PAY'])[((n-1)%3)+1],
    CASE WHEN order_state='PENDING' THEN 'PENDING' WHEN order_state='CANCELED' THEN 'REFUNDED' ELSE 'COMPLETED' END,
    20000+(p1+p2)*500,CASE WHEN order_state='PENDING' THEN NULL ELSE 'EXTRA-PAY-'||n END,
    CASE WHEN order_state='PENDING' THEN NULL ELSE clock_timestamp()-interval '9 days' END);
   IF order_state IN ('PAID','SHIPPED','DELIVERED') THEN
    INSERT INTO shipping(order_id,recipient_name,address,delivery_city,carrier_name,tracking_number,status,shipped_at,delivered_at)
    VALUES (o_id,'가상수령인 '||i,'실존하지 않는 연습용 배송지 '||i,'가상도시','가상택배',
     CASE WHEN order_state='PAID' THEN NULL ELSE 'EXTRA-TRACK-'||n END,
     CASE order_state WHEN 'PAID' THEN 'PREPARING' WHEN 'SHIPPED' THEN 'SHIPPING' ELSE 'DELIVERED' END,
     CASE WHEN order_state='PAID' THEN NULL ELSE clock_timestamp()-interval '5 days' END,
     CASE WHEN order_state='DELIVERED' THEN clock_timestamp()-interval '2 days' ELSE NULL END);
   END IF;
   IF order_state='CANCELED' THEN
    INSERT INTO refund(order_id,refund_reason,refund_amount,refund_status,requested_at,processed_at)
    VALUES (o_id,'가상 실습: 고객 요청 취소',20000+(p1+p2)*500,'COMPLETED',clock_timestamp()-interval '3 days',clock_timestamp()-interval '2 days');
   END IF;
  END LOOP;
  INSERT INTO conversation(customer_id,title) VALUES (c_id,'확장 실습 대화방 '||i) RETURNING id INTO conv_id;
  FOR k IN 1..3 LOOP
   INSERT INTO inquiry(inquiry_no,conversation_id,customer_id,order_id,content,detected_language,status)
   VALUES ('EXTRA-INQ-'||lpad(i::text,3,'0')||'-'||k,conv_id,c_id,CASE WHEN k=1 THEN order_ids[1] ELSE NULL END,
    CASE k WHEN 1 THEN '내 주문의 현재 상태를 알려주세요.' WHEN 2 THEN '환불 신청 시 어떤 확인을 받나요?' ELSE '안내가 불명확해서 담당자 확인을 부탁드립니다.' END,
    'ko',CASE WHEN k=1 THEN 'PROCESSING' ELSE 'REVIEW_PENDING' END) RETURNING id INTO q_id;
   INSERT INTO ai_analysis(inquiry_id,category,intent,intent_confidence,auto_response_allowed,decision_reason,decision_rule_version,analysis_model)
   VALUES(q_id,CASE WHEN k=1 THEN 'ORDER' WHEN k=2 THEN 'REFUND' ELSE 'CONTACT' END,
    CASE WHEN k=1 THEN '주문 상태 문의' WHEN k=2 THEN '환불 조건 문의' ELSE '고객 서비스 문의' END,
    CASE WHEN k=1 THEN 0.93 WHEN k=2 THEN 0.65 ELSE 0.40 END,k=1,'가상 실습용 판단값. 실측 모델 점수가 아님','extra-demo-v1','DEMO-CLASSIFIER') RETURNING id INTO a_id;
   IF k=1 THEN
    SELECT '주문 '||order_no||'의 상태는 '||status||'입니다.' INTO answer FROM orders WHERE id=order_ids[1];
   ELSIF k=2 THEN answer := '가상 실습 정책에 따라 주문과 상품 상태 확인 후 환불 가능 여부를 안내합니다.';
   ELSE answer := '담당자가 문의 내용을 확인하겠습니다.';
   END IF;
   INSERT INTO ai_response(inquiry_id,analysis_id,response_text,response_language,generation_model,adapter_version,prompt_version,status,final_response_text,sent_at,sent_automatically)
   VALUES(q_id,a_id,answer,'ko','DEMO-LLM','extra-demo-adapter','extra-demo-v1',CASE WHEN k=1 THEN 'SENT' ELSE 'REVIEW_PENDING' END,
    CASE WHEN k=1 THEN answer ELSE NULL END,CASE WHEN k=1 THEN clock_timestamp() ELSE NULL END,k=1) RETURNING id INTO r_id;
   IF k>1 THEN
    INSERT INTO retrieved_policy(response_id,policy_chunk_id,similarity_score,score_metric,rank)
    VALUES (r_id,chunk_ids[((i-1)%3)+1],0.76,'demo_cosine_similarity',1);
   END IF;
   IF k=2 THEN
    final_text := '가상 실습 안내: 환불 접수 후 주문 및 상품 상태를 확인하여 처리 가능 여부를 안내합니다.';
    INSERT INTO admin_review(response_id,admin_id,original_category,modified_category,original_intent,modified_intent,original_urgency,modified_urgency,original_response,modified_response,approved,remark)
    VALUES(r_id,admin_id_value,'REFUND','REFUND','환불 조건 문의','환불 조건 문의','NORMAL','NORMAL',answer,final_text,TRUE,'실제 관리자 검토가 아닌 가상 승인 사례');
    UPDATE ai_response SET final_response_text=final_text,status='SENT',sent_at=clock_timestamp() WHERE id=r_id;
   END IF;
   IF k=1 AND i%2=0 THEN
    INSERT INTO feedback(response_id,rating,comment)
    VALUES(r_id,CASE WHEN i%4=0 THEN 'DISSATISFIED' ELSE 'SATISFIED' END,'가상 고객 평가');
   END IF;
  END LOOP;
 END LOOP;
END;
$$;
COMMIT;
