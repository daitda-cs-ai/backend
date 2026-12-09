-- 가상 확장 데이터. 먼저 schema.sql과 seed_demo.sql을 실행하세요.
-- 반복 적재는 차단합니다. 실제 개인정보/정책/택배 정보가 아닙니다.
-- 주문·배송·결제·반품 상황은 운영정책 v2(ai-server data/policy)의 규칙에 맞춰 만들었습니다.
-- 날짜는 모두 '적재하는 시각 기준 며칠 전'이라 언제 적재해도 반품 기한(7일) 계산이 같게 나옵니다.
BEGIN;
SET LOCAL search_path TO cs_chatbot, public;
DO $$
DECLARE
 c_id bigint; conv_id bigint; o_id bigint; q_id bigint; a_id bigint; r_id bigint;
 admin_id_value bigint; doc_id bigint; chunk_id_value bigint; p_id bigint;
 product_ids bigint[] := '{}'; order_ids bigint[] := '{}'; chunk_ids bigint[] := '{}';
 i integer; j integer; k integer; n integer; p1 integer; p2 integer; d integer; delivered_days integer;
 order_state text; answer text; order_no_value text; final_text text;
 ship_method text; pay_method text; pay_status text; amount_value bigint; price_value bigint;
 now_ts timestamptz := clock_timestamp(); order_ts timestamptz; delivered_ts timestamptz;
 rec record;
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

 -- 확장 고객 30명 × 주문 2건 = 60건 (관리자 대시보드·평가용)
 FOR i IN 1..30 LOOP
  INSERT INTO customer(name,email,privacy_agreed,privacy_agreed_at)
  VALUES ('가상고객 '||lpad(i::text,3,'0'),'extra'||lpad(i::text,3,'0')||'@example.invalid',TRUE,clock_timestamp()) RETURNING id INTO c_id;
  order_ids := '{}';
  FOR j IN 1..2 LOOP
   n := (i-1)*2+j;
   d := (n-1)/6;   -- 같은 주문 상태 안에서 몇 번째인지 (0~9)
   order_state := (ARRAY['PENDING','PAID','PREPARING','SHIPPED','DELIVERED','CANCELED'])[((n-1)%6)+1];   -- 상태 6가지 각 10건
   p1 := ((n-1)%12)+1; p2 := (n%12)+1;
   amount_value := 20000+(p1+p2)*500;
   ship_method := (ARRAY['STANDARD','EXPRESS','PICKUP'])[(d%3)+1];
   IF order_state='SHIPPED' AND ship_method='PICKUP' THEN ship_method := 'STANDARD'; END IF;   -- 픽업은 '배송 중' 단계가 없음
   pay_method := (ARRAY['BANK_TRANSFER','CREDIT_CARD','EASY_PAY'])[((d+n)%3)+1];
   -- 배송 완료 주문 10건의 받은 날 (며칠 전). 7일 이내 6건, 7일 지남 4건
   delivered_days := (ARRAY[2,3,5,6,4,10,12,15,9,1])[d+1];
   order_ts := now_ts - CASE order_state
     WHEN 'PENDING' THEN interval '3 hours' WHEN 'PAID' THEN interval '1 day' WHEN 'PREPARING' THEN interval '2 days'
     WHEN 'SHIPPED' THEN interval '4 days' WHEN 'DELIVERED' THEN make_interval(days => delivered_days+4) ELSE interval '5 days' END;
   delivered_ts := now_ts - make_interval(days => delivered_days);
   pay_status := CASE
     WHEN order_state='PENDING' THEN CASE WHEN n%4=1 THEN 'FAILED' ELSE 'PENDING' END       -- 결제 실패 5건
     WHEN order_state='CANCELED' THEN CASE WHEN n%4=2 THEN 'CANCELED' ELSE 'REFUNDED' END   -- 취소 직후(환불 반영 대기) 5건 / 환불 완료 5건
     WHEN order_state='DELIVERED' AND d IN (4,8) THEN 'REFUNDED'                            -- 반품 환불 완료 2건
     ELSE 'COMPLETED' END;
   IF pay_status='FAILED' THEN pay_method := 'CREDIT_CARD'; END IF;   -- 승인 거절은 카드 결제에서 생김
   order_no_value := 'EXTRA-ORDER-'||lpad(n::text,3,'0');
   INSERT INTO orders(order_no,customer_id,order_date,status,total_amount)
   VALUES (order_no_value,c_id,order_ts,order_state,amount_value) RETURNING id INTO o_id;
   order_ids := array_append(order_ids,o_id);
   INSERT INTO order_item(order_id,product_id,product_name,product_option,quantity,price,amount)
   SELECT o_id,id,product_name,'기본 옵션',1,price,price FROM product WHERE id IN(product_ids[p1],product_ids[p2]);
   INSERT INTO payment(order_id,payment_method,payment_status,amount,transaction_id,paid_at,updated_at)
   VALUES (o_id,pay_method,pay_status,amount_value,
    CASE WHEN pay_status='PENDING' THEN NULL ELSE 'EXTRA-PAY-'||n END,
    CASE WHEN pay_status IN ('PENDING','FAILED') THEN NULL ELSE order_ts+interval '10 minutes' END,
    CASE pay_status WHEN 'CANCELED' THEN now_ts-interval '1 day' WHEN 'REFUNDED' THEN now_ts-interval '3 days' ELSE now_ts END);
   -- 취소한 주문의 환불은 refund에 넣지 않고 결제 상태(CANCELED/REFUNDED)로만 나타냄. refund는 반품 전용
   IF order_state IN ('PAID','PREPARING','SHIPPED','DELIVERED') THEN
    INSERT INTO shipping(order_id,recipient_name,address,delivery_city,shipping_method,carrier_name,tracking_number,
                         estimated_delivery_date,status,shipped_at,delivered_at)
    VALUES (o_id,'가상수령인 '||i,
     CASE WHEN ship_method='PICKUP' THEN '매장 픽업: 가상매장 '||((i-1)%3+1)||'호점' ELSE '실존하지 않는 연습용 배송지 '||i END,
     '가상도시',ship_method,
     CASE WHEN ship_method='PICKUP' THEN NULL ELSE '가상택배' END,
     CASE WHEN ship_method<>'PICKUP' AND order_state IN ('SHIPPED','DELIVERED') THEN 'EXTRA-TRACK-'||n ELSE NULL END,
     CASE WHEN order_state='DELIVERED' THEN delivered_ts::date
          WHEN order_state='SHIPPED' THEN now_ts::date+1
          ELSE GREATEST(order_ts::date + CASE ship_method WHEN 'EXPRESS' THEN 1 WHEN 'PICKUP' THEN 2 ELSE 5 END, now_ts::date+1) END,
     CASE order_state WHEN 'SHIPPED' THEN 'SHIPPING' WHEN 'DELIVERED' THEN 'DELIVERED' ELSE 'PREPARING' END,
     CASE WHEN order_state='SHIPPED' THEN now_ts-interval '1 day'
          WHEN order_state='DELIVERED' AND ship_method<>'PICKUP' THEN delivered_ts-interval '2 days' ELSE NULL END,
     CASE WHEN order_state='DELIVERED' THEN delivered_ts ELSE NULL END);
   END IF;
   -- 반품 5건 (배송 완료 주문 중 d = 0,2,4,6,8). 사유는 고객이 신청 때 고른 값
   IF order_state='DELIVERED' AND d%2=0 THEN
    INSERT INTO refund(order_id,refund_reason,refund_amount,refund_status,requested_at,processed_at)
    VALUES (o_id,
     (ARRAY['CHANGE_OF_MIND','DEFECT','CHANGE_OF_MIND','DEFECT','WRONG_ITEM'])[d/2+1],
     CASE WHEN d IN (0,4) THEN amount_value-6000 ELSE amount_value END,   -- 단순 변심은 왕복 배송비 6,000원 차감
     (ARRAY['REQUESTED','PROCESSING','COMPLETED','REJECTED','COMPLETED'])[d/2+1],
     now_ts - make_interval(days => (ARRAY[1,4,3,3,7])[d/2+1]),
     CASE WHEN d IN (4,6) THEN now_ts-interval '1 day' WHEN d=8 THEN now_ts-interval '3 days' ELSE NULL END);
    -- d=6: 받은 지 12일, 9일째에 하자로 신청 → 검품 결과 하자 아님 + 7일 지남 → 거절 (운영정책 4.6)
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

 -- 체험 고객 5명 (시연 원본). 같은 질문을 고객마다 하면 상황에 따라 답이 달라지는 것을 보여 줍니다.
 --  A 김민지: 방금 주문 / B 이준호: 배송 기다리는 중 / C 박서연: 막 받음·취소 / D 최유진: 반품 진행 중 / E 한도윤: 기한 지남·반품 거절
 INSERT INTO customer(name,email,privacy_agreed,privacy_agreed_at) VALUES
  ('김민지','persona-a@example.invalid',TRUE,now_ts),
  ('이준호','persona-b@example.invalid',TRUE,now_ts),
  ('박서연','persona-c@example.invalid',TRUE,now_ts),
  ('최유진','persona-d@example.invalid',TRUE,now_ts),
  ('한도윤','persona-e@example.invalid',TRUE,now_ts);
 INSERT INTO product(product_name,description,category,brand,price,stock_quantity) VALUES
  ('텀블러 500ml','체험용 가상 상품','주방','실습브랜드',18000,40),
  ('무선 이어폰','체험용 가상 상품','디지털','실습브랜드',59000,20),
  ('요가 매트','체험용 가상 상품','운동','실습브랜드',32000,30),
  ('블루투스 스피커','체험용 가상 상품','디지털','실습브랜드',45000,15),
  ('세라믹 머그컵 세트','체험용 가상 상품','주방','실습브랜드',24000,25),
  ('린넨 셔츠','체험용 가상 상품','의류','실습브랜드',39000,35),
  ('핸드크림 세트','체험용 가상 상품','뷰티','실습브랜드',21000,50);
 FOR rec IN SELECT * FROM (VALUES
  -- 고객,      주문번호,         상품,               옵션,     주문 상태,    결제 수단,       결제 상태,  주문 시각,  배송 방법,  받은 날,   반품 상태,    반품 사유,        반품 신청,  반품 처리
  ('persona-a','PERSONA-A-01','텀블러 500ml',     '블랙',   'PENDING',   'BANK_TRANSFER','PENDING',  '2 hours', NULL,       NULL,      NULL,         NULL,             NULL,      NULL),
  ('persona-a','PERSONA-A-02','무선 이어폰',       '화이트', 'PENDING',   'CREDIT_CARD',  'FAILED',   '1 hour',  NULL,       NULL,      NULL,         NULL,             NULL,      NULL),
  ('persona-a','PERSONA-A-03','요가 매트',         '퍼플',   'PAID',      'CREDIT_CARD',  'COMPLETED','3 hours', 'STANDARD', NULL,      NULL,         NULL,             NULL,      NULL),
  ('persona-b','PERSONA-B-01','블루투스 스피커',   '네이비', 'PREPARING', 'EASY_PAY',     'COMPLETED','1 day',   'EXPRESS',  NULL,      NULL,         NULL,             NULL,      NULL),
  ('persona-b','PERSONA-B-02','세라믹 머그컵 세트','화이트', 'SHIPPED',   'CREDIT_CARD',  'COMPLETED','3 days',  'STANDARD', NULL,      NULL,         NULL,             NULL,      NULL),
  ('persona-c','PERSONA-C-01','린넨 셔츠',         'M',      'DELIVERED', 'CREDIT_CARD',  'COMPLETED','7 days',  'STANDARD', '3 days',  NULL,         NULL,             NULL,      NULL),
  ('persona-c','PERSONA-C-02','핸드크림 세트',     '기본',   'DELIVERED', 'EASY_PAY',     'COMPLETED','4 days',  'PICKUP',   '2 days',  NULL,         NULL,             NULL,      NULL),
  ('persona-c','PERSONA-C-03','무선 이어폰',       '블랙',   'CANCELED',  'CREDIT_CARD',  'CANCELED', '2 days',  NULL,       NULL,      NULL,         NULL,             NULL,      NULL),
  ('persona-d','PERSONA-D-01','요가 매트',         '그린',   'DELIVERED', 'CREDIT_CARD',  'COMPLETED','8 days',  'STANDARD', '4 days',  'REQUESTED',  'CHANGE_OF_MIND', '1 day',   NULL),
  ('persona-d','PERSONA-D-02','블루투스 스피커',   '블랙',   'DELIVERED', 'EASY_PAY',     'COMPLETED','11 days', 'EXPRESS',  '8 days',  'PROCESSING', 'DEFECT',         '5 days',  NULL),
  ('persona-d','PERSONA-D-03','린넨 셔츠',         'S',      'DELIVERED', 'CREDIT_CARD',  'REFUNDED', '13 days', 'STANDARD', '9 days',  'COMPLETED',  'CHANGE_OF_MIND', '8 days',  '3 days'),
  ('persona-e','PERSONA-E-01','텀블러 500ml',      '실버',   'DELIVERED', 'BANK_TRANSFER','COMPLETED','14 days', 'STANDARD', '10 days', NULL,         NULL,             NULL,      NULL),
  ('persona-e','PERSONA-E-02','린넨 셔츠',         'L',      'DELIVERED', 'BANK_TRANSFER','COMPLETED','16 days', 'STANDARD', '12 days', 'REJECTED',   'DEFECT',         '3 days',  '1 day')
 ) AS t(who,order_no,product_name,product_option,order_status,pay_method,pay_status,ordered_ago,ship_method,delivered_ago,refund_status,refund_reason,refund_req_ago,refund_done_ago)
 LOOP
  SELECT id INTO c_id FROM customer WHERE email=rec.who||'@example.invalid';
  SELECT id,price INTO p_id,price_value FROM product WHERE product_name=rec.product_name AND description='체험용 가상 상품';
  order_ts := now_ts - rec.ordered_ago::interval;
  delivered_ts := now_ts - rec.delivered_ago::interval;   -- 받지 않은 주문은 NULL
  INSERT INTO orders(order_no,customer_id,order_date,status,total_amount)
  VALUES (rec.order_no,c_id,order_ts,rec.order_status,price_value) RETURNING id INTO o_id;
  INSERT INTO order_item(order_id,product_id,product_name,product_option,quantity,price,amount)
  VALUES (o_id,p_id,rec.product_name,rec.product_option,1,price_value,price_value);
  INSERT INTO payment(order_id,payment_method,payment_status,amount,transaction_id,paid_at,updated_at)
  VALUES (o_id,rec.pay_method,rec.pay_status,price_value,
   CASE WHEN rec.pay_status='PENDING' THEN NULL ELSE rec.order_no||'-PAY' END,
   CASE WHEN rec.pay_status IN ('PENDING','FAILED') THEN NULL ELSE order_ts+interval '5 minutes' END,
   CASE rec.pay_status WHEN 'CANCELED' THEN now_ts-interval '1 day' WHEN 'REFUNDED' THEN now_ts-rec.refund_done_ago::interval ELSE now_ts END);
  IF rec.ship_method IS NOT NULL THEN
   INSERT INTO shipping(order_id,recipient_name,recipient_phone,address,delivery_city,shipping_method,carrier_name,tracking_number,
                        estimated_delivery_date,status,shipped_at,delivered_at)
   VALUES (o_id,(SELECT name FROM customer WHERE id=c_id),'010-0000-0000',
    CASE WHEN rec.ship_method='PICKUP' THEN '매장 픽업: 가상매장 강남점' ELSE '실존하지 않는 연습용 배송지 '||rec.order_no END,
    '가상도시',rec.ship_method,
    CASE WHEN rec.ship_method='PICKUP' THEN NULL ELSE '가상택배' END,
    CASE WHEN rec.ship_method<>'PICKUP' AND rec.order_status IN ('SHIPPED','DELIVERED') THEN rec.order_no||'-TRACK' ELSE NULL END,
    CASE WHEN rec.order_status='DELIVERED' THEN delivered_ts::date
         WHEN rec.order_status='SHIPPED' THEN now_ts::date+1
         ELSE GREATEST(order_ts::date + CASE rec.ship_method WHEN 'EXPRESS' THEN 1 WHEN 'PICKUP' THEN 2 ELSE 5 END, now_ts::date+1) END,
    CASE rec.order_status WHEN 'SHIPPED' THEN 'SHIPPING' WHEN 'DELIVERED' THEN 'DELIVERED' ELSE 'PREPARING' END,
    CASE WHEN rec.order_status='SHIPPED' THEN now_ts-interval '1 day'
         WHEN rec.order_status='DELIVERED' AND rec.ship_method<>'PICKUP' THEN delivered_ts-interval '2 days' ELSE NULL END,
    delivered_ts);
  END IF;
  IF rec.refund_status IS NOT NULL THEN
   INSERT INTO refund(order_id,refund_reason,refund_amount,refund_status,requested_at,processed_at)
   VALUES (o_id,rec.refund_reason,
    CASE WHEN rec.refund_reason='CHANGE_OF_MIND' THEN price_value-6000 ELSE price_value END,
    rec.refund_status,now_ts-rec.refund_req_ago::interval,now_ts-rec.refund_done_ago::interval);
  END IF;
 END LOOP;
END;
$$;
COMMIT;
